#!/usr/bin/env python3
"""The app logos prepared for the logo tiles (assets/icons-big/<id>.png, up to 192 px).
usage: snapshot-icons-big.py <store site checkout (dist)> <plugin dir>
For every app that already ships an icon: the same icon from the site checkout when that one is larger (else the
shipped 64 px one), with its empty transparent margin cut away so every logo sits the same way on its tile. Never
enlarged, nothing downloaded, nothing drawn. index.json says which logos are a full square of their own ("full": they
are shown edge to edge, without a plate) and which have a larger copy ("big")."""
import json, os, re, sys
from PIL import Image
site, plugin = os.path.realpath(sys.argv[1]), sys.argv[2]
ID = re.compile(r"^(?!.*(?:install|setup))[a-z0-9][a-z0-9._+-]{0,63}$")
have = json.load(open(os.path.join(plugin, "assets", "icons", "index.json")))
rel = {a.get("id"): a.get("icon") for a in json.load(open(os.path.join(site, "catalog.json")))["apps"]}
out = os.path.join(plugin, "assets", "icons-big"); os.makedirs(out, exist_ok=True)
full, big, size = [], [], 0
for i in have:
    if not ID.match(i): continue
    im = Image.open(os.path.join(plugin, "assets", "icons", i + ".png")).convert("RGBA")
    r = rel.get(i)
    if isinstance(r, str) and not r.endswith(".svg"):
        src = os.path.realpath(os.path.join(site, r))
        if src.startswith(site + os.sep) and os.path.isfile(src):
            try:
                b = Image.open(src).convert("RGBA")
                if max(b.size) >= 120: im = b; big.append(i)
            except Exception: pass
    box = im.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
    if box: im = im.crop(box)
    side = max(im.size); sq = Image.new("RGBA", (side, side), (0, 0, 0, 0)); sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    if side > 192: sq = sq.resize((192, 192), Image.LANCZOS)
    a = sq.getchannel("A").resize((16, 16), Image.BOX).load()
    solid = sum(1 for y in range(16) for x in range(16) if a[x, y] > 200) / 256
    edges = all(a[x, y] > 200 for x, y in ((8, 0), (8, 15), (0, 8), (15, 8), (3, 1), (12, 1), (3, 14), (12, 14), (1, 3), (1, 12), (14, 3), (14, 12)))
    mids = all(a[x, y] > 200 for x, y in ((8, 0), (8, 15), (0, 8), (15, 8)))
    if solid >= 0.82 and mids:
        full.append(i)
        # a full square with sharp corners gets the same rounded corners as every other tile (a mask, nothing drawn)
        from PIL import ImageDraw, ImageChops
        m = Image.new("L", (sq.width * 4, sq.height * 4), 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, m.width - 1, m.height - 1), radius=int(m.width * 0.225), fill=255)
        sq.putalpha(ImageChops.multiply(sq.getchannel("A"), m.resize(sq.size, Image.LANCZOS)))
    p = os.path.join(out, i + ".png"); sq.save(p, optimize=True); size += os.path.getsize(p)
json.dump({"full": sorted(full), "big": sorted(big)}, open(os.path.join(out, "index.json"), "w"), separators=(",", ":"))
print("%d logos prepared (%.1f MB): %d with a larger copy, %d are a full square of their own" % (len(have), size / 1e6, len(big), len(full)))
