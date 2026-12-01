"""Draws the Federation ship pictures (SSS-316) that trace_ships.py traces.

    python fed_family.py        # writes fed-sc, fed-dd, fed-ca, fed-bb and fed-as.png

The Federation family is built from the app-icon ship, not from Gemini
pictures. The Cruiser is the icon ship itself, levelled nose up from the
traced vector in design/ships/trace/. Its two small rear fins are radiator
fins (Netrek ships overheat) and the oval on its spine is a sensor dome. The
other classes are drawn here from the icon's parts: the arrowhead hull with
its flat-cut nose, the spine stripe, the sensor dome and the engine glow at
the tail. Where a ship needs width it gets engine pods, radiator fins or gun
mounts angled along the hull's lines, never wings, tailplanes or a
canopy.

Every picture is 1024 x 1024, nose up, in the three flat colours the tracer
reads: hull cyan, panels dark teal, stripe white, on black. The Starbase
(fed-sb.png) is not drawn here and stays as it is.

Needs rsvg-convert (brew install librsvg) and Python with Pillow and NumPy.
"""
import os
import subprocess
import tempfile

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
TRACE = os.path.join(HERE, "trace")
SIZE = 1024
LENGTH = 820           # the ship's length in pixels, nose tip to engine glow
HULL = (0x3F, 0xD3, 0xFF)
PANEL = (0x14, 0x6A, 0x80)
STRIPE = (0xFF, 0xFF, 0xFF)
ICON_ANGLE = 45.5      # the icon ship's heading, as in Shared/Views/Brand/ParallaxShipShapes.swift


class Ship:
    """A picture in ship units: y runs from 0 at the nose tip to 1 at the
    end of the engine glow, x is the distance from the spine (half widths).
    Every shape is given as its right half and mirrored."""

    def __init__(self):
        self.image = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    @staticmethod
    def point(x, y):
        return (SIZE / 2 + x * LENGTH, (SIZE - LENGTH) / 2 + y * LENGTH)

    def half(self, right, colour):
        """A closed shape from its right half, listed from the spine at the
        front to the spine at the back."""
        left = [(-x, y) for x, y in reversed(right)]
        self.draw.polygon([self.point(x, y) for x, y in right + left], fill=colour)

    def pair(self, shape, colour):
        """A shape off the spine, drawn on both sides."""
        self.draw.polygon([self.point(x, y) for x, y in shape], fill=colour)
        self.draw.polygon([self.point(-x, y) for x, y in shape], fill=colour)

    def dome(self, y0, y1, width):
        """The sensor dome: the icon's oval on the spine, as a dark panel."""
        top, bottom = self.point(-width, y0), self.point(width, y1)
        self.draw.ellipse([top[0], top[1], bottom[0], bottom[1]], fill=PANEL)

    def stripe(self, y0, y1, width0, width1):
        """The spine stripe, tapering from width0 at y0 to width1 at y1."""
        self.half([(width0, y0), (width1, y1)], STRIPE)

    def glow(self, y0, width):
        """The engine glow: a tapered flame behind the tail with a white core,
        as on the icon ship, ending at y = 1."""
        self.half([(width, y0), (0, 1.0)], HULL)
        self.half([(width * 0.4, y0), (0, 0.96)], STRIPE)

    def save(self, name):
        self.image.save(os.path.join(HERE, f"fed-{name}.png"))


def scout():
    """A twin-engine dart: a short arrowhead nose on a slim central hull,
    with two straight engine pods built onto its flanks. The pods give it
    its width with parallel sides, not swept fins, and run on past the
    tail, so the engine glow sits between them. Their fronts and backs are
    cut on the slant, like the Cruiser's edges. No sensor dome: the long
    stripe alone marks the spine."""
    s = Ship()
    s.half([(0.035, 0.0), (0.12, 0.32), (0.14, 0.34),                   # nose
            (0.25, 0.50), (0.25, 0.90), (0.21, 0.96), (0.14, 0.96),     # engine pod, slanted ends
            (0.14, 0.86), (0.0, 0.86)], HULL)
    s.pair([(0.17, 0.52), (0.22, 0.59), (0.22, 0.88), (0.17, 0.88)], PANEL)  # pod intakes
    s.stripe(0.06, 0.82, 0.0, 0.03)
    s.glow(0.86, 0.06)
    s.save("sc")


def destroyer():
    """A shorter, wider arrowhead whose bow is split by two V notches into
    the nose and two gun blades. The blades' outer edges carry on the
    nose's taper, so the bow still reads as one arrowhead with three points.
    Swept radiator fins at the tail, as on the Cruiser."""
    s = Ship()
    s.half([(0.035, 0.0), (0.105, 0.28), (0.13, 0.36),                  # nose
            (0.17, 0.14), (0.20, 0.10), (0.23, 0.14),                   # gun blade, chamfered tip
            (0.31, 0.54), (0.30, 0.62), (0.22, 0.72),                   # tapered flank
            (0.35, 0.84), (0.35, 0.92), (0.19, 0.88),                   # radiator fin
            (0.10, 0.86), (0.0, 0.86)], HULL)
    s.pair([(0.185, 0.20), (0.21, 0.18), (0.26, 0.42), (0.22, 0.46)], PANEL)  # gun barrels
    s.pair([(0.22, 0.79), (0.31, 0.86), (0.31, 0.88), (0.21, 0.84)], PANEL)  # radiator slats
    s.dome(0.38, 0.58, 0.07)
    s.stripe(0.05, 0.38, 0.0, 0.03)
    s.stripe(0.60, 0.82, 0.025, 0.025)
    s.glow(0.86, 0.07)
    s.save("dd")


