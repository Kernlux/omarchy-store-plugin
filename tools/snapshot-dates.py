#!/usr/bin/env python3
"""Maintainer tool: the day each theme last changed, for themes the store's catalog has no date for
(assets/theme-dates.json: { "<theme id>": "YYYY-MM-DD" }).
Run from the repository root: python3 tools/snapshot-dates.py
It reads the store app's local catalog and, for every theme without a date that names a GitHub repository, asks
GitHub's public commit feed for the day of the latest commit. The plugin itself never asks: it only reads this file.
Answers are kept for a week in ~/.cache/omarchy-store-plugin-build/dates.json. No account and no token."""
import concurrent.futures, json, os, re, sys, time, urllib.request

ID_RE = re.compile(r"^[a-z0-9][a-z0-9._+-]{0,63}$")
REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,38}/[A-Za-z0-9_.-]{1,100}$")
DAY_RE = re.compile(r"<updated>(\d{4}-\d{2}-\d{2})T")
WEEK = 7 * 86400


def ask(repo):
    req = urllib.request.Request("https://github.com/" + repo + "/commits.atom", headers={"User-Agent": "omarchy-store-plugin-snapshot"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            text = r.read(400_000).decode("utf-8", "replace")
    except Exception as e:
        return repo, "", type(e).__name__
    days = DAY_RE.findall(text)
    return repo, (max(days) if days else ""), ("" if days else "empty")


def main():
    if len(sys.argv) != 1: sys.exit(__doc__)
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    themes = json.load(open(os.path.join(base, "omarchy-store", "catalog.json"))).get("themes", [])
    keep_file = os.path.join(base, "omarchy-store-plugin-build", "dates.json")
    os.makedirs(os.path.dirname(keep_file), exist_ok=True)
    try: keep = json.load(open(keep_file))
    except Exception: keep = {}
    now, want = time.time(), {}
    for t in themes:
        i, repo = t.get("id"), t.get("repo")
        if not isinstance(i, str) or not ID_RE.match(i) or t.get("archived") is True or t.get("updated"): continue
        if isinstance(repo, str) and REPO_RE.match(repo): want[i] = repo
    todo = sorted({r for r in want.values() if not (r in keep and keep[r][0] and now - keep[r][1] < WEEK)})
    why = {}
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        for repo, day, err in pool.map(ask, todo):
            if day: keep[repo] = [day, now]
            else: why[err] = why.get(err, 0) + 1
    json.dump(keep, open(keep_file, "w"))
    out = {i: keep[r][0] for i, r in sorted(want.items()) if r in keep and keep[r][0]}
    to = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "theme-dates.json")
    with open(to, "w") as f: f.write(json.dumps(out, separators=(",", ":")) + "\n")
    print(f"{len(out)} of {len(want)} undated themes now have a day ({len(todo)} asked, not answered: {why}) -> assets/theme-dates.json")


main()
