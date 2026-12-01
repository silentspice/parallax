"""Traces the 30 Gemini ship pictures into the app's ship paths.

    python trace_ships.py            # writes Shared/Views/Brand/ShipArtPaths.swift
    python trace_ships.py --masks    # also keeps the masks in design/ships/masks/

Each <team>-<class>.png is a flat three-colour ship on black,
nose up: hull cyan, panels dark teal, stripe white. This splits it into three
masks by nearest colour, traces each with potrace, and moves the curves into
the unit space ShipSilhouettes.swift draws in (-1...1, nose along +x, mirror
line on y = 0). The app tints the layers per team, so the colours in the
pictures only tell the layers apart.

Needs potrace (brew install potrace) and Python with Pillow and NumPy.
"""
import os
import re
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "Shared", "Views", "Brand", "ShipArtPaths.swift")
TEAMS = ["fed", "rom", "kaz", "ori", "ind"]
CLASSES = ["sc", "dd", "ca", "bb", "as", "sb"]
LAYERS = ["hull", "panels", "stripe"]

# A ship narrower than this, as a share of its length, is widened to it, so
# a needle-thin Scout still reads at 20 points on the map. Starbases keep
# their shape, and so does the Federation Cruiser, which is the app-icon ship
# drawn to the icon's own proportions (SSS-316).
MIN_WIDTH = 0.5
KEEP_SHAPE = {"fed-ca"}  # besides every Starbase

# The colours the prompts ask for, and black.
PALETTE = np.array([(0x3F, 0xD3, 0xFF), (0x14, 0x6A, 0x80), (0xFF, 0xFF, 0xFF), (0, 0, 0)], float)


def load(path):
    """The picture on black. A few came back on white; flood those from the corners."""
    image = Image.open(path).convert("RGB")
    if image.getpixel((0, 0))[0] > 200:
        w, h = image.size
        for corner in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
            if image.getpixel(corner)[0] > 200:
                ImageDraw.floodfill(image, corner, (0, 0, 0), thresh=60)
    return np.asarray(image).astype(float)


def opened(mask, size):
    """Removes anything thinner than `size` pixels: the one-pixel rims where
    an anti-aliased edge between two colours lands nearest a third."""
    image = Image.fromarray((mask * 255).astype(np.uint8))
    image = image.filter(ImageFilter.MinFilter(size)).filter(ImageFilter.MaxFilter(size))
    return np.asarray(image) > 127


def masks(pixels):
    distance = np.linalg.norm(pixels[:, :, None, :] - PALETTE[None, None], axis=3)
    nearest = distance.argmin(2)
    ship = opened(nearest != 3, 3)
    panels = opened(nearest == 1, 7) & ship
    stripe = opened(nearest == 2, 5) & ship
    # The pictures are already mirror images; this makes it exact.
    return {name: mask | mask[:, ::-1] for name, mask in
            [("hull", ship), ("panels", panels), ("stripe", stripe)]}


def trace(mask, workdir):
    """potrace's SVG path data for a mask, in its own pixel coordinates (y down)."""
    pbm = os.path.join(workdir, "m.pbm")
    svg = os.path.join(workdir, "m.svg")
    Image.fromarray(np.where(mask, 0, 255).astype(np.uint8)).convert("1").save(pbm)
    subprocess.run(["potrace", pbm, "-s", "-o", svg, "--flat", "-t", "30", "-O", "0.8", "-a", "1.0"], check=True)
    text = open(svg).read()
    paths = re.findall(r'<path d="([^"]+)"', text, re.S)
    scale = re.search(r'scale\(([-\d.]+),([-\d.]+)\)', text)
    translate = re.search(r'translate\(([-\d.]+),([-\d.]+)\)', text)
    sx, sy = float(scale.group(1)), float(scale.group(2))
    tx, ty = float(translate.group(1)), float(translate.group(2))
    return [(d, (sx, sy, tx, ty)) for d in paths]


