#!/usr/bin/env python3
"""Maintainer tool: add app icons the store catalog does not have yet to assets/icons/ (run AFTER snapshot-icons.py).
Run from the repository root: python3 tools/snapshot-icons-extra.py [flathub] [arch] [match] [repo]
Only an app's own published icon is used, from four places:
  flathub  the icon Flathub publishes for the app's Flathub id in the catalog (flathub.org API, dl.flathub.org file)
  arch     the icon inside the app's own Arch package: the Icon= of its .desktop file, read from the package
           downloaded from the Arch mirror (address printed by `pacman -Sp`, no root, nothing is installed)
  match    for a desktop app with no Flathub id in the catalog: the Flathub app found by the app's name whose own
           links (source, homepage, bug tracker) name the SAME source repository or homepage as the catalog
  repo     for a desktop app whose catalog entry names its GitHub repository: the icon that the .desktop file in
           that repository names (Icon=), when a picture of exactly that name is in the repository
Nothing is drawn or guessed: an app with no such icon stays without one. The plugin itself never downloads pictures.
Where each added icon came from, and the licence of its app, is written to assets/icon-sources.json.
Downloads are kept in ~/.cache/omarchy-store-plugin-build/ so a second run fetches only what is new.
Needs Pillow; SVG icons need rsvg-convert; the arch step needs pacman and bsdtar."""
import concurrent.futures, io, json, os, re, shutil, subprocess, sys, tempfile, urllib.request
from PIL import Image

# A picture file named like an installer ("install", "setup") stops the Omarchy marketplace's scanner, whatever is in
# it, so an entry with such an id ships no picture and shows its letter instead.
ID_RE = re.compile(r"^(?!.*(?:install|setup))[a-z0-9][a-z0-9._+-]{0,63}$")
FLATHUB_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{2,120}$")
ICON_URL_RE = re.compile(r"^https://dl\.flathub\.org/[A-Za-z0-9._~%/@+-]+\.png$")
PKG_RE = re.compile(r"^[a-z0-9@_+][a-z0-9@._+-]{0,80}$")
PKG_URL_RE = re.compile(r"^https://[A-Za-z0-9.-]+/[A-Za-z0-9._~%/@+:-]+\.pkg\.tar\.(zst|xz)$")
SIDE, MAX_ICON, MAX_PKG, MAX_REPO = 64, 4 * 1024 * 1024, 400 * 1024 * 1024, 150 * 1024 * 1024
REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,60}/[A-Za-z0-9_.-]{1,100}$")
Image.MAX_IMAGE_PIXELS = 40_000_000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "icons")
BUILD = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "omarchy-store-plugin-build")
UA = {"User-Agent": "omarchy-store-plugin-snapshot"}


def get(url, limit):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=40) as r:
        data = r.read(limit + 1)
    if len(data) > limit: raise ValueError("too large")
    return data


