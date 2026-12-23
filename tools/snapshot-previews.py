#!/usr/bin/env python3
"""Maintainer tool: refresh the theme previews shipped inside the plugin (assets/previews/<id>.jpg + index.json).
Run from the repository root: python3 tools/snapshot-previews.py <dist folder of a local Omarchy Store site checkout>
It reads the store app's local catalog and the theme pictures of that checkout, and writes 440 px wide JPEGs.
No network. Needs Pillow."""
import json, os, re, shutil, sys
from PIL import Image

# A picture file named like an installer ("install", "setup") stops the Omarchy marketplace's scanner, whatever is in
# it, so an entry with such an id ships no picture and shows its letter instead.
ID_RE = re.compile(r"^(?!.*(?:install|setup))[a-z0-9][a-z0-9._+-]{0,63}$")
W, H = 440, 248

def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    site = os.path.realpath(sys.argv[1])
    cache = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "omarchy-store", "catalog.json")
    themes = json.load(open(cache)).get("themes", [])
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "previews")
    shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
    ids = []
    for t in themes:
        i, rel = t.get("id"), t.get("image")
        if not isinstance(i, str) or not ID_RE.match(i) or not isinstance(rel, str) or t.get("archived") is True: continue
        src = os.path.realpath(os.path.join(site, rel.lstrip("/")))
        if not src.startswith(site + os.sep) or not os.path.isfile(src): continue
        try: im = Image.open(src).convert("RGB")
        except Exception as e: print("skipped", i, e); continue
        k = max(W / im.width, H / im.height); im = im.resize((max(W, round(im.width * k)), max(H, round(im.height * k))), Image.LANCZOS)
        x, y = (im.width - W) // 2, (im.height - H) // 2
        im.crop((x, y, x + W, y + H)).save(os.path.join(out, i + ".jpg"), quality=70, optimize=True, progressive=False)
        ids.append(i)
    ids.sort(); json.dump(ids, open(os.path.join(out, "index.json"), "w"), separators=(",", ":"))
    size = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out))
    print(f"{len(ids)} previews, {size} bytes -> assets/previews/")

main()
