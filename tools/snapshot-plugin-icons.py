#!/usr/bin/env python3
"""Maintainer tool: the icons of the plugins the store has an icon for (assets/plugin-icons/<id>.png + index.json).

    tools/snapshot-plugin-icons.py <store site checkout (dist)>

It reads plugins.json of the site checkout and, for every plugin that names an icon file of the store itself, writes
a 64 px PNG. Nothing is drawn and nothing is downloaded. Needs Pillow.
"""
import json, os, re, shutil, sys
from PIL import Image

# A picture file named like an installer ("install", "setup") stops the Omarchy marketplace's scanner, whatever is in
# it, so an entry with such an id ships no picture and shows its letter instead.
ID_RE = re.compile(r"^(?!.*(?:install|setup))[a-z0-9][a-z0-9._+-]{0,63}$")
LOCAL_RE = re.compile(r"^/?[A-Za-z0-9][A-Za-z0-9._/-]{0,200}\.(png|jpg|jpeg|webp)$")
SIDE = 64


def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    site = os.path.realpath(sys.argv[1])
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "plugin-icons")
    shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
    ids = []
    for p in json.load(open(os.path.join(site, "plugins.json"))).get("plugins", []):
        i, rel = p.get("id"), p.get("icon")
        if not isinstance(i, str) or not ID_RE.match(i) or not isinstance(rel, str) or not LOCAL_RE.match(rel) or ".." in rel: continue
        src = os.path.realpath(os.path.join(site, rel.lstrip("/")))
        if not src.startswith(site + os.sep) or not os.path.isfile(src) or os.path.getsize(src) > 8 * 1024 * 1024: continue
        try: im = Image.open(src); im.load()
        except Exception as e: print("skipped", i, type(e).__name__); continue
        im = im.convert("RGBA"); im.thumbnail((SIDE, SIDE), Image.LANCZOS)
        tile = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0)); tile.paste(im, ((SIDE - im.width) // 2, (SIDE - im.height) // 2))
        tile.save(os.path.join(out, i + ".png"), optimize=True); ids.append(i)
    ids.sort(); json.dump(ids, open(os.path.join(out, "index.json"), "w"), separators=(",", ":"))
    print("%d plugin icons -> assets/plugin-icons/: %s" % (len(ids), " ".join(ids[:12])))


if __name__ == "__main__": main()
