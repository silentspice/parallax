#!/usr/bin/env python3
"""Writes the open build's placeholder art into scripts/stub-ParallaxMissions/Assets.

The studio's app icon, achievement badges and launch mark are private art (SSS-393). The
stub that scripts/bootstrap.sh writes beside the repo has the same catalogs and names
with neutral stand-ins: a dark grey square with one light ring (original, flat shapes only).

    python3 scripts/make_placeholder_art.py

Needs Pillow. Run it again only to change the placeholder; the output is committed.
"""
import json, os, sys
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
OUT = HERE / 'stub-ParallaxMissions' / 'Assets'
GREY = (43, 43, 46)   # the neutral palette's background (BrandPalette.neutral)
RING = (140, 190, 235)
INFO = {'author': 'xcode', 'version': 1}


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + '\n')


def ring_image(w, h, background=None, ring_fraction=0.55):
    """A ring centred in a w x h image; opaque dark grey when `background` is set, else transparent."""
    scale = 4  # draw big, then shrink, for smooth edges
    img = Image.new('RGBA', (w * scale, h * scale), background + (255,) if background else (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = min(w, h) * scale * ring_fraction / 2
    cx, cy = w * scale / 2, h * scale / 2
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=RING + (255,), width=int(min(w, h) * scale * 0.04))
    img = img.resize((w, h), Image.LANCZOS)
    return img.convert('RGB') if background else img


def png(path, img):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)


def catalog(path):
    write_json(path / 'Contents.json', {'info': INFO})


def imageset(path, files):
    """files: list of (filename, scale, idiom, image)."""
    for name, _, _, img in files:
        png(path / name, img)
    write_json(path / 'Contents.json', {'images': [{'filename': n, 'idiom': i, 'scale': s} for n, s, i, _ in files], 'info': INFO})


def make_icon():
    icon = OUT / 'AppIcon.icon'
    (icon / 'Assets').mkdir(parents=True, exist_ok=True)
    (icon / 'Assets' / 'placeholder-background.svg').write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
        '<rect width="1024" height="1024" fill="#2B2B2E"/></svg>\n')
    (icon / 'Assets' / 'placeholder-ring.svg').write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
        '<circle cx="512" cy="512" r="282" fill="none" stroke="#8CBEEB" stroke-width="40"/></svg>\n')
    write_json(icon / 'icon.json', {
        'fill': {'solid': 'extended-srgb:0.16863,0.16863,0.18039,1.00000'},
        'groups': [
            {'layers': [{'image-name': 'placeholder-ring.svg', 'name': 'placeholder-ring'}],
             'translucency': {'enabled': False, 'value': 0.5}},
            {'layers': [{'image-name': 'placeholder-background.svg', 'name': 'placeholder-background'}],
             'translucency': {'enabled': False, 'value': 0.5}},
        ],
        'supported-platforms': {'squares': 'shared'},
    })


def make_tv_icon(cat):
    brand = cat / 'Placeholder Icon.brandassets'
    stacks = {'Placeholder Icon.imagestack': (400, 240, [('1x', ''), ('2x', '@2x')], 'icon'),
              'Placeholder Icon - App Store.imagestack': (1280, 768, [('1x', '')], 'icon-appstore')}
    for stack, (w, h, scales, prefix) in stacks.items():
        sp = brand / stack
        write_json(sp / 'Contents.json', {'info': INFO, 'layers': [{'filename': 'Front.imagestacklayer'}, {'filename': 'Middle.imagestacklayer'}, {'filename': 'Back.imagestacklayer'}]})
        for layer, name in [('Back', 'back'), ('Middle', 'middle'), ('Front', 'front')]:
            lp = sp / f'{layer}.imagestacklayer'
            write_json(lp / 'Contents.json', {'info': INFO})
            files = []
            for scale, suffix in scales:
                k = int(scale[0])
                if layer == 'Back':
                    img = Image.new('RGB', (w * k, h * k), GREY)
                elif layer == 'Middle':
                    img = ring_image(w * k, h * k)
                else:
                    img = Image.new('RGBA', (w * k, h * k), (0, 0, 0, 0))
                files.append((f'{prefix}-{name}{suffix}.png', scale, 'tv', img))
            imageset(lp / 'Content.imageset', files)
    shelf = {'Top Shelf Image.imageset': (1920, 720, 'top-shelf', 'top-shelf-image', '1920x720'),
             'Top Shelf Image Wide.imageset': (2320, 720, 'top-shelf-wide', 'top-shelf-image-wide', '2320x720')}
    assets = [{'filename': 'Placeholder Icon - App Store.imagestack', 'idiom': 'tv', 'role': 'primary-app-icon', 'size': '1280x768'},
              {'filename': 'Placeholder Icon.imagestack', 'idiom': 'tv', 'role': 'primary-app-icon', 'size': '400x240'}]
    for folder, (w, h, base, role, size) in shelf.items():
        imageset(brand / folder, [(f'{base}.png', '1x', 'tv', Image.new('RGB', (w, h), GREY)),
                                  (f'{base}@2x.png', '2x', 'tv', Image.new('RGB', (w * 2, h * 2), GREY))])
        assets.append({'filename': folder, 'idiom': 'tv', 'role': role, 'size': size})
    write_json(brand / 'Contents.json', {'assets': assets, 'info': INFO})


def make_launch_colour(cat):
    """The launch screen's colour (UILaunchScreen reads it before any Swift runs): neutral dark grey here."""
    write_json(cat / 'LaunchBackground.colorset' / 'Contents.json', {
        'colors': [{'color': {'color-space': 'srgb', 'components': {'alpha': '1.000', 'blue': '0x2E', 'green': '0x2B', 'red': '0x2B'}},
                    'idiom': 'universal'}],
        'info': INFO})


def make_launch_mark(cat, idiom, points):
    w, h = points
    imageset(cat / 'LaunchMark.imageset',
             [('LaunchMark.png', '1x', idiom, ring_image(w, h, ring_fraction=0.8)),
              ('LaunchMark@2x.png', '2x', idiom, ring_image(w * 2, h * 2, ring_fraction=0.8))])


def main():
    if OUT.exists():
        import shutil
        shutil.rmtree(OUT)
    make_icon()
    for plat in ('iPad', 'Mac', 'TV'):
        catalog(OUT / plat / 'StudioArt.xcassets')
    make_launch_colour(OUT / 'iPad' / 'StudioArt.xcassets')
    make_launch_colour(OUT / 'TV' / 'StudioArt.xcassets')
    make_launch_mark(OUT / 'iPad' / 'StudioArt.xcassets', 'universal', (46, 46))
    make_launch_mark(OUT / 'TV' / 'StudioArt.xcassets', 'tv', (76, 76))
    make_tv_icon(OUT / 'TV' / 'StudioArt.xcassets')
    print('wrote', OUT)


if __name__ == '__main__':
    main()
