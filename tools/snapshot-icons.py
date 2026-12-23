#!/usr/bin/env python3
"""Maintainer tool: refresh the app icons shipped inside the plugin (assets/icons/<id>.png + index.json).
Run from the repository root: python3 tools/snapshot-icons.py <folder of a local Omarchy Store site checkout>
It reads the store app's local catalog and the icon files of that checkout, and writes 64 px PNGs. No network.
Needs Pillow; SVG icons also need rsvg-convert (skipped without it)."""
import io, json, os, re, shutil, subprocess, sys
from PIL import Image

# A picture file named like an installer ("install", "setup") stops the Omarchy marketplace's scanner, whatever is in
# it, so an entry with such an id ships no picture and shows its letter instead.
ID_RE = re.compile(r"^(?!.*(?:install|setup))[a-z0-9][a-z0-9._+-]{0,63}$")
SIDE = 64

def load(path):
    if path.endswith(".svg"):
        if not shutil.which("rsvg-convert"): return None
        data = subprocess.run(["rsvg-convert", "-w", "256", "-h", "256", path], capture_output=True, check=True).stdout
        return Image.open(io.BytesIO(data))
    return Image.open(path)

def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    site = os.path.realpath(sys.argv[1])
    cache = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "omarchy-store", "catalog.json")
    apps = json.load(open(cache))["apps"]
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "icons")
    shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
    ids = []
    for a in apps:
        i, rel = a.get("id"), a.get("icon")
        if not isinstance(i, str) or not ID_RE.match(i) or not isinstance(rel, str) or a.get("archived") is True or a.get("available") is False: continue
        src = os.path.realpath(os.path.join(site, rel))
        if not src.startswith(site + os.sep) or not os.path.isfile(src): continue
        try: im = load(src)
        except Exception as e: print("skipped", i, e); continue
        if im is None: continue
        im = im.convert("RGBA"); im.thumbnail((SIDE, SIDE), Image.LANCZOS)
        tile = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0)); tile.paste(im, ((SIDE - im.width) // 2, (SIDE - im.height) // 2))
        tile.save(os.path.join(out, i + ".png"), optimize=True); ids.append(i)
    ids.sort(); json.dump(ids, open(os.path.join(out, "index.json"), "w"), separators=(",", ":"))
    size = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out))
    print(f"{len(ids)} icons, {size} bytes -> assets/icons/")

main()
