#!/usr/bin/env python3
"""Maintainer tool: which store plugins are screensavers (assets/screensaver-ids.json).

    tools/snapshot-screensavers.py <store site checkout (dist)>

It reads screensavers.json of the site checkout (the store's own Screensavers section) and writes the plugin ids, so
"My themes > Screensavers" can tell which plugins on a computer are screensavers. Nothing is downloaded.
"""
import json, os, re, sys

ID_RE = re.compile(r"^[a-z0-9][a-z0-9._+-]{0,63}$")


def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    site = os.path.realpath(sys.argv[1])
    ids = set()
    for p in json.load(open(os.path.join(site, "screensavers.json"))).get("plugins", []):
        for k in ("id", "pid"):
            v = p.get(k)
            if isinstance(v, str) and ID_RE.match(v) and v != "omarchy": ids.add(v)
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "screensaver-ids.json")
    json.dump(sorted(ids), open(out, "w"), separators=(",", ":"))
    print("%d screensaver plugin ids -> assets/screensaver-ids.json" % len(ids))


if __name__ == "__main__": main()
