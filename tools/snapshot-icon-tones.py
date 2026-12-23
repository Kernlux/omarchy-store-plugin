#!/usr/bin/env python3
"""Which shipped app icons need a plate behind them. Run LAST, after snapshot-icons.py and snapshot-icons-extra.py.

    tools/snapshot-icon-tones.py

An icon with a see-through background whose own artwork is dark all but disappears on the dark looks, and a pale one
on the White look. This measures every icon in assets/icons/ and writes the ids of both kinds to
assets/icon-tones.json; the mini store then draws a plain plate behind those. No icon file is changed. No network.
"""
import json, os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DARK, LIGHT, OPEN_EDGE = 0.38, 0.80, 0.30


def measure(path):
    """(share of the outer ring that is see-through, mean brightness of what is drawn, brightness of the drawn rim)."""
    im = Image.open(path).convert("RGBA"); w, h = im.size; px = im.load()
    ring = [(x, y) for x in range(w) for y in range(h) if x < 3 or y < 3 or x >= w - 3 or y >= h - 3]
    open_edge = sum(1 for x, y in ring if px[x, y][3] < 26) / len(ring)
    lum = lambda p: (0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2]) / 255
    tot = wsum = rim = rimw = 0.0
    for y in range(h):
        for x in range(w):
            p = px[x, y]; a = p[3] / 255
            if a < 0.1: continue
            tot += lum(p) * a; wsum += a
            edge = any(0 <= x + dx < w and 0 <= y + dy < h and px[x + dx, y + dy][3] < 26 for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2))) or x < 2 or y < 2 or x >= w - 2 or y >= h - 2
            if edge: rim += lum(p) * a; rimw += a
    return open_edge, (tot / wsum if wsum else 0.5), (rim / rimw if rimw else 0.5)


def main():
    ids = json.load(open(os.path.join(ROOT, "assets", "icons", "index.json")))
    dark, light = [], []
    for i in ids:
        open_edge, mean, rim = measure(os.path.join(ROOT, "assets", "icons", i + ".png"))
        if open_edge < OPEN_EDGE: continue                    # it brings its own tile
        if mean < DARK and rim < DARK: dark.append(i)
        elif mean > LIGHT and rim > LIGHT: light.append(i)
    json.dump({"dark": sorted(dark), "light": sorted(light)}, open(os.path.join(ROOT, "assets", "icon-tones.json"), "w"), separators=(",", ":"))
    print("%d icons: %d dark on see-through, %d pale on see-through -> assets/icon-tones.json" % (len(ids), len(dark), len(light)))


if __name__ == "__main__": main()
