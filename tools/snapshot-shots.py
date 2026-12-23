#!/usr/bin/env python3
"""Maintainer tool: refresh the app screenshots shipped inside the plugin (assets/appshots/<id>.jpg + index.json).
Run from the repository root: python3 tools/snapshot-shots.py <store site checkout (dist)>
It reads the store app's local catalog and, for every app that has screenshots there, takes the first one (the same
picture the store shows): downloaded from dl.flathub.org, or, when the store keeps the picture itself (its own apps
and a few featured ones), read from the site checkout. It writes a small JPEG, 440 px wide. The plugin itself never
downloads pictures: it only shows these copies. Downloads are kept in ~/.cache/omarchy-store-plugin-build/shots so a
second run fetches only what is new. Needs Pillow."""
import concurrent.futures, hashlib, io, json, os, re, shutil, sys, urllib.request
from PIL import Image

# A picture file named like an installer ("install", "setup") stops the Omarchy marketplace's scanner, whatever is in
# it, so an entry with such an id ships no picture and shows its letter instead.
ID_RE = re.compile(r"^(?!.*(?:install|setup))[a-z0-9][a-z0-9._+-]{0,63}$")
URL_RE = re.compile(r"^https://dl\.flathub\.org/[A-Za-z0-9._~%/@+-]+\.(png|jpg|jpeg|webp)$")
LOCAL_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._/-]{0,200}\.(png|jpg|jpeg|webp)$")   # a file of the store site itself
W, MAX_H, MIN_H, MAX_BYTES = 440, 300, 150, 12 * 1024 * 1024
Image.MAX_IMAGE_PIXELS = 40_000_000


def fetch(url, keep):
    if os.path.isabs(url):                                   # a file of the site checkout, already checked to be inside it
        if os.path.getsize(url) > MAX_BYTES: raise ValueError("too large")
        return open(url, "rb").read()
    name = os.path.join(keep, hashlib.sha256(url.encode()).hexdigest())
    if os.path.isfile(name) and os.path.getsize(name) > 0:
        return open(name, "rb").read()
    req = urllib.request.Request(url, headers={"User-Agent": "omarchy-store-plugin-snapshot"})
    with urllib.request.urlopen(req, timeout=40) as r:
        data = r.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("too large")
    with open(name + ".part", "wb") as f:
        f.write(data)
    os.replace(name + ".part", name)
    return data


def one(job):
    i, url, keep, out = job
    try:
        im = Image.open(io.BytesIO(fetch(url, keep)))
        im.load()
        if im.mode in ("RGBA", "LA", "P"):
            im = im.convert("RGBA")
            flat = Image.new("RGB", im.size, (16, 16, 20))
            flat.paste(im, mask=im.split()[3])
            im = flat
        im = im.convert("RGB")
        if im.width < 300 or im.height < 150:
            return i, "small"
        h = round(im.height * W / im.width)
        im = im.resize((W, h), Image.LANCZOS)
        if h > MAX_H:
            im = im.crop((0, 0, W, MAX_H))      # tall windows: the top is where the app's own look is
        if im.height < MIN_H:
            return i, "flat"
        im.save(os.path.join(out, i + ".jpg"), quality=66, optimize=True, progressive=False)
        return i, ""
    except Exception as e:                       # a picture that cannot be had is simply not shipped
        return i, type(e).__name__


def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    site = os.path.realpath(sys.argv[1])
    cache = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "omarchy-store", "catalog.json")
    keep = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "omarchy-store-plugin-build", "shots")
    os.makedirs(keep, exist_ok=True)
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "appshots")
    shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
    jobs = []
    for a in json.load(open(cache)).get("apps", []):
        i, shots = a.get("id"), a.get("screenshots")
        if not isinstance(i, str) or not ID_RE.match(i) or a.get("archived") is True or a.get("available") is False: continue
        if not isinstance(shots, list) or not shots or not isinstance(shots[0], str): continue
        src = shots[0]
        if not URL_RE.match(src):
            if not LOCAL_RE.match(src) or ".." in src: continue
            src = os.path.realpath(os.path.join(site, src))
            if not src.startswith(site + os.sep) or not os.path.isfile(src): continue
        jobs.append((i, src, keep, out))
    ids, why = [], {}
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        for i, err in pool.map(one, jobs):
            if err == "": ids.append(i)
            else: why[err] = why.get(err, 0) + 1
    ids.sort(); json.dump(ids, open(os.path.join(out, "index.json"), "w"), separators=(",", ":"))
    size = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out))
    print(f"{len(ids)} screenshots of {len(jobs)} apps that have one, {size} bytes -> assets/appshots/  skipped: {why}")


main()
