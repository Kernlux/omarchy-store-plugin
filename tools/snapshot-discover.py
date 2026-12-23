#!/usr/bin/env python3
"""What the store shows on its Discover page, as a small data file for the plugin.
usage: snapshot-discover.py <store site checkout (dist)> <plugin dir>
Reads the site's catalog.json from disk (nothing is downloaded) and writes assets/discover.json: the featured cards
with the store's own label and headline, the trending row, the collections and the theme of the week. Ids are checked; nothing else is taken over
(no sponsor banner)."""
import json, os, re, sys
site, plugin = sys.argv[1], sys.argv[2]
ID = re.compile(r"^[a-z0-9][a-z0-9._+-]{0,63}$")
def words(s, n): return re.sub(r"[\x00-\x1f<>]", " ", str(s or ""))[:n].strip()
c = json.load(open(os.path.join(site, "catalog.json")))
f, out = c["featured"], {}
out["hero"] = [{"id": h["app"], "label": words(h.get("eyebrow"), 40), "headline": words(h.get("headline"), 90), "why": words(h.get("why"), 40)} for h in f.get("hero", []) if ID.match(str(h.get("app", "")))]
t = c.get("discover", {})
out["trending"] = {"title": words(t.get("title"), 40), "items": [{"id": i["id"], "why": words(i.get("why"), 40)} for i in t.get("items", []) if ID.match(str(i.get("id", "")))]}
out["collections"] = [{"title": words(k.get("title"), 40), "apps": [a for a in k.get("apps", []) if ID.match(str(a))]} for k in f.get("collections", [])]
w = f.get("theme_of_week", {}).get("theme", "")
out["themeOfWeek"] = w if ID.match(str(w)) else ""
json.dump(out, open(os.path.join(plugin, "assets", "discover.json"), "w"), separators=(',', ':'))
print("discover.json: %d featured, %d trending, %d collections, theme of the week %s" % (len(out["hero"]), len(out["trending"]["items"]), len(out["collections"]), out["themeOfWeek"] or "-"))