def absolute(d, transform):
    """potrace path data (relative m, l, c after an absolute M) as absolute
    subpaths of ('M'|'L'|'C', points) in pixel coordinates."""
    sx, sy, tx, ty = transform
    tokens = re.findall(r"[MmLlCcZz]|-?\d+(?:\.\d+)?", d)
    commands, x, y, start, op, i = [], 0.0, 0.0, (0.0, 0.0), None, 0
    numbers = lambda n: [float(t) for t in tokens[i:i + n]]
    while i < len(tokens):
        token = tokens[i]
        if token in "MmLlCcZz":
            op = token
            i += 1
            if op in "Zz":
                commands.append(("Z", []))
                x, y = start
            continue
        if op in "Mm":
            dx, dy = numbers(2)
            x, y = (x + dx, y + dy) if op == "m" else (dx, dy)
            start = (x, y)
            commands.append(("M", [(x, y)]))
            op = "l" if op == "m" else "L"
            i += 2
        elif op in "Ll":
            dx, dy = numbers(2)
            x, y = (x + dx, y + dy) if op == "l" else (dx, dy)
            commands.append(("L", [(x, y)]))
            i += 2
        elif op in "Cc":
            n = numbers(6)
            if op == "c":
                points = [(x + n[0], y + n[1]), (x + n[2], y + n[3]), (x + n[4], y + n[5])]
            else:
                points = [(n[0], n[1]), (n[2], n[3]), (n[4], n[5])]
            x, y = points[-1]
            commands.append(("C", points))
            i += 6
    # potrace's units to picture pixels: translate, then scale.
    return [(op, [(tx + px * sx, ty + py * sy) for px, py in pts]) for op, pts in commands]


def unit_data(commands, centre, half, widen):
    """Picture pixels to the unit space: up becomes +x, right becomes +y,
    and the width is multiplied by `widen`."""
    cx, cy = centre
    out = []
    for op, pts in commands:
        coords = []
        for px, py in pts:
            coords += [(cy - py) / half, (px - cx) / half * widen]
        out.append(op + " ".join(f"{v:.3f}".rstrip("0").rstrip(".") for v in coords))
    return " ".join(out)


def main():
    keep_masks = "--masks" in sys.argv
    entries = []
    with tempfile.TemporaryDirectory() as workdir:
        for team in TEAMS:
            for code in CLASSES:
                layer_masks = masks(load(os.path.join(HERE, f"{team}-{code}.png")))
                ys, xs = np.where(layer_masks["hull"])
                centre = ((xs.min() + xs.max() + 1) / 2, (ys.min() + ys.max() + 1) / 2)
                width, length = xs.max() + 1 - xs.min(), ys.max() + 1 - ys.min()
                half = max(width, length) / 2
                widen = 1.0 if code == "sb" or f"{team}-{code}" in KEEP_SHAPE else max(1.0, MIN_WIDTH * length / width)
                for layer in LAYERS:
                    if keep_masks:
                        os.makedirs(os.path.join(HERE, "masks"), exist_ok=True)
                        Image.fromarray(layer_masks[layer]).save(os.path.join(HERE, "masks", f"{team}-{code}-{layer}.png"))
                    data = " ".join(unit_data(absolute(d, t), centre, half, widen) for d, t in trace(layer_masks[layer], workdir))
                    entries.append((team, code, layer, data))
    write_swift(entries)


def write_swift(entries):
    lines = [
        "//",
        "//  ShipArtPaths.swift",
        "//  Parallax",
        "//",
        "//  GENERATED by design/ships/trace_ships.py from the ship pictures in",
        "//  design/ships (SSS-254). Don't edit by hand: change a picture and run",
        "//  the script again.",
        "//",
        "//  One path per team, class and layer, in the unit space of",
        "//  ShipSilhouettes.swift (-1...1, nose along +x, mirror line on y = 0),",
        "//  as M (move), L (line), C (curve) and Z (close) commands.",
        "//",
        "",
        "enum ShipArtPaths {",
        "    static let data: [String: String] = [",
    ]
    for team, code, layer, data in entries:
        lines.append(f'        "{team}-{code}-{layer}": "{data}",')
    lines += ["    ]", "}", ""]
    with open(OUT, "w") as f:
        f.write("\n".join(lines))
    print(f"wrote {os.path.relpath(OUT)} ({os.path.getsize(OUT) // 1024} KB, {len(entries)} paths)")


if __name__ == "__main__":
    main()
