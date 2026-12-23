#!/usr/bin/env python3
"""Maintainer tool: the main colour of every shipped app icon -> assets/icon-colors.json.

    snapshot-icon-colors.py <plugin dir>

A card without a screenshot gets a soft background in its icon's own colour. This MEASURES every icon in
assets/icons/: the colourful pixels are sorted into 24 hue groups and the heaviest group's mean colour is written as
"rrggbb". An icon with next to no colour (black, white, grey) gets no entry and the card uses the look's accent colour.
No icon file is changed. No network. Needs Pillow.
"""
import colorsys, json, os, sys
from PIL import Image


def main_colour(path):
    im = Image.open(path).convert("RGBA"); im.thumbnail((64, 64)); bins = {}; total = 0.0
    for r, g, b, a in list(im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()):
        if a < 128: continue
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255); w = a / 255; total += w
        if s < 0.25 or v < 0.2: continue
        k = int(h * 24) % 24; q = bins.setdefault(k, [0.0, 0.0, 0.0, 0.0]); ws = w * s
        q[0] += ws; q[1] += r * ws; q[2] += g * ws; q[3] += b * ws
    if not bins or total == 0: return ""
    k = max(bins, key=lambda x: bins[x][0]); q = bins[k]
    if sum(v[0] for v in bins.values()) / total < 0.04: return ""          # next to no colour in it
    return "%02x%02x%02x" % tuple(int(round(q[i] / q[0])) for i in (1, 2, 3))


def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    root = os.path.realpath(sys.argv[1]); out = {}; plain = 0
    for i in json.load(open(os.path.join(root, "assets", "icons", "index.json"))):
        c = main_colour(os.path.join(root, "assets", "icons", i + ".png"))
        if c: out[i] = c
        else: plain += 1
    json.dump(out, open(os.path.join(root, "assets", "icon-colors.json"), "w"), separators=(",", ":"), sort_keys=True)
    print("%d icons measured: %d with a colour, %d without (black, white or grey) -> assets/icon-colors.json" % (len(out) + plain, len(out), plain))


if __name__ == "__main__": main()