def tile(data, svg=False):
    if svg:
        data = subprocess.run(["rsvg-convert", "-w", "256", "-h", "256", "--keep-aspect-ratio"], input=data, capture_output=True, check=True, timeout=30).stdout
    im = Image.open(io.BytesIO(data)); im.load()
    im = im.convert("RGBA")
    if im.width < 32 or im.height < 32: raise ValueError("small")
    box = im.getbbox()
    if box is None: raise ValueError("empty")
    im.thumbnail((SIDE, SIDE), Image.LANCZOS)
    t = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0)); t.paste(im, ((SIDE - im.width) // 2, (SIDE - im.height) // 2))
    return t


def flathub(app):
    keep = os.path.join(BUILD, "flathub-icons"); os.makedirs(keep, exist_ok=True)
    f = os.path.join(keep, app["flathub"] + ".png")
    if not os.path.isfile(f) or not os.path.isfile(f + ".lic"):
        meta = json.loads(get("https://flathub.org/api/v2/appstream/" + app["flathub"], 2 * 1024 * 1024))
        url = meta.get("icon")
        if not isinstance(url, str) or not ICON_URL_RE.match(url): raise ValueError("no icon")
        data = get(url, MAX_ICON)
        with open(f + ".part", "wb") as o: o.write(data)
        os.replace(f + ".part", f)
        with open(f + ".lic", "w") as o: o.write(str(meta.get("project_license") or "")[:120])
    return tile(open(f, "rb").read())


def norm(u):
    """A link reduced to host + path for comparing: no scheme, www, trailing slash or .git, lower case."""
    if not isinstance(u, str): return ""
    u = re.sub(r"^https?://(www\.)?", "", u.strip().lower()).split("#")[0].split("?")[0]
    return re.sub(r"(\.git)?/*$", "", u)


def match(app):
    keep = os.path.join(BUILD, "flathub-match"); os.makedirs(keep, exist_ok=True)
    f = os.path.join(keep, app["id"])
    if os.path.isfile(f + ".png") and os.path.isfile(f + ".id"): return tile(open(f + ".png", "rb").read())
    if os.path.isfile(f + ".none"): raise ValueError("no match")
    want = {norm(app.get("homepage"))}
    if isinstance(app.get("github"), str) and re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", app["github"]): want.add("github.com/" + app["github"].lower())
    want = {w for w in want if w.count("/") >= 1 or w.count(".") >= 1}
    want -= {"", "github.com", "gitlab.com", "kde.org", "apps.kde.org", "gnome.org", "apps.gnome.org"}
    name = app.get("name") if isinstance(app.get("name"), str) else ""
    if want and name:
        req = urllib.request.Request("https://flathub.org/api/v2/search", data=json.dumps({"query": name}).encode(), headers=dict(UA, **{"Content-Type": "application/json"}))
        with urllib.request.urlopen(req, timeout=40) as r: hits = json.loads(r.read(4 * 1024 * 1024)).get("hits") or []
        for h in hits[:6]:
            fid = h.get("app_id")
            if not isinstance(fid, str) or not FLATHUB_ID_RE.match(fid): continue
            meta = json.loads(get("https://flathub.org/api/v2/appstream/" + fid, 2 * 1024 * 1024))
            links = {norm(v) for v in (meta.get("urls") or {}).values()}
            if not (want & links): continue
            url = meta.get("icon")
            if not isinstance(url, str) or not ICON_URL_RE.match(url): continue
            data = get(url, MAX_ICON); t = tile(data)
            with open(f + ".png", "wb") as o: o.write(data)
            with open(f + ".lic", "w") as o: o.write(str(meta.get("project_license") or "")[:120])
            with open(f + ".id", "w") as o: o.write(fid)
            return t
    open(f + ".none", "w").close()
    raise ValueError("no match")


def repo(app):
    keep = os.path.join(BUILD, "repo-icons"); os.makedirs(keep, exist_ok=True)
    f = os.path.join(keep, app["id"])
    if os.path.isfile(f + ".png"): return tile(open(f + ".png", "rb").read())
    if os.path.isfile(f + ".svg"): return tile(open(f + ".svg", "rb").read(), True)
    if os.path.isfile(f + ".none"): raise ValueError("no icon in repository")
    with tempfile.TemporaryDirectory(dir=BUILD) as tmp:
        tar = os.path.join(tmp, "r")
        r = subprocess.run(["curl", "--proto", "=https", "--proto-redir", "=https", "--max-filesize", str(MAX_REPO), "--max-time", "180", "-fsL", "-o", tar, "--",
                            "https://codeload.github.com/" + app["github"] + "/tar.gz/HEAD"], timeout=200)
        if r.returncode == 0 and os.path.getsize(tar) <= MAX_REPO:
            names = [n for n in subprocess.run(["bsdtar", "-tf", tar], capture_output=True, text=True, timeout=300).stdout.split("\n") if n and ".." not in n]
            desks = [n for n in names if re.search(r"\.desktop(\.in|\.in\.in|\.template)?$", n) and "/node_modules/" not in n][:12]
            text = subprocess.run(["bsdtar", "-xOf", tar] + desks, capture_output=True, timeout=120).stdout.decode("utf-8", "replace") if desks else ""
            for icon in re.findall(r"^Icon=(.+)$", text, re.M):
                stem = re.sub(r"\.(png|svg|xpm)$", "", os.path.basename(icon.strip()))
                if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._+-]{1,80}$", stem): continue
                best, score = None, -1
                for n in names:
                    m = re.match(r"^(.*/)?" + re.escape(stem) + r"\.(png|svg)$", n)
                    if not m: continue
                    size = re.search(r"/(\d+)x\d+/", n)
                    sc = 300 if n.endswith(".svg") and shutil.which("rsvg-convert") else (-1 if n.endswith(".svg") else (min(int(size.group(1)), 256) if size else 120))
                    if sc > score: best, score = n, sc
                if not best: continue
                data = subprocess.run(["bsdtar", "-xOf", tar, best], capture_output=True, timeout=120).stdout
                if not data or len(data) > MAX_ICON: continue
                ext = ".svg" if best.endswith(".svg") else ".png"
                try: t = tile(data, ext == ".svg")
                except Exception: continue
                with open(f + ext, "wb") as o: o.write(data)
                return t
    open(f + ".none", "w").close()
    raise ValueError("no icon in repository")


def pick(names, icon):
    """The best file for a desktop file's Icon= name among a package's file names."""
    best, score = None, -1
    base = os.path.basename(icon)
    stem = re.sub(r"\.(png|svg|xpm)$", "", base)
    for n in names:
        m = re.match(r"^usr/share/(icons/hicolor/(\d+)x\d+(@2)?/apps|icons/hicolor/(scalable)/apps|pixmaps)/([^/]+)\.(png|svg)$", n)
        if not m and icon.startswith("/") and n == icon.lstrip("/") and n.endswith((".png", ".svg")): return n
        if not m or m.group(5) != stem: continue
        if m.group(4): s = 300 if shutil.which("rsvg-convert") else -1
        elif m.group(2): s = int(m.group(2)) if int(m.group(2)) <= 256 else 200
        else: s = 100 if n.endswith(".png") else (250 if shutil.which("rsvg-convert") else -1)
        if s > score: best, score = n, s
    return best


def arch(app, urls):
    pkgs = [p for p in ((app.get("install") or {}).get("packages") or []) if isinstance(p, str) and PKG_RE.match(p)]
    keep = os.path.join(BUILD, "arch-icons"); os.makedirs(keep, exist_ok=True)
    f = os.path.join(keep, app["id"])
    if os.path.isfile(f + ".png"): return tile(open(f + ".png", "rb").read())
    if os.path.isfile(f + ".svg"): return tile(open(f + ".svg", "rb").read(), True)
    if os.path.isfile(f + ".none"): raise ValueError("no icon in package")
    for p in pkgs:
        url = urls.get(p)
        if not url: continue
        with tempfile.TemporaryDirectory(dir=BUILD) as tmp:
            pkg = os.path.join(tmp, "p")
            r = subprocess.run(["curl", "--proto", "=https", "--max-filesize", str(MAX_PKG), "--max-time", "600", "-fsL", "-o", pkg, "--", url], timeout=620)
            if r.returncode != 0: continue
            names = subprocess.run(["bsdtar", "-tf", pkg], capture_output=True, text=True, timeout=300).stdout.split("\n")
            desks = [n for n in names if re.match(r"^usr/share/applications/[^/]+\.desktop$", n)]
            if not desks: continue
            text = subprocess.run(["bsdtar", "-xOf", pkg] + desks, capture_output=True, timeout=120).stdout.decode("utf-8", "replace")
            for icon in re.findall(r"^Icon=(.+)$", text, re.M):
                n = pick(names, icon.strip())
                if not n: continue
                data = subprocess.run(["bsdtar", "-xOf", pkg, n], capture_output=True, timeout=120).stdout
                if not data or len(data) > MAX_ICON: continue
                ext = ".svg" if n.endswith(".svg") else ".png"
                t = tile(data, ext == ".svg")
                with open(f + ext, "wb") as o: o.write(data)
                return t
    open(f + ".none", "w").close()
    raise ValueError("no icon in package")


def main():
    steps = sys.argv[1:] or ["flathub", "arch", "match", "repo"]
    if any(s not in ("flathub", "arch", "match", "repo") for s in steps): sys.exit(__doc__)
    cache = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "omarchy-store", "catalog.json")
    apps = json.load(open(cache))["apps"]
    have = set(json.load(open(os.path.join(OUT, "index.json"))))
    todo = [a for a in apps if isinstance(a.get("id"), str) and ID_RE.match(a["id"]) and a["id"] not in have and a.get("archived") is not True and a.get("available") is not False]
    made = {}
    def text(p):
        try: return open(p).read().strip()[:160]
        except OSError: return ""
    def source(kind, a):
        """Where the icon came from and the app's licence: Flathub's own licence field for a Flathub icon, else the store catalog's."""
        own = a.get("license") if isinstance(a.get("license"), str) else ""
        if kind == "flathub": return {"from": "flathub", "origin": a["flathub"], "license": text(os.path.join(BUILD, "flathub-icons", a["flathub"] + ".png.lic")) or own}
        if kind == "match": return {"from": "flathub", "origin": text(os.path.join(BUILD, "flathub-match", a["id"] + ".id")), "license": text(os.path.join(BUILD, "flathub-match", a["id"] + ".lic")) or own}
        if kind == "arch": return {"from": "arch-package", "origin": " ".join(p for p in ((a.get("install") or {}).get("packages") or []) if isinstance(p, str) and PKG_RE.match(p)), "license": own}
        return {"from": "repository", "origin": "github.com/" + a["github"], "license": own}
    def run(kind, jobs, fn, workers):
        ok = 0
        with concurrent.futures.ThreadPoolExecutor(workers) as ex:
            futs = {ex.submit(fn, a): a for a in jobs}
            for fu in concurrent.futures.as_completed(futs):
                a = futs[fu]
                try: t = fu.result()
                except Exception: continue
                where = source(kind, a)
                if not where["license"] or not where["origin"]: continue          # no licence on record: left out
                t.save(os.path.join(OUT, a["id"] + ".png"), optimize=True); made[a["id"]] = where; ok += 1
        print(f"{kind}: {ok} of {len(jobs)}", flush=True)
    if "flathub" in steps:
        run("flathub", [a for a in todo if isinstance(a.get("flathub"), str) and FLATHUB_ID_RE.match(a["flathub"])], flathub, 8)
    if "arch" in steps:
        jobs = [a for a in todo if a["id"] not in made and a.get("kind") == "gui" and (a.get("install") or {}).get("method") == "pacman"]
        names = sorted({p for a in jobs for p in ((a.get("install") or {}).get("packages") or []) if isinstance(p, str) and PKG_RE.match(p)})
        urls = {}
        for i in range(0, len(names), 1):          # one by one: an unknown name must not fail the rest
            r = subprocess.run(["pacman", "-Spdd", "--", names[i]], capture_output=True, text=True)
            u = r.stdout.strip().split("\n")[-1] if r.returncode == 0 else ""
            if PKG_URL_RE.match(u): urls[names[i]] = u
        print(f"arch: {len(urls)} of {len(names)} packages have a mirror address", flush=True)
        run("arch", jobs, lambda a: arch(a, urls), 6)
    if "match" in steps:
        run("match", [a for a in todo if a["id"] not in made and a.get("kind") == "gui" and not a.get("flathub")], match, 6)
    if "repo" in steps:
        run("repo", [a for a in todo if a["id"] not in made and a.get("kind") == "gui" and isinstance(a.get("github"), str) and REPO_RE.match(a["github"]) and ".." not in a["github"]], repo, 6)
    ids = sorted(have | set(made))
    json.dump(ids, open(os.path.join(OUT, "index.json"), "w"), separators=(",", ":"))
    src = os.path.join(ROOT, "assets", "icon-sources.json")
    old = json.load(open(src)) if os.path.isfile(src) else {}
    old = {k: v for k, v in old.items() if k in ids and isinstance(v, dict)}
    old.update(made); json.dump(old, open(src, "w"), indent=0, sort_keys=True, ensure_ascii=False)
    size = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print(f"{len(ids)} icons, {size} bytes -> assets/icons/ ({len(made)} added)")


main()