def battleship():
    """The biggest, heaviest hull: a long tapered bow that opens into big
    hull with big chamfered gun blisters on its flanks, and two broad engine
    pods angled out at the tail. The notches between blisters and pods
    keep it from reading as one plain wedge."""
    s = Ship()
    s.half([(0.06, 0.0), (0.28, 0.40),                                  # long, broad bow
            (0.36, 0.40), (0.43, 0.46), (0.43, 0.62), (0.36, 0.66),     # gun blister
            (0.33, 0.70),                                               # waist
            (0.43, 0.80), (0.43, 0.92), (0.28, 0.92), (0.22, 0.88),     # engine pod
            (0.10, 0.88), (0.0, 0.88)], HULL)
    s.pair([(0.31, 0.47), (0.37, 0.47), (0.39, 0.51), (0.39, 0.58), (0.31, 0.58)], PANEL)  # gun turret
    s.pair([(0.31, 0.77), (0.39, 0.83), (0.39, 0.89), (0.30, 0.89)], PANEL)  # pod radiator
    s.pair([(0.08, 0.62), (0.20, 0.56), (0.22, 0.78), (0.08, 0.84)], PANEL)  # armour deck
    s.dome(0.38, 0.56, 0.08)
    s.stripe(0.06, 0.38, 0.0, 0.035)
    s.stripe(0.58, 0.84, 0.03, 0.03)
    s.glow(0.88, 0.08)
    s.save("bb")


def assault():
    """A compact cargo carrier for armies: a short arrowhead nose on a wide
    body with chamfered corners and sides that taper toward the tail, four
    troop bays, and small radiator fins swept back at the rear corners."""
    s = Ship()
    s.half([(0.05, 0.0), (0.22, 0.17), (0.33, 0.26),                   # short nose, shoulder
            (0.36, 0.34), (0.32, 0.74),                                 # tapered side
            (0.39, 0.84), (0.39, 0.92), (0.25, 0.88),                   # radiator fin
            (0.12, 0.88), (0.0, 0.88)], HULL)
    s.pair([(0.05, 0.30), (0.25, 0.30), (0.29, 0.36), (0.28, 0.52), (0.05, 0.52)], PANEL)  # troop bays
    s.pair([(0.05, 0.57), (0.28, 0.57), (0.27, 0.71), (0.23, 0.77), (0.05, 0.77)], PANEL)
    s.dome(0.09, 0.22, 0.055)
    s.stripe(0.03, 0.09, 0.0, 0.02)
    s.stripe(0.26, 0.82, 0.025, 0.025)
    s.glow(0.88, 0.07)
    s.save("as")


def cruiser():
    """The icon ship, levelled nose up. The traced panel lines are kept, and
    the oval on the spine is filled as the sensor dome so it reads at map
    size."""
    sources = {}
    with tempfile.TemporaryDirectory() as tmp:
        for layer in ["hull", "lines", "stripe"]:
            png = os.path.join(tmp, f"{layer}.png")
            subprocess.run(["rsvg-convert", "-w", "2048", "-h", "2048", "-b", "white",
                            os.path.join(TRACE, f"t-{layer}.svg"), "-o", png], check=True)
            sources[layer] = Image.eval(Image.open(png).convert("L"), lambda v: 255 - v)
    # The icon's heading is only roughly 45.5 degrees. Level the ship until
    # the arrowhead's centre line is exactly upright, so mirroring it in the
    # tracer doesn't split the stripe into two.
    angle = ICON_ANGLE
    for _ in range(3):
        masks = {k: np.asarray(v.rotate(angle, resample=Image.BICUBIC)) > 127 for k, v in sources.items()}
        hull = masks["hull"]
        ys, xs = np.where(hull)
        top, bottom = ys.min(), ys.max() + 1
        rows = range(top + 20, top + int((bottom - top) * 0.55))
        mids = [np.where(hull[y])[0][[0, -1]].mean() for y in rows]
        slope = np.polyfit(list(rows), mids, 1)[0]
        angle -= np.degrees(np.arctan(slope))
    centre = float(np.mean(mids))
    dome = filled_oval(masks["lines"], centre, top, bottom)
    picture = np.zeros(hull.shape + (3,), np.uint8)
    picture[hull] = HULL
    picture[masks["lines"] | dome] = PANEL
    picture[masks["stripe"]] = STRIPE
    scale = LENGTH / (bottom - top)
    image = Image.fromarray(picture)
    image = image.resize((round(image.width * scale), round(image.height * scale)), Image.NEAREST)
    left = round(centre * scale - SIZE / 2)
    upper = round(top * scale - (SIZE - LENGTH) / 2)
    image.crop((left, upper, left + SIZE, upper + SIZE)).save(os.path.join(HERE, "fed-ca.png"))


def filled_oval(lines, centre, top, bottom):
    """The inside of the panel-line oval on the spine: rows between its top
    and its waist, where the outline narrows into the two rails."""
    inside = np.zeros_like(lines)
    column = round(centre)
    rows = [y for y in range(top, bottom) if lines[y, column - 2:column + 3].any()]
    oval_top = rows[0]
    previous = None
    for y in range(oval_top, bottom):
        hits = np.where(lines[y])[0]
        hits = hits[np.abs(hits - centre) < (bottom - top) * 0.08]
        if len(hits) < 2:
            continue
        left, right = hits.min(), hits.max()
        if previous is not None and right - left < previous * 0.8:
            break                                   # the waist: the rails begin
        previous = right - left if previous is None else max(previous, right - left)
        inside[y, left:right + 1] = True
    return inside


if __name__ == "__main__":
    scout()
    destroyer()
    cruiser()
    battleship()
    assault()
    print("wrote fed-sc, fed-dd, fed-ca, fed-bb and fed-as.png")
