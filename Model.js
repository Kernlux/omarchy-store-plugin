.pragma library
// Shown in the widget's Settings page; the self-check keeps it equal to manifest.json.
var VERSION = "2.0.1"
var PLUGIN_ID = "kernlux.omarchy-store"   // as in manifest.json: the name Omarchy's own enable and disable commands take

// Pending updates: the output of `pacman -Qu`, one "name old -> new" line per package. Untrusted like any other
// input: only well-formed lines count, names and versions are checked, and everything is drawn as plain text.
var MAX_OUTPUT = 1024 * 1024
var MAX_COUNT = 9999
var PKG_RE = /^[a-z0-9@_+][a-z0-9@._+-]{0,80}$/

var VER_RE = /^[0-9A-Za-z][0-9A-Za-z.:_+~-]{0,60}$/

// -> [{ name, from, to }], in pacman's order
function parseUpdates(text) {
  var out = []
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_OUTPUT) return out
  var lines = text.split("\n")
  for (var i = 0; i < lines.length && out.length < MAX_COUNT; i++) {
    var p = lines[i].trim().split(/\s+/)
    // "[ignored]" lines have a fifth word and are skipped
    if (p.length === 4 && p[2] === "->" && PKG_RE.test(p[0]) && VER_RE.test(p[1]) && VER_RE.test(p[3])) out.push({ name: p[0], from: p[1], to: p[3] })
  }
  return out
}

// ---- Files that do not belong to this plugin are read with a size limit that applies before they enter the shell ----
// One limit per kind of file, in bytes. An unknown kind has no limit and is never read.
var READ_LIMITS = { catalog: 8 * 1024 * 1024, api: 2048, packages: 256 * 1024, language: 64 }
function readLimit(kind) { return typeof kind === "string" && READ_LIMITS.hasOwnProperty(kind) ? READ_LIMITS[kind] : 0 }
// Fixed text. $1 = the file, $2 = limit + 1 (a number from the table above). Only a readable regular file is read.
// It is measured first, reading at most limit + 1 bytes; a file over the limit is refused whole (exit 4), never cut.
// The second read is capped the same way, so a file that grows in between still cannot pass more than that.
function boundedReadScript() {
  return 'case "$2" in ""|*[!0-9]*) exit 2;; esac; [ -f "$1" ] && [ -r "$1" ] || exit 3; n=$(head -c "$2" -- "$1" | wc -c); [ "$n" -lt "$2" ] || exit 4; exec head -c "$2" -- "$1"'
}
// Is the desktop app here? Fixed text, three fixed places, answered by exit code; no file is read.
function appInstalledScript() {
  return 'for a in "$HOME/.local/bin/omarchy-store-desktop" /usr/bin/omarchy-store-desktop /usr/local/bin/omarchy-store-desktop; do [ -f "$a" ] && [ -x "$a" ] && exit 0; done; exit 1'
}

// Counts updates from package lists already on this computer; it downloads nothing. If a fresher copy of the lists
// exists (the one `checkupdates` keeps, which the store app refreshes), that one is read; otherwise pacman's own.
// Read-only: `pacman -Q` never changes anything and needs no privileges.
function updatesCommand() {
  return 'd="${TMPDIR:-/tmp}/checkup-db-$(id -u)"; if [ -O "$d" ] && [ -d "$d/sync" ] && [ -e "$d/local" ]; then LC_ALL=C exec pacman -Qu --dbpath "$d"; else LC_ALL=C exec pacman -Qu; fi'
}

// The only commands this plugin ever runs. Fixed text: nothing read from a file, the network or the user is put in.
// The app in ~/.local/bin comes first (the bar's PATH can find an older system package before it); with no app
// installed the store website opens in the browser instead. The app shows the asked page in its running window, and
// the last line brings that window to the front.
var VIEWS = { store: "", updates: " --updates", installed: " --installed" }

function command(view) {
  if (!VIEWS.hasOwnProperty(view)) return ""
  return 'a="$HOME/.local/bin/omarchy-store-desktop"; [ -x "$a" ] || a=$(command -v omarchy-store-desktop) || exec xdg-open https://omarchystore.com/; '
    + '"$a"' + VIEWS[view] + ' & sleep 0.4; exec omarchy-launch-or-focus com.omarchystore.Store true'
}

// ---- The catalog: the store app's own local copy, $XDG_CACHE_HOME/omarchy-store/catalog.json ----
// Read only while the menu is open, never fetched by this plugin. Untrusted like everything else: ids are checked,
// every string is cut to length and stripped of control and direction-override characters, and the widget draws
// them as plain text.
var MAX_CATALOG_BYTES = 8 * 1024 * 1024
var MAX_ITEMS = 10000
var ID_RE = /^[a-z0-9][a-z0-9._+-]{0,63}$/
var BAD_CHARS = /[\u0000-\u001f\u007f-\u009f\u2028\u2029\u202a-\u202e\u2066-\u2069]+/g

// Most strings are already clean (no control characters, single spaces, no edge spaces): those are only measured.
// One test instead of two rewrites keeps opening the mini store quick; the result is the same either way.
var NEEDS_CLEAN = /[\u0000-\u001f\u007f-\u009f\u2028\u2029\u202a-\u202e\u2066-\u2069]|[^\S ]|  |^ | $/
function clean(s, max) {
  if (typeof s !== "string") return ""
  if (NEEDS_CLEAN.test(s)) s = s.replace(BAD_CHARS, " ").replace(/\s+/g, " ").trim()
  return s.length > max ? s.slice(0, max) : s
}

// A long text cut at a word, ending in an ellipsis.
function brief(s, max) {
  var t = clean(typeof s === "string" && s.length > 8000 ? s.slice(0, 8000) : s, 4000)
  if (t.length <= max) return t
  t = t.slice(0, max - 1)
  var at = t.lastIndexOf(" ")
  return (at > max / 2 ? t.slice(0, at) : t).replace(/[\s.,;:\u2022-]+$/, "") + "\u2026"
}

var HEX_RE = /^#[0-9a-fA-F]{6}$/

// "17:5.3.0-1" (pacman) or "v5.3.0" (a release tag) -> "5.3.0"
function version(o) {
  var v = clean(typeof o.version === "string" ? o.version : o.package && typeof o.package === "object" ? o.package.version : o.release, 40)
  v = v.replace(/^\d+:/, "").replace(/-\d+(\.\d+)?$/, "").replace(/^v(?=\d)/, "")
  return /^[0-9A-Za-z][0-9A-Za-z._+~-]{0,23}$/.test(v) ? v : ""
}

// Where an app comes from and how big it is, from the catalog's package facts. Every value is checked; "" = unknown.
var REPO_RE = /^[a-z0-9][a-z0-9-]{0,19}$/, DATE_RE = /^\d{4}-\d{2}-\d{2}$/
function size(n) {
  if (typeof n !== "number" || !isFinite(n) || n <= 0 || n > 1e12) return ""
  return n < 1e6 ? Math.max(1, Math.round(n / 1e3)) + " kB" : n < 1e9 ? (n / 1e6).toFixed(1) + " MB" : (n / 1e9).toFixed(1) + " GB"
}
function origin(o) {
  var i = o.install && typeof o.install === "object" ? o.install : {}, k = o.package && typeof o.package === "object" ? o.package : {}
  var method = i.method === "pacman" || i.method === "aur" || i.method === "omarchy" ? i.method : ""
  var day = typeof k.updated === "string" ? k.updated.slice(0, 10) : ""
  var pkgs = []
  if ((method === "pacman" || method === "aur") && Array.isArray(i.packages)) {
    for (var n = 0; n < i.packages.length && n < 12; n++) { if (typeof i.packages[n] === "string" && PKG_RE.test(i.packages[n])) pkgs.push(i.packages[n]); else { pkgs = []; break } }
  }
  return { pkgs: pkgs, method: method, repo: typeof k.repo === "string" && REPO_RE.test(k.repo) ? k.repo : "", pkg: typeof k.name === "string" && PKG_RE.test(k.name) ? k.name : "",
           size: size(k.size), updated: DATE_RE.test(day) ? day : "" }
}
// Is it one of Arch Linux's own repositories (built and signed by Arch packagers)?
function official(e) { return !!e && e.method === "pacman" && (e.repo === "core" || e.repo === "extra" || e.repo === "multilib") }

// A licence name as people write it: "LicenseRef-proprietary=https://..." is just "proprietary".
function licence(v) { return clean(clean(v, 200).replace(/^LicenseRef-/i, "").replace(/=.*$/, ""), 40) }

// ---- Sorting a list: the store's order (as given), newest, most popular, or by name ----
// A count from the catalog: a real number, never negative; anything else is 0.
function count(v) { return typeof v === "number" && isFinite(v) && v > 0 ? Math.min(v, 1e9) : 0 }
// How popular an app is, with the weights the store uses for its own charts: GitHub stars, package popularity
// and votes, review count, and a head start for Arch's own repositories. Themes and plugins: GitHub stars.
function popularity(kind, o) {
  if (kind !== "app") return count(kind === "plugin" ? o.s : o.stars)
  var k = o.package && typeof o.package === "object" ? o.package : {}
  return count(o.stars) * 3 + count(k.popularity) * 40 + count(k.votes) * 0.5 + count(o.reviews) * 0.2 + (typeof k.repo === "string" && k.repo !== "" && k.repo !== "aur" ? 60 : 0)
}
// The day an entry arrived: apps and plugins when they were added to the store, themes when they last changed.
function arrived(kind, o) {
  var v = kind === "app" ? o.added : kind === "plugin" ? o.add : o.updated, day = typeof v === "string" ? v.slice(0, 10) : ""
  return DATE_RE.test(day) ? day : ""
}
var SORTS = ["", "new", "popular", "name"]
function sortMode(v) { return typeof v === "string" && SORTS.indexOf(v) > 0 ? v : "" }
// A sorted copy; the given list is never changed. Ties keep the order they came in. Entries with no date go last.
function sortItems(list, mode) {
  if (!Array.isArray(list)) return []
  var how = sortMode(mode), rows = [], out = [], i
  if (how === "") return list
  for (i = 0; i < list.length; i++) rows.push({ n: i, it: list[i] })
  rows.sort(function(a, b) {
    var x = a.it, y = b.it
    if (how === "new" && x.when !== y.when) return x.when === "" ? 1 : y.when === "" ? -1 : x.when < y.when ? 1 : -1
    if (how !== "name" && x.pop !== y.pop) return y.pop - x.pop
    if (how === "name" && x.nameLow !== y.nameLow) return x.nameLow < y.nameLow ? -1 : 1
    return a.n - b.n
  })
  for (i = 0; i < rows.length; i++) out.push(rows[i].it)
  return out
}

// A theme's folder name on this computer (~/.config/omarchy/themes/<name>), as the catalog gives it.
var THEME_RE = /^[a-z0-9][a-z0-9-]{0,63}$/

// A developer's name as the store's own address for it: lower case, every run of other characters one "-".
// The store's page is omarchystore.com/developer/<slug>/; the same rule here, so both show the same entries.
function devSlug(name) {
  var s = (typeof name === "string" ? name : "").toLowerCase().trim().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
  return s === "" ? "unknown" : s.slice(0, 80)
}
function ownerOf(repo) { var s = typeof repo === "string" ? repo : "", n = s.indexOf("/"); return n > 0 && n < 80 ? devSlug(s.slice(0, n)) : "" }
// What the search line holds after a click on a developer's name: "by:<name>".
function devQuery(name) { var n = clean(name, 60); return n === "" ? "" : "by:" + n }
// Everything by one developer, as the store lists it: apps under that developer name (or, when there are none,
// apps whose source repository belongs to that name), themes by that author (or repository owner), plugins by that
// author. Most popular first, then by name.
function byDeveloper(items, name, limit) {
  var slug = devSlug(name), apps = [], owned = [], rest = [], i, it
  if (!Array.isArray(items) || clean(name, 60) === "") return []
  for (i = 0; i < items.length; i++) {
    it = items[i]
    if (it.kind === "app") { if (it.dev === slug) apps.push(it); else if (it.own === slug) owned.push(it) }
    else if (it.dev === slug || (it.kind === "theme" && it.dev === "" && it.own === slug)) rest.push(it)
  }
  var out = (apps.length > 0 ? apps : owned).concat(rest)
  out.sort(function(a, b) { return (a.kind === b.kind ? 0 : a.kind === "app" ? -1 : b.kind === "app" ? 1 : a.kind === "theme" ? -1 : 1) || (b.pop || 0) - (a.pop || 0) || (a.nameLow < b.nameLow ? -1 : a.nameLow > b.nameLow ? 1 : 0) })
  return out.slice(0, limit > 0 ? limit : 400)
}

function item(kind, o, tag) {
  if (!o || typeof o !== "object" || typeof o.id !== "string" || !ID_RE.test(o.id)) return null
  var name = clean(o.name, 60)
  if (name === "") return null
  // An app's long text is only cut and checked when its page is opened (see the end of this function).
  var about = kind === "app" ? "" : brief(o.description, 700)
  var summary = kind === "app" ? clean(o.summary, 160) : about.slice(0, 160)
  var by = clean(kind === "app" ? o.developer : o.author, 60)
  var colors = []
  if (kind === "theme" && Array.isArray(o.palette))
    for (var i = 0; i < o.palette.length && colors.length < 9; i++) if (typeof o.palette[i] === "string" && HEX_RE.test(o.palette[i])) colors.push(o.palette[i])
  var from = kind === "app" ? origin(o) : { pkgs: [], method: "", repo: "", pkg: "", size: "", updated: "" }
  var it = { kind: kind, id: o.id, name: name, summary: summary, about: about, by: by, license: licence(o.license), version: version(o), colors: colors,
           added: "", when: arrived(kind, o), pop: popularity(kind, o), pkgs: from.pkgs, method: from.method, repo: from.repo, pkg: from.pkg, size: from.size, updated: from.updated,
           tag: tag, cat: kind === "theme" ? "themes" : (typeof o.category === "string" ? o.category : ""),
           install: kind === "theme" && typeof o.install_name === "string" && THEME_RE.test(o.install_name) ? o.install_name : "",
           dev: by === "" ? "" : devSlug(by), own: ownerOf(kind === "app" ? o.github : o.repo),
           nameLow: name.toLowerCase(), low: (name + " " + o.id + " " + summary + " " + tag + " " + by).toLowerCase() }
  if (kind === "app" && typeof o.description === "string" && o.description !== "") later(it, o.description)
  return it
}
// "about" worked out the first time it is read, then kept as a plain value.
function later(it, raw) {
  Object.defineProperty(it, "about", { enumerable: true, configurable: true,
    get: function() { var v = brief(raw, 700); Object.defineProperty(it, "about", { value: v, writable: true, enumerable: true, configurable: true }); return v },
    set: function(v) { Object.defineProperty(it, "about", { value: v, writable: true, enumerable: true, configurable: true }) } })
}
// A short mark of a catalog text: has this exact text been read before? (its size, its start with the day it was made, its end)
function stamp(text) { return typeof text === "string" && text.length > 0 ? text.length + ":" + text.slice(0, 80) + ":" + text.slice(-40) : "" }

function parseCatalog(text) {
  var out = { items: [], featured: [], fresh: [], sections: [], made: "", valid: false }
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_CATALOG_BYTES) return out
  var o
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o) || !Array.isArray(o.apps)) return out
  var tags = {}, i, c
  if (Array.isArray(o.categories)) for (i = 0; i < o.categories.length && i < 100; i++) {
    c = o.categories[i]
    if (c && typeof c.id === "string" && ID_RE.test(c.id)) tags["c:" + c.id] = clean(c.name, 30)
  }
  // New Apps, as the store counts them: first listed in the 30 days before this catalog was made, bulk imports left out.
  var DAY_RE = /^\d{4}-\d{2}-\d{2}$/, made = typeof o.generated_at === "string" ? o.generated_at.slice(0, 10) : "", madeAt = DAY_RE.test(made) ? Date.parse(made + "T00:00:00Z") : NaN, fresh = []
  out.made = DAY_RE.test(made) ? made : ""
  var apps = {}, seen = {}, it
  for (i = 0; i < o.apps.length && out.items.length < MAX_ITEMS; i++) {
    c = o.apps[i]
    if (!c || c.archived === true || c.available === false) continue
    it = item("app", c, typeof c.category === "string" ? (tags["c:" + c.category] || "") : "")
    if (!it || seen["a:" + it.id]) continue
    seen["a:" + it.id] = true; apps["a:" + it.id] = it; out.items.push(it)
    if (typeof c.added === "string" && DAY_RE.test(c.added) && c.added_bulk !== true && !isNaN(madeAt)) {
      var age = (madeAt - Date.parse(c.added + "T00:00:00Z")) / 86400000
      if (age >= -1 && age <= 30) { it.added = c.added; fresh.push([c.added, fresh.length, it]) }
    }
  }
  if (Array.isArray(o.themes)) for (i = 0; i < o.themes.length && out.items.length < MAX_ITEMS; i++) {
    c = o.themes[i]
    if (!c || c.archived === true) continue
    it = item("theme", c, "")
    if (!it || seen["t:" + it.id]) continue
    seen["t:" + it.id] = true; out.items.push(it)
  }
  // Front page: the store's own picks, in the store's own order.
  var picks = [], f = o.featured
  if (f && typeof f === "object") {
    if (Array.isArray(f.hero)) for (i = 0; i < f.hero.length && i < 20; i++) if (f.hero[i]) picks.push(f.hero[i].app)
    if (Array.isArray(f.collections) && f.collections[0] && Array.isArray(f.collections[0].apps))
      for (i = 0; i < f.collections[0].apps.length && i < 40; i++) picks.push(f.collections[0].apps[i])
  }
  var used = {}
  for (i = 0; i < picks.length && out.featured.length < MAX_PICKS; i++) {
    if (typeof picks[i] !== "string" || used["a:" + picks[i]] || !apps["a:" + picks[i]]) continue
    used["a:" + picks[i]] = true; out.featured.push(apps["a:" + picks[i]])
  }
  // Shelves for the front page: featured, then the store's categories in the store's order, then themes.
  var counts = {}
  for (i = 0; i < out.items.length; i++) counts["c:" + out.items[i].cat] = (counts["c:" + out.items[i].cat] || 0) + 1
  fresh.sort(function(a, b) { return a[0] < b[0] ? 1 : a[0] > b[0] ? -1 : a[1] - b[1] })   // newest first
  for (i = 0; i < fresh.length; i++) out.fresh.push(fresh[i][2])
  if (out.featured.length > 0) out.sections.push({ id: "featured", name: "", count: Math.min(out.featured.length, MAX_FEATURED) })
  if (out.fresh.length > 0) out.sections.push({ id: "new", name: "", count: out.fresh.length })
  if (Array.isArray(o.categories)) for (i = 0; i < o.categories.length && i < 100; i++) {
    c = o.categories[i]
    if (c && typeof c.id === "string" && tags["c:" + c.id] && counts["c:" + c.id] && c.id !== "themes" && c.id !== "featured" && c.id !== "new")
      out.sections.push({ id: c.id, name: tags["c:" + c.id], count: counts["c:" + c.id] })
  }
  if (counts["c:themes"]) out.sections.push({ id: "themes", name: "", count: counts["c:themes"] })
  out.valid = true
  return out
}

// The Featured shelf: the store's picks in the store's order, those with a shipped logo. The store lists brand-new
// apps first and many of those have no logo yet; they stay out of the shelf while enough picks have one.
var MAX_PICKS = 60, MAX_FEATURED = 12
function featuredPicks(list, icons) {
  var have = [], rest = [], i
  if (!Array.isArray(list)) return have
  for (i = 0; i < list.length; i++) (iconFile(icons, list[i]) !== "" ? have : rest).push(list[i])
  return (have.length >= 5 ? have : have.concat(rest)).slice(0, MAX_FEATURED)
}

function sectionItems(catalog, id) {
  if (!catalog || !Array.isArray(catalog.items)) return []
  if (id === "featured") return catalog.featured.slice(0, MAX_FEATURED)
  if (id === "new") return Array.isArray(catalog.fresh) ? catalog.fresh : []
  var out = []
  for (var i = 0; i < catalog.items.length; i++) if (catalog.items[i].cat === id) out.push(catalog.items[i])
  return out
}

// A picture for each shelf, from the bar's icon font. Unknown shelves get a plain grid.
var GLYPHS = { featured: "\u{F04CE}", "new": "\u{F0394}", ai: "\u{F06A9}", browsers: "\u{F059F}", communication: "\u{F0369}", "developer-tools": "\u{F0174}",
  docks: "\u{F10A9}", education: "\u{F0474}", games: "\u{F0297}", graphics: "\u{F03D8}", media: "\u{F040C}", productivity: "\u{F00D6}",
  security: "\u{F099D}", terminal: "\u{F018D}", utilities: "\u{F1064}", "video-audio": "\u{F0FCE}", themes: "\u{F1813}", plugins: "\u{F0431}",
  "plugin:widgets": "\u{F072C}", "plugin:productivity": "\u{F00D6}", "plugin:system": "\u{F0493}", "plugin:desktop": "\u{F0379}", "plugin:appearance": "\u{F03D8}",
  "plugin:hardware": "\u{F061A}", "plugin:developer": "\u{F0174}", "plugin:kids": "\u{F18FB}", "plugin:other": "\u{F01D8}" }

function glyph(id) { return GLYPHS.hasOwnProperty(id) ? GLYPHS[id] : "\u{F0570}" }

// Every word typed must appear somewhere in the entry; a match in the name ranks first.
function search(items, query, limit) {
  var q = clean(query, 64).toLowerCase()
  if (q === "" || !Array.isArray(items)) return []
  if (q.indexOf("by:") === 0) return byDeveloper(items, q.slice(3), limit)       // a click on a developer's name
  var words = q.split(" "), hits = [], i, j, it, ok, score
  for (i = 0; i < items.length; i++) {
    it = items[i]; ok = true
    for (j = 0; j < words.length && ok; j++) ok = it.low.indexOf(words[j]) !== -1
    if (!ok) continue
    score = it.nameLow === q ? 0 : it.nameLow.indexOf(q) === 0 ? 1 : it.nameLow.indexOf(q) !== -1 ? 2 : it.id.indexOf(q) !== -1 ? 3 : 4
    hits.push({ s: score, n: i, it: it })
  }
  hits.sort(function(a, b) { return a.s - b.s || a.n - b.n })
  var out = []
  for (i = 0; i < hits.length && i < limit; i++) out.push(hits[i].it)
  return out
}

// The store page of an entry. Built only from a checked id, and handed to xdg-open as one argument, not through a shell.
function pageUrl(kind, id) {
  if ((kind !== "app" && kind !== "theme" && kind !== "plugin") || typeof id !== "string" || !ID_RE.test(id)) return ""
  return "https://omarchystore.com/" + kind + "/" + id + "/"
}

// The same page as a path for the store app: "/app/<id>/". Same checks as pageUrl.
function pagePath(kind, id) {
  if ((kind !== "app" && kind !== "theme" && kind !== "plugin") || typeof id !== "string" || !ID_RE.test(id)) return ""
  return "/" + kind + "/" + id + "/"
}

// Opens one page inside the Omarchy Store app. Fixed text; the page arrives as arguments ($1 = path for the app,
// $2 = the same page's web address) and is never read as shell code.
// - No app installed: the page opens in the browser.
// - The app knows `--open <path>`: it shows that page in its window and brings the window forward.
// - An older app answers "unknown option" (exit 2): the store is opened or brought forward, as before.
function openInAppScript() {
  return 'a="$HOME/.local/bin/omarchy-store-desktop"; [ -x "$a" ] || a=$(command -v omarchy-store-desktop) || exec xdg-open "$2"; '
    + '"$a" --open "$1"; [ $? -eq 2 ] || exit 0; "$a" & sleep 0.4; exec omarchy-launch-or-focus com.omarchystore.Store true'
}

// The store's looks: Glass (in its three shades: Glass, Dark, White) or Terminal (wearing a theme).
// Anything else in the saved settings means the default.
function look(v) { return v === "terminal" ? "terminal" : "glass" }
function glassMode(v) { return v === "dark" || v === "white" ? v : "glass" }

// The theme Terminal wears, as saved: "<id>|#background|#foreground|#accent". "" = the desktop's own theme.
var WEAR_RE = /^([a-z0-9][a-z0-9._+-]{0,63})\|(#[0-9a-fA-F]{6})\|(#[0-9a-fA-F]{6})\|(#[0-9a-fA-F]{6})$/
function wearPref(v) { return typeof v === "string" && WEAR_RE.test(v) ? v : "" }
function parseWear(v) {
  var p = typeof v === "string" ? WEAR_RE.exec(v) : null
  return p ? { id: p[1], background: p[2], foreground: p[3], accent: p[4] } : null
}
// What to save to wear a catalog theme: its background, text and accent colours (the store lists a theme's colours
// as background, accent, six terminal colours, text). "" when the theme has no usable colours.
function wearOf(entry) {
  if (!entry || entry.kind !== "theme" || typeof entry.id !== "string" || !ID_RE.test(entry.id) || !Array.isArray(entry.colors) || entry.colors.length < 2) return ""
  var bg = entry.colors[0], ac = entry.colors[1], fg = entry.colors.length >= 9 ? entry.colors[8] : bg   // no text colour: palette() picks one that reads
  return wearPref(entry.id + "|" + bg + "|" + fg + "|" + ac)
}

// ---- Colours, by the store's own rules (skin.js): the theme gives background and accent, text must always read ----
function rgb(c) {
  if (typeof c !== "string") return null
  var h = /^#(?:[0-9a-fA-F]{2})?([0-9a-fA-F]{6})$/.exec(c)
  return h ? [parseInt(h[1].slice(0, 2), 16), parseInt(h[1].slice(2, 4), 16), parseInt(h[1].slice(4, 6), 16)] : null
}
function lum(c) {
  var v = rgb(c)
  if (!v) return 0
  function f(x) { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4) }
  return 0.2126 * f(v[0]) + 0.7152 * f(v[1]) + 0.0722 * f(v[2])
}
function contrast(a, b) { var x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }
function mix(a, b, k) {
  var x = rgb(a), y = rgb(b)
  if (!x || !y) return a
  var out = "#"
  for (var i = 0; i < 3; i++) out += ("0" + Math.round(x[i] * k + y[i] * (1 - k)).toString(16)).slice(-2)
  return out
}
// Text colour that reads on a filled button of colour c.
function ink(c) { return contrast("#0b0a16", c) >= contrast("#ffffff", c) ? "#0b0a16" : "#ffffff" }

var SHADES = {
  glass: { bg0: "#241d4a", bg1: "#141127", bg2: "#0b0a16", fg: "#f5f3ff", accent: "#4CC2FF" },
  dark: { bg0: "#232326", bg1: "#1c1c1e", bg2: "#161618", fg: "#f2f2f7", accent: "#0a84ff" },
  white: { bg0: "#ffffff", bg1: "#ffffff", bg2: "#f5f5f7", fg: "#1d1d1f", accent: "#0071e3" }
}

// The colours of the mini store. null = Terminal in the desktop's own theme (the shell's colours are used).
function palette(lookName, shade, theme) {
  var p
  if (look(lookName) === "terminal") {
    if (!theme || !rgb(theme.background)) return null
    var bg = theme.background, safe = contrast("#f2f5fa", bg) >= contrast("#101318", bg) ? "#f2f5fa" : "#101318"
    var fg = rgb(theme.foreground) ? theme.foreground : safe
    if (contrast(fg, bg) < 4.5) fg = safe
    var ac = rgb(theme.accent) ? theme.accent : "#7aa2f7"
    for (var k = 0.45; contrast(ac, bg) < 2.2 && k > 0; k -= 0.15) ac = mix(ac, safe, k)   // the theme's hue, lifted until visible
    p = { bg0: bg, bg1: bg, bg2: bg, fg: fg, accent: ac }
  } else {
    var s = SHADES[glassMode(shade)]
    p = { bg0: s.bg0, bg1: s.bg1, bg2: s.bg2, fg: s.fg, accent: s.accent }
  }
  p.ink = ink(p.accent)
  p.light = lum(p.bg1) > 0.4
  return p
}

// ---- The store's More and Community links. Fixed addresses; they open in the browser on a click. ----
var LINKS = {
  submit: "https://omarchystore.com/submit/", developers: "https://omarchystore.com/developers/", contact: "https://omarchystore.com/contact/",
  legal: "https://omarchystore.com/legal/", about: "https://omarchystore.com/about/", desktop: "https://omarchystore.com/get-desktop/",
  discord: "https://discord.gg/zC5P7VtcZH", youtube: "https://www.youtube.com/@OmarchyStore", tiktok: "https://www.tiktok.com/@omarchy.store",
  x: "https://x.com/omarchystore", telegram: "https://t.me/omarchystore"
}
function linkUrl(id) { return typeof id === "string" && Object.prototype.hasOwnProperty.call(LINKS, id) ? LINKS[id] : "" }

// The list of app icons shipped with this plugin (assets/icons/index.json): ids only, each one checked.
function parseIconIndex(text) {
  var out = {}, o
  if (typeof text !== "string" || text.length === 0 || text.length > 1024 * 1024) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!Array.isArray(o)) return out
  for (var i = 0; i < o.length && i < MAX_ITEMS; i++) if (typeof o[i] === "string" && ID_RE.test(o[i])) out["i:" + o[i]] = true
  return out
}

// assets/icon-tones.json: the icons with a see-through background whose artwork is dark, or pale. A dark one gets a
// light plate on the dark looks, a pale one a dark plate on the White look; otherwise it all but disappears.
function parseTones(text) {
  var out = {}, o
  if (typeof text !== "string" || text.length === 0 || text.length > 256 * 1024) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object") return out
  var kinds = [["dark", "d:"], ["light", "l:"]]
  for (var k = 0; k < kinds.length; k++) { var l = o[kinds[k][0]]
    if (Array.isArray(l)) for (var i = 0; i < l.length && i < MAX_ITEMS; i++) if (typeof l[i] === "string" && ID_RE.test(l[i])) out[kinds[k][1] + l[i]] = true }
  return out
}
// "light", "dark" or "" (no plate) for an entry's icon on a light or a dark look.
function iconPlate(tones, entry, lightLook) {
  if (!tones || !entry || entry.kind !== "app" || typeof entry.id !== "string") return ""
  if (lightLook !== true && tones["d:" + entry.id] === true) return "light"
  if (lightLook === true && tones["l:" + entry.id] === true) return "dark"
  return ""
}

// File name of an entry's shipped icon, or "" when there is none. The id is checked again here.
function iconFile(icons, entry) {
  if (!icons || !entry || entry.kind !== "app" || typeof entry.id !== "string" || !ID_RE.test(entry.id) || icons["i:" + entry.id] !== true) return ""
  return "assets/icons/" + entry.id + ".png"
}

// The same for a plugin the store has an icon for (assets/plugin-icons/).
function pluginIconFile(icons, entry) {
  if (!icons || !entry || entry.kind !== "plugin" || typeof entry.id !== "string" || !ID_RE.test(entry.id) || icons["i:" + entry.id] !== true) return ""
  return "assets/plugin-icons/" + entry.id + ".png"
}

// The letter drawn on an entry without an icon.
function initial(name) {
  var s = clean(name, 60)
  return s === "" ? "?" : String.fromCodePoint(s.codePointAt(0)).toUpperCase()
}

// ---- Plugins: the list shipped with this plugin (assets/plugins.json), the store's copy of the Omarchy plugin marketplace ----
function parsePlugins(text) {
  var out = { items: [], sections: [], valid: false }
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_CATALOG_BYTES) return out
  var o
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o) || !Array.isArray(o.plugins)) return out
  var names = {}, counts = {}, seen = {}, i, c
  if (Array.isArray(o.categories)) for (i = 0; i < o.categories.length && i < 100; i++) {
    c = o.categories[i]
    if (c && typeof c.id === "string" && ID_RE.test(c.id)) names["c:" + c.id] = clean(c.name, 30)
  }
  for (i = 0; i < o.plugins.length && out.items.length < 20000; i++) {
    c = o.plugins[i]
    if (!c || typeof c !== "object" || typeof c.id !== "string" || !ID_RE.test(c.id) || seen["p:" + c.id]) continue
    var name = clean(c.n, 60)
    if (name === "") continue
    var cat = typeof c.c === "string" && names["c:" + c.c] ? c.c : "other", summary = clean(c.d, 200), by = clean(c.a, 60), v = clean(c.v, 24)
    if (c.id === "omarchy-store" && by === "Kernlux Development Labs") v = VERSION            // this plugin's own page: the version that is running
    seen["p:" + c.id] = true; counts["c:" + cat] = (counts["c:" + cat] || 0) + 1
    out.items.push({ kind: "plugin", id: c.id, name: name, summary: summary, about: summary, by: by, license: clean(c.l, 40),
                     version: /^[0-9A-Za-z][0-9A-Za-z._+~-]{0,23}$/.test(v) ? v : "", colors: [], verified: c.ok === true, when: arrived("plugin", c), pop: popularity("plugin", c),
                     tag: names["c:" + cat] || "", cat: "plugin:" + cat, dev: by === "" ? "" : devSlug(by), own: "", nameLow: name.toLowerCase(), low: (name + " " + c.id + " " + summary + " " + by).toLowerCase() })
  }
  if (Array.isArray(o.categories)) for (i = 0; i < o.categories.length && i < 100; i++) {
    c = o.categories[i]
    if (c && typeof c.id === "string" && names["c:" + c.id] && counts["c:" + c.id]) { out.sections.push({ id: "plugin:" + c.id, name: names["c:" + c.id], count: counts["c:" + c.id] }); counts["c:" + c.id] = 0 }
  }
  if (counts["c:other"]) out.sections.push({ id: "plugin:other", name: names["c:other"] || "Other", count: counts["c:other"] })
  out.valid = out.items.length > 0
  return out
}

// ---- Translated category names and app texts (assets/translations/<language>.json), the store's own translations ----
var LANGS = ["es", "fr", "it", "de", "el", "ru", "zh", "ja"]

// The languages the widget can be switched to, with their own names. "" = follow the shell's language.
var LANGUAGE_NAMES = [["en", "English"], ["es", "Espa\u00f1ol"], ["fr", "Fran\u00e7ais"], ["it", "Italiano"], ["de", "Deutsch"],
  ["el", "\u0395\u03bb\u03bb\u03b7\u03bd\u03b9\u03ba\u03ac"], ["ru", "\u0420\u0443\u0441\u0441\u043a\u0438\u0439"], ["zh", "\u4e2d\u6587"], ["ja", "\u65e5\u672c\u8a9e"]]

// A saved language choice: one of the codes above, or "" for anything else.
function lang(v) {
  if (typeof v !== "string") return ""
  for (var i = 0; i < LANGUAGE_NAMES.length; i++) if (LANGUAGE_NAMES[i][0] === v) return v
  return ""
}

// The widget's own words in a chosen language (i18n/<code>.json): plain strings, or plural forms.
function parseStrings(text) {
  var out = {}, o
  if (typeof text !== "string" || text.length === 0 || text.length > 200000) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o)) return out
  for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k) && /^[A-Za-z]{1,40}$/.test(k)) {
    if (typeof o[k] === "string") out["s:" + k] = clean(o[k], MAX_WORD)
    else if (o[k] && typeof o[k] === "object" && !Array.isArray(o[k])) {
      var forms = {}
      for (var f in o[k]) if (Object.prototype.hasOwnProperty.call(o[k], f) && /^(zero|one|two|few|many|other)$/.test(f) && typeof o[k][f] === "string") forms[f] = clean(o[k][f], MAX_WORD)
      out["s:" + k] = forms
    }
  }
  return out
}

// Which plural form a count takes in the widget's languages.
function pluralForm(code, n) {
  if (code === "zh" || code === "ja") return "other"
  if (code === "fr") return n === 0 || n === 1 ? "one" : "other"
  if (code === "ru") {
    var d = n % 10, h = n % 100
    if (d === 1 && h !== 11) return "one"
    if (d >= 2 && d <= 4 && (h < 12 || h > 14)) return "few"
    return "many"
  }
  return n === 1 ? "one" : "other"
}

// A word from the chosen language, or "" so the caller falls back to the shell's own lookup.
var MAX_WORD = 400   // the longest sentence in any word list is well under this; a check keeps it so
function word(strings, key) {
  var v = strings ? strings["s:" + key] : null
  if (v && typeof v === "object") v = v.other
  return typeof v === "string" ? v : ""
}

function wordFor(strings, code, key, n) {
  var v = strings ? strings["s:" + key] : null
  if (!v || typeof v !== "object") return word(strings, key)
  var s = v[pluralForm(code, n)]
  return typeof s === "string" && s !== "" ? s : (typeof v.other === "string" ? v.other : "")
}

// File name for a language code, or "" (English, or a language the store has no texts for).
function translationFile(code) {
  var c = typeof code === "string" ? code.toLowerCase().split(/[-_]/)[0] : ""
  return LANGS.indexOf(c) !== -1 ? "assets/translations/" + c + ".json" : ""
}

function parseTranslations(text) {
  var out = { cats: {}, apps: {}, valid: false }
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_CATALOG_BYTES) return out
  var o, k, n = 0
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o)) return out
  if (o.cats && typeof o.cats === "object" && !Array.isArray(o.cats))
    for (k in o.cats) if (Object.prototype.hasOwnProperty.call(o.cats, k) && ID_RE.test(k) && clean(o.cats[k], 30) !== "") out.cats["c:" + k] = clean(o.cats[k], 30)
  if (o.apps && typeof o.apps === "object" && !Array.isArray(o.apps))
    for (k in o.apps) if (Object.prototype.hasOwnProperty.call(o.apps, k) && ID_RE.test(k) && Array.isArray(o.apps[k]) && n++ < MAX_ITEMS)
      out.apps["a:" + k] = [clean(o.apps[k][0], 160), brief(o.apps[k][1], 400)]
  out.valid = true
  return out
}

// Puts the parts together for the mini store: catalog + plugins, with translated names and texts where there are any.
// Returns a new object; the English text stays searchable.
// The version in this plugin's own manifest.json as it is on disk now. After an update the files are new while the
// bar still runs the code it started with, so this can be newer than VERSION until the shell restarts.
function manifestVersion(text) {
  var o
  if (typeof text !== "string" || text.length === 0 || text.length > 8000) return ""
  try { o = JSON.parse(text) } catch (e) { return "" }
  return o && typeof o === "object" && typeof o.version === "string" && /^\d{1,4}\.\d{1,4}\.\d{1,4}$/.test(o.version) ? o.version : ""
}
// ---- "Check for update": on a click, one small download of DATA: the manifest of the newest release, to read its
// version number. Nothing is installed and no code is fetched or run. One fixed https address, 4 KiB at most, 15 s at
// most, no redirects, nothing written to disk. The text is parsed by manifestVersion() like our own manifest.
var VERSION_URL = "https://raw.githubusercontent.com/Kernlux/omarchy-store-plugin/main/manifest.json"
function versionCheckScript() {
  return '[ "$1" = "' + VERSION_URL + '" ] || exit 2; '
    + 'curl --proto =https --proto-redir =https --tlsv1.2 --max-redirs 0 --max-filesize 4096 --max-time 15 -fs -- "$1" | head -c 4096'
}
function versionParts(v) { var m = /^(\d{1,4})\.(\d{1,4})\.(\d{1,4})$/.exec(typeof v === "string" ? v : ""); return m ? [Number(m[1]), Number(m[2]), Number(m[3])] : null }
// "newer" (the release is newer than what is on this computer), "same" (nothing newer) or "" (the answer was not a version).
function versionAnswer(text, here) {
  var a = versionParts(manifestVersion(text)), b = versionParts(here)
  if (!a || !b) return ""
  for (var i = 0; i < 3; i++) if (a[i] !== b[i]) return a[i] > b[i] ? "newer" : "same"
  return "same"
}
// Shown, never run: what the person types to update.
var UPDATE_HINT = "omarchy plugin update " + PLUGIN_ID
// "Update now": Omarchy's own floating terminal, and the one fixed line it runs there. The terminal says what it is
// about to do and waits for Enter before the update and again before the restart; Ctrl+C at either leaves. Nothing
// in the line comes from data, nothing is piped into a shell, and the plugin itself downloads nothing.
var UPDATE_TERMINAL = "omarchy-launch-floating-terminal-with-presentation"
function updateScript() {
  return 'echo "Omarchy Store plugin: update"; echo; echo "This runs Omarchy\'s own updater for this plugin:"; echo "  ' + UPDATE_HINT + ' --yes"; echo "then, after one more Enter:"; echo "  omarchy restart shell"; echo; '
    + 'read -r -p "Press Enter to update, or Ctrl+C to leave. " _; echo; '
    + 'if ' + UPDATE_HINT + ' --yes; then echo; read -r -p "Press Enter to restart the bar, or Ctrl+C to do it later. " _; omarchy restart shell; '
    + 'else echo; echo "The update did not work. Nothing was restarted."; false; fi'
}
function restartNeeded(disk) { return typeof disk === "string" && disk !== "" && disk !== VERSION }

// The number of plugins in the shipped list (assets/plugins-head.json), for the front page's tile: the long list
// itself is only read when it is needed.
function parsePluginHead(text) {
  var o
  if (typeof text !== "string" || text.length === 0 || text.length > 200) return 0
  try { o = JSON.parse(text) } catch (e) { return 0 }
  return o && typeof o === "object" && typeof o.count === "number" && isFinite(o.count) && o.count > 0 && o.count <= 20000 ? Math.floor(o.count) : 0
}
// Do these saved or recently viewed keys name a plugin?
function hasPluginKey(keys) { return typeof keys === "string" && /(^|,)p:/.test(keys) }

function assemble(catalog, plugins, tr, dates, pluginTotal) {
  if (!catalog || !catalog.valid) return null
  var t = tr && tr.valid ? tr : { cats: {}, apps: {} }, days = dates && typeof dates === "object" ? dates : {}
  function catName(id, name) { return t.cats["c:" + id] || name }
  function one(it) {
    var x = it.kind === "app" ? t.apps["a:" + it.id] : null, tag = it.kind === "theme" ? it.tag : catName(it.cat.replace(/^plugin:/, ""), it.tag)
    // A theme the catalog has no date for: the day of its last change, from the list shipped with this plugin.
    var day = it.kind === "theme" && it.when === "" && typeof days["t:" + it.id] === "string" ? days["t:" + it.id] : ""
    if (!x && tag === it.tag && day === "") return it
    var c = {}
    for (var k in it) c[k] = it[k]
    c.tag = tag
    if (day !== "") c.when = day
    if (x) { if (x[0] !== "") c.summary = x[0]; if (x[1] !== "") c.about = x[1]; c.low = it.low + " " + x[0].toLowerCase() }
    return c
  }
  var out = { items: [], featured: [], fresh: [], sections: [], pluginSections: [], pluginCount: 0, made: typeof catalog.made === "string" ? catalog.made : "", valid: true }, byId = {}, i, it
  for (i = 0; i < catalog.items.length; i++) { it = one(catalog.items[i]); out.items.push(it); if (it.kind === "app") byId["a:" + it.id] = it }
  for (i = 0; i < catalog.featured.length; i++) out.featured.push(byId["a:" + catalog.featured[i].id] || catalog.featured[i])
  if (Array.isArray(catalog.fresh)) for (i = 0; i < catalog.fresh.length; i++) out.fresh.push(byId["a:" + catalog.fresh[i].id] || catalog.fresh[i])
  for (i = 0; i < catalog.sections.length; i++) out.sections.push({ id: catalog.sections[i].id, name: catName(catalog.sections[i].id, catalog.sections[i].name), count: catalog.sections[i].count })
  if (plugins && plugins.valid) {
    for (i = 0; i < plugins.items.length; i++) out.items.push(one(plugins.items[i]))
    for (i = 0; i < plugins.sections.length; i++) out.pluginSections.push({ id: plugins.sections[i].id, name: catName(plugins.sections[i].id.replace(/^plugin:/, ""), plugins.sections[i].name), count: plugins.sections[i].count })
    out.pluginCount = plugins.items.length
    out.sections.push({ id: "plugins", name: "", count: plugins.items.length })
  } else if (plugins === undefined) out.sections.push({ id: "plugins", name: "", count: typeof pluginTotal === "number" && pluginTotal > 0 ? pluginTotal : -1 })   // not read yet
  return out
}

// The shell's language from its settings file (~/.config/omarchy/language) or, failing that, from $LANG.
function systemLanguage(fileText, envLang) {
  var a = typeof fileText === "string" ? fileText.trim().toLowerCase().split(/[-_.]/)[0] : ""
  if (lang(a) !== "") return a
  var b = typeof envLang === "string" ? envLang.trim().toLowerCase().split(/[-_.]/)[0] : ""
  return lang(b) !== "" ? b : "en"
}

// A count as text. Plain digits: the same on every Omarchy version.
function num(n) { return typeof n === "number" && isFinite(n) ? String(Math.max(0, Math.floor(n))) : "0" }

// File name of a theme's shipped preview picture, or "" when there is none. Same checks as iconFile.
function previewFile(previews, entry) {
  if (!previews || !entry || entry.kind !== "theme" || typeof entry.id !== "string" || !ID_RE.test(entry.id) || previews["i:" + entry.id] !== true) return ""
  return "assets/previews/" + entry.id + ".jpg"
}

// ---- The Store Helper: answers common questions from fixed text and the local catalog. No AI, no network. ----
// (English, like the helper on omarchystore.com.)
var STOP = { a: 1, an: 1, the: 1, i: 1, me: 1, my: 1, to: 1, "for": 1, of: 1, is: 1, are: 1, there: 1, some: 1, something: 1, like: 1, need: 1, want: 1, find: 1, show: 1, good: 1,
  best: 1, app: 1, apps: 1, "do": 1, how: 1, can: 1, install: 1, installing: 1, theme: 1, themes: 1, plugin: 1, plugins: 1, widget: 1, widgets: 1, command: 1, download: 1, omarchy: 1, get: 1, with: 1, on: 1, "in": 1, and: 1, or: 1, it: 1, that: 1, what: 1, which: 1, please: 1, any: 1, have: 1, you: 1, "this": 1 }
var ALT = { photoshop: "gimp krita", illustrator: "inkscape", premiere: "kdenlive", "final cut": "kdenlive", word: "libreoffice onlyoffice", excel: "libreoffice",
  office: "libreoffice onlyoffice", chrome: "chromium brave", notion: "anytype obsidian", evernote: "obsidian joplin", "file manager": "yazi nautilus thunar",
  password: "keepassxc bitwarden", torrent: "qbittorrent", "remote desktop": "rustdesk", "screen record": "obs", screenshot: "flameshot", pdf: "zathura okular",
  llm: "ollama", windows: "bottles lutris", mail: "thunderbird", email: "thunderbird", chat: "telegram signal", browser: "firefox brave chromium" }
var HELP_CHIPS = ["How do I install an app?", "Is this safe?", "How do I change the look?", "How do updates work?", "Something like Photoshop", "A password manager"]

function helpWords(q) {
  var out = [], parts = clean(q, 120).toLowerCase().split(/[^a-z0-9+#.-]+/)
  for (var i = 0; i < parts.length && out.length < 8; i++) if (parts[i].length > 1 && !STOP.hasOwnProperty(parts[i])) out.push(parts[i])
  return out
}

// The few entries that fit the words best: a name match counts most. kind "" = everything.
function helpFind(items, words, kind, max) {
  if (!Array.isArray(items) || words.length === 0) return []
  var hits = []
  for (var i = 0; i < items.length; i++) {
    var it = items[i], s = 0
    if (kind !== "" && it.kind !== kind) continue
    for (var w = 0; w < words.length; w++) {
      // every word that fits counts for much, so "video editor" prefers entries about both words
      if (it.nameLow === words[w]) s += 22
      else if (it.nameLow.indexOf(words[w]) !== -1) s += 13
      else if (it.low.indexOf(words[w]) !== -1) s += 10
    }
    if (s > 0) hits.push([s + (it.kind === "app" ? 4 : 0), i])   // apps first when it is close
  }
  hits.sort(function(a, b) { return b[0] - a[0] || a[1] - b[1] })
  var out = []
  for (var k = 0; k < hits.length && k < max; k++) out.push(items[hits[k][1]])
  return out
}

var HELP = [
  [/^(hi|hello|hey|yo|help)\b/, "", "Hi! I'm the Store Helper. Ask for an app (\"a password manager\", \"something like Photoshop\"), a theme or a plugin, or ask how installing, updates, looks or safety work. I answer from this computer; nothing you type leaves it."],
  [/\b(safe|secure|security|malware|trust|virus|hook|admin|privilege|privacy|track)/, "", "This widget never goes online, never asks for your password or admin rights, and installs nothing. It only reads files already on this computer. It opens the Omarchy Store app or your browser when you click a button. Apps in the store come from their developers' own public sources (Arch repos, the AUR, GitHub)."],
  [/\b(updates?|upgrade|outdated)\b/, "", "When updates are waiting, a banner shows on the front page with the number. Click it to see every package with its old and new version, then \"Open Updates in Omarchy Store\" to install them there. The number is as fresh as the last time your system or the store app checked."],
  [/\b(glass|terminal|dark|white|light|looks?|mode|appearance)\b/, "", "Two looks: Glass and Terminal, switched with the two buttons at the top. Glass comes in Glass, Dark and White (gear button, under Look). Terminal wears your Omarchy theme, or any theme in the store: open a theme and press \"Wear this theme\"."],
  [/\b(themes?|skins?|wear|colou?rs?|wallpapers?)\b/, "theme", "Open Themes on the front page to see every theme with a preview. \"Wear this theme\" puts its colours on this mini store. To put a theme on your desktop, open it in the store and follow its install line (omarchy-theme-install)."],
  [/\b(plugins?|widgets?|bar)\b/, "plugin", "Plugins add widgets and tools to the Omarchy bar and shell. Open Plugins on the front page and pick a category. Each one says if the Omarchy Plugin Marketplace has verified it. Plugins run with your own rights, so read the code of unverified ones first."],
  [/\b(install|download|command|set ?up|how (do|can) i get)\b/, "app", "Open the app's page here, then \"Open Omarchy Store app\" or \"Open on the web\". The store shows the install button and the exact command. Your own package manager does the install and asks you for the password; this widget installs nothing itself."],
  [/\b(languages?|english|spanish|french|german|italian|greek|russian|chinese|japanese|translat)/, "", "Press the gear button and pick a language. \"Same as system\" follows your Omarchy language. App descriptions and category names are translated; theme and plugin descriptions and this helper are in English."],
  [/\b(shortcuts?|keyboard|keys?|hotkeys?)\b/, "", "Type to search. Arrow keys move, Enter opens, Left or Escape goes back, Escape again closes. Tab moves to the next bar panel. Click the Omarchy Store wordmark to return to the front page."],
  [/\b(desktop app|store app|one.?click|get the app)\b/, "", "The Omarchy Store desktop app is the full store with install and update buttons. Get it from omarchystore.com (Desktop app). When it is installed, the buttons here open it; without it they open the website."],
  [/\b(remove|take ?down|delist|developers?|claim|submit|my app|missing)\b/, "", "Developers own their listings. Press the gear button: under More, \"Submit an App\" adds one and \"Developers: Claim or Remove\" explains how to claim or remove a listing."],
  [/\b(contact|report|bug|problem|broken|support|feedback|suggest)/, "", "Press the gear button: under More, \"Contact · Report · Suggest\" opens the store's contact page. Under Community you can reach us on Discord, Telegram, X, YouTube and TikTok."],
  [/\b(version|about|who (is|are|made|runs?)|what is (this|the store|omarchy store)|free|cost|price|paid)\b/, "", "Omarchy Store is an independent community project by Kernlux Development Labs, not affiliated with Omarchy or 37signals. It lists apps, themes and plugins for Omarchy Linux. Everything is free. This is version " + VERSION + " of the bar plugin."]
]

// -> { text, items }: a fixed answer for a known kind of question, plus the catalog entries that fit the words.
function helperAnswer(q, items) {
  var text = clean(q, 120).toLowerCase()
  if (text === "") return { text: HELP[0][2], items: [] }
  for (var k in ALT) if (ALT.hasOwnProperty(k) && (" " + text.replace(/[^a-z0-9]+/g, " ") + " ").indexOf(" " + k + " ") !== -1) text += " " + ALT[k]
  var words = helpWords(text)
  for (var i = 0; i < HELP.length; i++) if (HELP[i][0].test(text)) return { text: HELP[i][2], items: HELP[i][1] === "" ? [] : helpFind(items, words, HELP[i][1], 4) }
  var hits = helpFind(items, words, "", 5)
  if (hits.length > 0) return { text: "Here is what fits. Open one for details.", items: hits }
  return { text: "I couldn't find that in the catalog. Try other words, or browse the categories on the front page. If an app is missing, developers can submit it (gear button, under More).", items: [] }
}

// ---- New Apps: narrow the list by category and by the day an app was added. ----
// The categories that have new apps, most first: [{ id, name, count }].
function freshCats(list) {
  var seen = {}, out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length; i++) {
    var it = list[i], k = "c:" + it.cat
    if (!seen[k]) { seen[k] = { id: it.cat, name: it.tag, count: 0, at: out.length }; out.push(seen[k]) }
    seen[k].count++
  }
  out.sort(function(a, b) { return b.count - a.count || a.at - b.at })
  return out
}
// The days that have new apps, newest first: [{ day: "2026-12-13", count }]. cat "" = every category.
function freshDays(list, cat) {
  var seen = {}, out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length; i++) {
    var it = list[i], k = "d:" + it.added
    if ((cat !== "" && it.cat !== cat) || !DATE_RE.test(it.added)) continue
    if (!seen[k]) { seen[k] = { day: it.added, count: 0 }; out.push(seen[k]) }
    seen[k].count++
  }
  out.sort(function(a, b) { return a.day < b.day ? 1 : a.day > b.day ? -1 : 0 })
  return out
}
function freshFilter(list, cat, day) {
  var out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length; i++) if ((cat === "" || list[i].cat === cat) && (day === "" || list[i].added === day)) out.push(list[i])
  return out
}
// "2026-12-13" -> day and month numbers for display, or null.
function dayParts(day) {
  var p = typeof day === "string" ? /^(\d{4})-(\d{2})-(\d{2})$/.exec(day) : null
  return p && +p[2] >= 1 && +p[2] <= 12 && +p[3] >= 1 && +p[3] <= 31 ? { year: +p[1], month: +p[2], day: +p[3] } : null
}

// ---- Install, update and remove: handed to the Omarchy Store desktop app, never done here. ----
// The plugin runs no package command and asks for no password. It passes the app's id to the desktop app, which
// shows its own safety check and opens the user's terminal. Buttons appear only for what the installed desktop app
// says it accepts, in its own small file plugin-api.json.
var HAND_OFFS = ["install", "update", "remove"]
function parseApi(text) {
  var out = { open: false, install: false, update: false, remove: false, removeCheck: "" }
  if (typeof text !== "string" || text.length === 0 || text.length > 2048) return out
  var o
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o) || o.version !== 1 || !Array.isArray(o.actions)) return out
  for (var i = 0; i < o.actions.length && i < 16; i++) if (typeof o.actions[i] === "string" && HAND_OFFS.concat("open").indexOf(o.actions[i]) !== -1) out[o.actions[i]] = true
  // "query": this desktop app answers `--can-remove <id>` itself; Remove is then shown only after it said yes.
  if (o.removeCheck === "query") out.removeCheck = "query"
  return out
}
// The packages on this computer, from a read-only local list (`pacman -Qq`: no network, no privileges).
function installedCommand() { return "LC_ALL=C exec pacman -Qq" }
function parseInstalled(text) {
  var out = { known: false, has: {} }
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_OUTPUT) return out
  var lines = text.split("\n")
  for (var i = 0; i < lines.length && i < 20000; i++) { var n = lines[i].trim(); if (PKG_RE.test(n)) { out.has["p:" + n] = true; out.known = true } }
  return out
}
// "yes", "no", or "" when it cannot be told (no package list, or an app that is not a plain package).
function isInstalled(installed, entry) {
  if (!installed || !installed.known || !entry || entry.kind !== "app" || !Array.isArray(entry.pkgs) || entry.pkgs.length === 0) return ""
  for (var i = 0; i < entry.pkgs.length; i++) if (installed.has["p:" + entry.pkgs[i]] !== true) return "no"
  return "yes"
}
function hasUpdate(updates, entry) {
  if (!Array.isArray(updates) || !entry || !Array.isArray(entry.pkgs)) return false
  for (var i = 0; i < updates.length; i++) if (entry.pkgs.indexOf(updates[i].name) !== -1) return true
  return false
}
// ---- System apps are never offered for removal. ----
// The plugin keeps no list of its own. It reads Omarchy's own package lists (the files Omarchy installs from) and
// the catalog's source field. If those lists cannot be read, Remove is not offered for anything.
var BASE_FILES = ["omarchy-base.packages", "omarchy-other.packages", "omarchy-x86_64-only.packages", "omarchy-aarch64.packages", "omarchy-other-aarch64.packages"]
function baseFiles(omarchyPath) {
  var root = typeof omarchyPath === "string" && /^\/[A-Za-z0-9._\/-]{1,200}$/.test(omarchyPath) && omarchyPath.indexOf("..") === -1 ? omarchyPath.replace(/\/+$/, "") : "/usr/share/omarchy"
  return BASE_FILES.map(function(f) { return root + "/install/" + f })
}
function parseBase(text) {
  var out = { known: false, has: {} }
  return addBase(out, text, true)
}
// main = the base list itself; only that one can make the set "known".
function addBase(base, text, main) {
  var out = { known: !!(base && base.known), has: {} }, k, count = 0
  if (base && base.has) for (k in base.has) if (base.has[k] === true) out.has[k] = true
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_OUTPUT) return out
  var lines = text.split("\n")
  for (var i = 0; i < lines.length && i < 5000; i++) { var n = lines[i].replace(/#.*$/, "").trim(); if (PKG_RE.test(n)) { out.has["p:" + n] = true; count++ } }
  if (main === true && count >= 20) out.known = true
  return out
}
// May Remove be offered for this entry? Only a plain pacman/AUR app that is no part of Omarchy.
function removable(base, entry) {
  if (!base || base.known !== true || !entry || entry.kind !== "app" || !Array.isArray(entry.pkgs) || entry.pkgs.length === 0) return false
  if (entry.method !== "pacman" && entry.method !== "aur") return false
  if (entry.repo === "omarchy" || /^omarchy/.test(entry.id)) return false
  for (var i = 0; i < entry.pkgs.length; i++) if (base.has["p:" + entry.pkgs[i]] === true || /^omarchy/.test(entry.pkgs[i])) return false
  return true
}

// Which of install / update / remove to offer for this entry.
// okId: the app id the desktop app has just said yes to (only asked for when api.removeCheck is "query").
function handOffs(api, installed, updates, entry, base, okId) {
  var out = [], state = isInstalled(installed, entry)
  if (!api || state === "") return out
  if (state === "no" && api.install) out.push("install")
  if (state === "yes" && api.update && hasUpdate(updates, entry)) out.push("update")
  if (state === "yes" && api.remove && removable(base, entry) && (api.removeCheck !== "query" || (typeof okId === "string" && okId !== "" && okId === entry.id))) out.push("remove")
  return out
}
// The app to ask the desktop app about: one that passes every check of this plugin first. "" = nothing to ask.
function removeCandidate(api, installed, entry, base) {
  if (!api || api.remove !== true || api.removeCheck !== "query" || isInstalled(installed, entry) !== "yes" || !removable(base, entry)) return ""
  return typeof entry.id === "string" && /^[a-z0-9][a-z0-9._+-]{0,63}$/.test(entry.id) ? entry.id : ""
}
// Fixed text. $1 = the app's id (checked). The desktop app answers by exit code only: 0 = may be removed. Anything
// else, or no desktop app, means no Remove button. It opens no window and removes nothing.
function canRemoveScript() {
  return 'a="$HOME/.local/bin/omarchy-store-desktop"; [ -x "$a" ] || a=$(command -v omarchy-store-desktop) || exit 2; exec "$a" --can-remove "$1"'
}
function handOff(v) { return HAND_OFFS.indexOf(v) !== -1 ? v : "" }
// Fixed text. $1 = the app's id, $2 = its page on the web, $3 = install | update | remove (all checked before).
// No desktop app, or one that does not know the option (it exits 2): the page opens in the browser instead.
function handOffScript() {
  return 'a="$HOME/.local/bin/omarchy-store-desktop"; [ -x "$a" ] || a=$(command -v omarchy-store-desktop) || exec xdg-open "$2"; '
    + '"$a" "--$3" "$1"; [ $? -eq 2 ] || exit 0; exec xdg-open "$2"'
}

// ---- The day the catalog shipped with this plugin was made. A catalog found on this computer is used only when it
// is at least this new. tools/snapshot-catalog.js keeps this line equal to assets/catalog.json. ----
var SHIPPED_DAY = "2026-12-22"
// Of two parsed catalogs, the one made later (the first wins a tie); null when neither is valid.
function newer(a, b) {
  var x = a && a.valid ? a : null, y = b && b.valid ? b : null
  if (!x || !y) return x || y
  return y.made > x.made ? y : x
}
function fresh(c) { return !!c && c.valid === true && typeof c.made === "string" && c.made >= SHIPPED_DAY }

// ---- Refreshing the catalog by hand, for people without the Omarchy Store desktop app ----
// The one download this plugin can make, and only on a click on Refresh: the store's own catalog, a list of apps
// and themes (data, never code). Fixed text; $1 is the fixed address below. https only, no redirects, at most 8 MiB
// and 40 seconds. It lands in the plugin's own cache folder, is then read with the same size limit and checks as
// every other catalog, and anything that is not a valid catalog is ignored.
var CATALOG_URL = "https://omarchystore.com/catalog.json"
function refreshScript() {
  return '[ "$1" = "' + CATALOG_URL + '" ] || exit 2; d="${XDG_CACHE_HOME:-$HOME/.cache}/omarchy-store-plugin"; mkdir -p "$d" && t=$(mktemp "$d/catalog.XXXXXX") || exit 3; '
    + 'if curl --proto =https --proto-redir =https --tlsv1.2 --max-redirs 0 --max-filesize 8388608 --max-time 40 --compressed -fs -o "$t" -- "$1" && [ -s "$t" ] && [ "$(head -c 8388609 -- "$t" | wc -c)" -le 8388608 ]; '
    + 'then mv -f -- "$t" "$d/catalog.json" && exit 0; fi; rm -f -- "$t"; exit 4'
}

// ---- Saved (the heart) and recently viewed: short lists of entries, kept as "a:vlc,t:nord,p:some.plugin" ----
var MAX_FAVS = 200, MAX_RECENT = 12
var KEY_RE = /^[atp]:[a-z0-9][a-z0-9._+-]{0,63}$/
function keyOf(e) {
  if (!e || typeof e !== "object" || typeof e.id !== "string" || !ID_RE.test(e.id)) return ""
  return e.kind === "app" ? "a:" + e.id : e.kind === "theme" ? "t:" + e.id : e.kind === "plugin" ? "p:" + e.id : ""
}
// The valid keys of a saved list, in order, each once, at most max.
function parseKeys(v, max) {
  var out = [], seen = {}
  if (typeof v !== "string" || v === "" || v.length > 20000) return out
  var parts = v.split(",")
  for (var i = 0; i < parts.length && out.length < max; i++) if (KEY_RE.test(parts[i]) && !seen["k" + parts[i]]) { seen["k" + parts[i]] = true; out.push(parts[i]) }
  return out
}
function favsPref(v) { return parseKeys(v, MAX_FAVS).join(",") }
function recentPref(v) { return parseKeys(v, MAX_RECENT).join(",") }
function hasKey(v, key) { return key !== "" && parseKeys(v, MAX_FAVS).indexOf(key) !== -1 }
// Saved: a second click takes it off the list again. Newest first.
function toggleKey(v, key, max) {
  var keys = parseKeys(v, max), at = keys.indexOf(key)
  if (!KEY_RE.test(key)) return keys.join(",")
  if (at !== -1) keys.splice(at, 1); else keys.unshift(key)
  return keys.slice(0, max).join(",")
}
// Recently viewed: the entry moves to the front.
function pushKey(v, key, max) {
  var keys = parseKeys(v, max), at = keys.indexOf(key)
  if (!KEY_RE.test(key)) return keys.join(",")
  if (at !== -1) keys.splice(at, 1)
  keys.unshift(key)
  return keys.slice(0, max).join(",")
}
// The entries of a saved list that are still in the catalog, in the list's order.
function itemsFor(items, keys) {
  var out = [], want = {}, found = {}, i
  if (!Array.isArray(items) || !Array.isArray(keys) || keys.length === 0) return out
  for (i = 0; i < keys.length; i++) want["k" + keys[i]] = true
  for (i = 0; i < items.length; i++) { var k = keyOf(items[i]); if (k !== "" && want["k" + k] && !found["k" + k]) found["k" + k] = items[i] }
  for (i = 0; i < keys.length; i++) if (found["k" + keys[i]]) out.push(found["k" + keys[i]])
  return out
}

// ---- Themes on this computer: the folders Omarchy itself lists, and the one in use. Read-only, fixed text. ----
function themesScript() {
  return 'for d in "$HOME/.config/omarchy/themes"/*/ "${OMARCHY_PATH:-/usr/share/omarchy}/themes"/*/; do [ -d "$d" ] || continue; b=${d%/}; printf "%s\\n" "${b##*/}"; done | head -n 2000; '
    + 'printf "=%s\\n" "$(head -c 80 -- "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null | head -n 1)"'
}
function parseThemes(text) {
  var out = { known: false, has: {}, current: "" }
  if (typeof text !== "string" || text.length === 0 || text.length > 200000) return out
  var lines = text.split("\n")
  for (var i = 0; i < lines.length && i < 2100; i++) {
    var n = lines[i].trim()
    if (n.charAt(0) === "=") { out.known = true; if (THEME_RE.test(n.slice(1))) out.current = n.slice(1) }
    else if (THEME_RE.test(n)) out.has["t:" + n] = true
  }
  return out
}
// The folder name to hand to Omarchy's own `omarchy-theme-set`, or "" when this theme is not on this computer.
function themeName(themes, entry) {
  if (!themes || !themes.known || !entry || entry.kind !== "theme" || typeof entry.install !== "string" || !THEME_RE.test(entry.install)) return ""
  return themes.has["t:" + entry.install] === true ? entry.install : ""
}
function themeArg(name) { return typeof name === "string" && THEME_RE.test(name) ? name : "" }

// ---- My themes: every theme on this computer as a card, and inside a theme the picture it starts with ----
// Folder names as Omarchy itself accepts them for hand-made themes (letters, digits, space, . _ + -), never a path.
var MY_THEME_RE = /^[A-Za-z0-9_][A-Za-z0-9._+ -]{0,63}$/
var WALL_RE = /^[A-Za-z0-9_][A-Za-z0-9._+ ()@,-]{0,119}\.(jpg|jpeg|png|webp|gif|bmp)$/i
var CLIP_RE = /^[A-Za-z0-9_][A-Za-z0-9._+ ()@,-]{0,119}\.(mp4|m4v|mov|webm|mkv|avi)$/i
var MAX_MY_THEMES = 400, MAX_WALLS = 80, MAX_WALL_PIXELS = 20000000
// May this picture be drawn as a thumbnail? From its first 32 bytes (hex): a JPEG (decoded at reduced size), or a
// PNG, WebP, GIF or BMP whose own header says it is no larger than MAX_WALL_PIXELS. Anything else is shown by name.
function drawable(hex) {
  if (typeof hex !== "string" || !/^[0-9a-f]{64}$/.test(hex)) return false
  function at(i) { return parseInt(hex.substr(i * 2, 2), 16) }
  var w = 0, h = 0
  if (hex.indexOf("ffd8ff") === 0) return true
  if (hex.indexOf("89504e470d0a1a0a") === 0 && hex.substr(24, 8) === "49484452") { w = at(16) * 16777216 + at(17) * 65536 + at(18) * 256 + at(19); h = at(20) * 16777216 + at(21) * 65536 + at(22) * 256 + at(23) }
  else if (hex.indexOf("52494646") === 0 && hex.substr(16, 8) === "57454250") {
    var chunk = hex.substr(24, 8)
    if (chunk === "56503858") { w = 1 + at(24) + at(25) * 256 + at(26) * 65536; h = 1 + at(27) + at(28) * 256 + at(29) * 65536 }
    else if (chunk === "56503820") { w = (at(26) + at(27) * 256) & 0x3fff; h = (at(28) + at(29) * 256) & 0x3fff }
    else if (chunk === "5650384c") { w = 1 + (at(21) | ((at(22) & 0x3f) << 8)); h = 1 + ((at(22) >> 6) | (at(23) << 2) | ((at(24) & 0x0f) << 10)) }
  }
  else if (hex.indexOf("474946383761") === 0 || hex.indexOf("474946383961") === 0) { w = at(6) + at(7) * 256; h = at(8) + at(9) * 256 }
  else if (hex.indexOf("424d") === 0) { w = at(18) + at(19) * 256 + at(20) * 65536 + at(21) * 16777216; h = at(22) + at(23) * 256 + at(24) * 65536 + at(25) * 16777216; if (h > 2147483647) h = 4294967296 - h }
  return w > 0 && h > 0 && w * h <= MAX_WALL_PIXELS
}
// One fixed read-only listing: the theme in use, the picture showing, every theme folder (yours and Omarchy's own),
// the picture Omarchy remembers for each, and the picture files in their backgrounds folders. Names only; no file
// is opened here except for its first 32 bytes (what kind of picture it is and how large). Pictures over about
// 40 MB are left out.
function myThemesScript() {
  return '{ u="$HOME/.config/omarchy/themes"; s="${OMARCHY_PATH:-/usr/share/omarchy}/themes"; p="${OMARCHY_PACKAGED_THEMES_PATH:-/usr/share/omarchy/themes}"; o="$HOME/.config/omarchy/backgrounds"\n'
    + 'c="$HOME/.local/state/omarchy/current"; m="$HOME/.local/state/omarchy/theme-backgrounds"\n'
    + 'n=; [ -f "$c/theme.name" ] && IFS= read -r n < "$c/theme.name"; printf "=%s\\n" "$n"\n'
    + 'printf "+%s\\n" "$(readlink -- "$c/background" 2>/dev/null)"\n'
    + 'printf "r\\tu\\t%s\\nr\\to\\t%s\\nr\\ts\\t%s\\nr\\tp\\t%s\\n" "$u" "$o" "$s" "$p"\n'
    + 'for d in "$u"/*/ "$s"/*/; do [ -d "$d" ] || continue; d=${d%/}; n=${d##*/}; k=s\n'
    + '  case "$d" in "$u"/*) k=u; [ -L "$d" ] && k=l ;; *) [ -e "$u/$n" ] && continue; if [ -f "$d/hardware" ]; then omarchy-theme-available "$n" >/dev/null 2>&1 || continue; fi ;; esac\n'
    + '  r=; [ -f "$m/$n" ] && IFS= read -r r < "$m/$n"; printf "t\\t%s\\t%s\\t%s\\n" "$n" "$k" "${r##*/}"\n'
    + 'done\n'
    + 'mapfile -d "" -t f < <(find "$u"/*/backgrounds/ "$s"/*/backgrounds/ "$p"/*/backgrounds/ -maxdepth 1 -type f -size +31c -size -41M -print0 2>/dev/null; '
    + 'find -L "$o"/*/ -maxdepth 1 -type f -size +31c -size -41M -print0 2>/dev/null)\n'
    + '[ "${#f[@]}" -gt 0 ] && [ "${#f[@]}" -le 4000 ] || exit 0\n'
    + 'printf "%s\\n" "${f[@]}"; printf "#\\n"; head -qc 32 -- "${f[@]}" 2>/dev/null | od -An -v -tx1 -w32; } | head -n 9000'
}
function wallName(f) { return typeof f === "string" && (WALL_RE.test(f) || CLIP_RE.test(f)) ? f : "" }
function parseMyThemes(text) {
  var out = { known: false, current: "", shown: "", roots: {}, themes: [] }
  if (typeof text !== "string" || text.length === 0 || text.length > 2000000) return out
  var lines = text.split("\n"), by = {}, i, j, l, f, t, seen = {}, files = [], heads = [], inHeads = false
  for (i = 0; i < lines.length && i < 9100; i++) {
    l = lines[i]
    if (inHeads) { if (l !== "") heads.push(l.replace(/ /g, "")); continue }
    if (l === "#") { inHeads = true; continue }
    if (l.charAt(0) === "/") files.push(null)
    if (l.charAt(0) === "=") { out.known = true; if (MY_THEME_RE.test(l.slice(1))) out.current = l.slice(1) }
    else if (l.charAt(0) === "+") out.shown = l.slice(1)
    else if (l.charAt(0) === "r") { f = l.split("\t"); if (f.length === 3 && /^[uosp]$/.test(f[1]) && /^\/[^\u0000-\u001f]{1,300}$/.test(f[2]) && f[2].indexOf("/../") === -1) out.roots[f[1]] = f[2].replace(/\/+$/, "") }
    else if (l.charAt(0) === "t") {
      f = l.split("\t")
      if (f.length !== 4 || !MY_THEME_RE.test(f[1]) || !/^[uls]$/.test(f[2]) || by["t:" + f[1]] || out.themes.length >= MAX_MY_THEMES) continue
      t = { name: f[1], kind: f[2], start: wallName(f[3]), walls: [] }
      by["t:" + f[1]] = t; out.themes.push(t)
    } else if (l.charAt(0) === "/") {
      // a picture file: <themes folder>/<theme>/backgrounds/<file>, or <your backgrounds>/<theme>/<file>
      var tags = ["u", "s", "p", "o"]
      for (j = 0; j < tags.length; j++) {
        var root = out.roots[tags[j]]
        if (!root || l.indexOf(root + "/") !== 0) continue
        var rest = l.slice(root.length + 1).split("/"), own = tags[j] === "o"
        if (own ? rest.length !== 2 : (rest.length !== 3 || rest[1] !== "backgrounds")) continue
        t = by["t:" + rest[0]]; f = wallName(rest[rest.length - 1])
        if (!t || f === "" || t.walls.length >= MAX_WALLS) continue
        var key = (own ? "o/" : "t/") + f
        if (seen[t.name + "/" + key]) continue
        seen[t.name + "/" + key] = true
        files[files.length - 1] = { key: key, file: f, video: CLIP_RE.test(f), thumb: false, path: l }
        t.walls.push(files[files.length - 1])
        break
      }
    }
  }
  // which of them may be drawn: only when every listed file has its header line, so the two lists cannot be out of step
  if (heads.length === files.length) for (i = 0; i < files.length; i++) if (files[i] && !files[i].video) files[i].thumb = drawable(heads[i])
  // the picture showing now, as a key of the theme in use
  var o = out.roots.o, s = out.shown, base = wallName(s.slice(s.lastIndexOf("/") + 1))
  out.shown = base === "" ? "" : (o && out.current !== "" && s === o + "/" + out.current + "/" + base ? "o/" : "t/") + base
  return out
}
// 1-a, 2-b, 10-c: numbers in a name count as numbers.
function natural(a, b) {
  var x = a.toLowerCase().split(/(\d+)/), y = b.toLowerCase().split(/(\d+)/)
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] === y[i]) continue
    if (i % 2 === 1) { var d = parseInt(x[i], 10) - parseInt(y[i], 10); if (d !== 0) return d }
    return x[i] < y[i] ? -1 : 1
  }
  return x.length - y.length
}
function themeTitle(name) {
  return typeof name !== "string" ? "" : name.replace(/[-_]+/g, " ").replace(/(^| )([a-z])/g, function(m, a, b) { return a + b.toUpperCase() })
}
// What the two screens show. `now` = what was just applied from here ({ name, key }), `gone` = themes just removed.
function myThemeList(my, items, now, gone) {
  var out = [], i, j
  if (!my || !my.known) return out
  var entries = {}
  for (i = 0; items && i < items.length; i++) if (items[i].kind === "theme" && items[i].install !== "") entries["t:" + items[i].install] = items[i]
  var current = now && typeof now.name === "string" ? now.name : my.current
  for (i = 0; i < my.themes.length; i++) {
    var t = my.themes[i]
    if (gone && gone["t:" + t.name] === true) continue
    var walls = t.walls.slice().sort(function(a, b) { return a.key.charAt(0) !== b.key.charAt(0) ? (a.key.charAt(0) === "o" ? -1 : 1) : natural(a.file, b.file) })
    var mine = current === t.name, start = ""
    var want = mine ? (now && now.name === t.name ? now.key : my.shown) : (t.start !== "" ? "t/" + t.start : "")
    for (j = 0; j < walls.length; j++) if (walls[j].key === want) start = want
    if (start === "" && !mine && t.start !== "") for (j = 0; j < walls.length; j++) if (walls[j].file === t.start) start = walls[j].key
    var hero = null
    for (j = 0; j < walls.length; j++) if (walls[j].key === start && walls[j].thumb) hero = walls[j]
    for (j = 0; j < walls.length && !hero; j++) if (walls[j].thumb) hero = walls[j]
    var e = entries["t:" + t.name] || null
    out.push({ name: t.name, title: e ? e.name : themeTitle(t.name), entry: e, kind: t.kind, current: mine, removable: t.kind === "u" && !mine,
               walls: walls, start: start, first: start !== "" ? start : walls.length > 0 ? walls[0].key : "", hero: hero })
  }
  out.sort(function(a, b) { return a.current !== b.current ? (a.current ? -1 : 1) : (a.kind === "s") !== (b.kind === "s") ? (a.kind === "s" ? 1 : -1) : natural(a.title, b.title) })
  return out
}
function myTheme(list, name) { for (var i = 0; list && i < list.length; i++) if (list[i].name === name) return list[i]; return null }
function wallOf(theme, key) { for (var i = 0; theme && i < theme.walls.length; i++) if (theme.walls[i].key === key) return theme.walls[i]; return null }
// A picture's file on this computer, as an address for an Image: only a path this listing produced.
// ---- Screensavers on this computer ----
// Omarchy has one screensaver of its own (it animates a text) with an on/off switch, and a screensaver plugin is
// turned on and off like any plugin. There is no single "which screensaver" setting in Omarchy, so choosing one here
// means: turn that one on and the other screensaver plugins off, with Omarchy's own commands and nothing else.
var SAVER_OWN = "omarchy"                 // the card of Omarchy's own screensaver; never a plugin id
var MAX_SAVERS = 40
// Listed once each time the Screensavers tab is opened. Read-only: is Omarchy's screensaver there and switched off,
// the first 4 KiB of the text it animates, the plugin folders with a preview picture (and that picture's first 32
// bytes, to bound it before it is drawn), and Omarchy's own list of plugins.
function saversScript() {
  return '{ t="$HOME/.local/state/omarchy/toggles/screensaver-off"; b=0; command -v omarchy-launch-screensaver >/dev/null 2>&1 && b=1; f=0; [ -e "$t" ] && f=1\n'
    + 'printf "o\\t%s\\t%s\\n" "$b" "$f"\n'
    + 'x="$HOME/.config/omarchy/branding/screensaver.txt"; [ -f "$x" ] && [ -r "$x" ] && printf "x\\t%s\\n" "$(head -c 4096 -- "$x" | od -An -v -tx1 | tr -d " \\n")"\n'
    + 'n=0; for d in "$HOME/.config/omarchy/plugins"/*/; do d=${d%/}; [ -f "$d/manifest.json" ] || continue; n=$((n+1)); [ "$n" -le 200 ] || break; p=\n'
    + '  for c in preview.png assets/preview.png preview.jpg assets/preview.jpg; do s="$d/$c"; if [ -f "$s" ] && [ ! -L "$s" ] && [ -r "$s" ] && [ -n "$(find "$s" -maxdepth 0 -size +31c -size -41M 2>/dev/null)" ]; then p=$s; break; fi; done\n'
    + '  h=; [ -n "$p" ] && h=$(head -c 32 -- "$p" | od -An -v -tx1 -w32 | tr -d " \\n"); printf "p\\t%s\\t%s\\t%s\\n" "${d##*/}" "$p" "$h"\n'
    + 'done\n'
    + 'printf "j\\t%s\\n" "$(omarchy-plugin-list --json 2>/dev/null | head -c 200000 | tr -d "\\n")"; } | head -c 400000'
}
// Bytes written as hex, read as UTF-8 text; anything that is not a printable character or a line end becomes a space.
function hexText(hex, maxLines, maxCols) {
  if (typeof hex !== "string" || hex.length > 8192 || !/^([0-9a-f]{2})*$/.test(hex)) return ""
  var b = [], i, out = "", c, n, k
  for (i = 0; i < hex.length; i += 2) b.push(parseInt(hex.substr(i, 2), 16))
  for (i = 0; i < b.length; i++) {
    c = b[i]; n = c < 0x80 ? 0 : (c & 0xe0) === 0xc0 ? 1 : (c & 0xf0) === 0xe0 ? 2 : (c & 0xf8) === 0xf0 ? 3 : -1
    if (n < 0 || i + n >= b.length + (n === 0 ? 1 : 0)) { out += " "; continue }
    if (n > 0) { c &= 0x3f >> n; for (k = 1; k <= n; k++) { if ((b[i + k] & 0xc0) !== 0x80) { c = 0x20; break } c = (c << 6) | (b[i + k] & 0x3f) } i += n }
    out += c === 10 ? "\n" : (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c === 0x2028 || c === 0x2029 || (c >= 0x202a && c <= 0x202e) || (c >= 0x2066 && c <= 0x2069) || c > 0x10ffff) ? " " : String.fromCodePoint(c)
  }
  var lines = out.replace(/[ ]+$/gm, "").replace(/^\n+|\n+$/g, "").split("\n").slice(0, maxLines > 0 ? maxLines : 60)
  for (i = 0; i < lines.length; i++) lines[i] = Array.from(lines[i]).slice(0, maxCols > 0 ? maxCols : 200).join("")
  return lines.join("\n")
}
// ids: the shipped list of the store's screensaver plugins, as parseIconIndex gives it.
function parseSavers(text, ids) {
  var out = { known: false, own: false, off: false, art: "", list: [] }
  if (typeof text !== "string" || text.length === 0 || text.length > 400000) return out
  var lines = text.split("\n"), folders = {}, plugins = null, i, f, l
  for (i = 0; i < lines.length && i < 400; i++) {
    l = lines[i]; f = l.split("\t")
    if (f[0] === "o" && f.length === 3) { out.known = true; out.own = f[1] === "1"; out.off = f[2] === "1" }
    else if (f[0] === "x" && f.length === 2) out.art = hexText(f[1], 40, 160)
    else if (f[0] === "p" && f.length === 4 && ID_RE.test(f[1])) folders["p:" + f[1]] = { path: f[2], head: f[3] }
    else if (f[0] === "j" && plugins === null) { try { plugins = JSON.parse(l.slice(2)) } catch (e) { plugins = [] } }
  }
  if (!out.known || !Array.isArray(plugins) || !ids) return out
  for (i = 0; i < plugins.length && out.list.length < MAX_SAVERS; i++) {
    var p = plugins[i]
    if (!p || typeof p.id !== "string" || !ID_RE.test(p.id) || p.id === SAVER_OWN || p.firstParty === true || ids["i:" + p.id] !== true) continue
    var dir = folders["p:" + p.id]
    if (!dir) continue                                    // only a plugin whose folder is on this computer
    var want = "/.config/omarchy/plugins/" + p.id + "/", path = dir.path
    var ok = typeof path === "string" && path.indexOf(want) > 0 && fileUrl(path) !== "" && /\/(assets\/)?preview\.(png|jpg)$/.test(path) && drawable(dir.head)
    out.list.push({ id: p.id, name: clean(p.name, 60) || p.id, on: p.enabled === true, panel: Array.isArray(p.kinds) && p.kinds.indexOf("panel") !== -1, path: ok ? path : "" })
  }
  return out
}
// The cards: Omarchy's own first, then the plugins. now = the one just chosen here ("" = as listed).
function saverList(savers, now) {
  var out = [], i, chosen = typeof now === "string" ? now : ""
  if (!savers || !savers.known) return out
  var pluginOn = false
  for (i = 0; i < savers.list.length; i++) if (savers.list[i].on) pluginOn = true
  if (savers.own) out.push({ id: SAVER_OWN, own: true, name: "", on: chosen !== "" ? chosen === SAVER_OWN : !savers.off, panel: false, path: "", art: savers.art })
  for (i = 0; i < savers.list.length; i++) { var s = savers.list[i]; out.push({ id: s.id, own: false, name: s.name, on: chosen !== "" ? chosen === s.id : s.on, panel: s.panel, path: s.path, art: "" }) }
  return out
}
// What goes to the script below for a choice: the one chosen, then every other screensaver plugin that is on. null = no.
function saverArgs(savers, id) {
  if (!savers || !savers.known || typeof id !== "string") return null
  var found = id === SAVER_OWN && savers.own, others = [], i
  for (i = 0; i < savers.list.length; i++) { if (savers.list[i].id === id) found = true; else if (savers.list[i].on) others.push(savers.list[i].id) }
  return found && (id === SAVER_OWN || ID_RE.test(id)) ? [id].concat(others) : null
}
// $1 = the screensaver chosen, the rest = other screensaver plugins to turn off. Only Omarchy's own commands: its
// plugin switch, and its screensaver switch (a toggle, so it is pressed only when the screensaver is off).
function saverScript() {
  return 'ok() { case "$1" in ""|.*|-*|*/*|*[!a-z0-9._+-]*) return 1 ;; esac; }\n'
    + 'c=$1; shift; [ "$c" = omarchy ] || ok "$c" || exit 1\n'
    + 'for i in "$@"; do ok "$i" && [ "$i" != omarchy ] || exit 1; done\n'
    + 'for i in "$@"; do [ "$i" = "$c" ] || omarchy-plugin-disable "$i" >/dev/null || exit 3; done\n'
    + 'if [ "$c" = omarchy ]; then t="$HOME/.local/state/omarchy/toggles/screensaver-off"; if [ -e "$t" ]; then omarchy-toggle-screensaver >/dev/null; fi\n'
    + 'else omarchy-plugin-enable "$c" >/dev/null; fi'
}
function saverId(id) { return typeof id === "string" && id !== SAVER_OWN && ID_RE.test(id) ? id : "" }
// The size the person dragged the panel to: "<width>x<extra height>" in the shell's own units. "" = as it comes.
// The width is the panel's; the extra height is given to whatever list or card the open page has.
var SIZE_W = [380, 1600], SIZE_H = [-160, 1400]
function sizePref(v) {
  var m = typeof v === "string" ? /^(\d{3,4})x(-?\d{1,4})$/.exec(v) : null
  if (v === "") return ""
  if (!m) return null
  var w = Number(m[1]), h = Number(m[2])
  return w >= SIZE_W[0] && w <= SIZE_W[1] && h >= SIZE_H[0] && h <= SIZE_H[1] ? w + "x" + h : null
}
function parseSize(v) { var s = sizePref(v), p = s ? s.split("x") : null; return p ? { w: Number(p[0]), h: Number(p[1]) } : { w: 0, h: 0 } }
function clampSize(w, h) { return Math.round(Math.max(SIZE_W[0], Math.min(SIZE_W[1], w))) + "x" + Math.round(Math.max(SIZE_H[0], Math.min(SIZE_H[1], h))) }
// Where the panel's right edge has to be for a width, with a bar on top or below: the panel hangs centred under the
// bar button (centre c) until it meets the screen's margin m, then grows away from it. Returns the width whose right
// edge is at "right".
function widthForRight(right, c, m) { var w = 2 * (right - c); return c - w / 2 < m ? right - m : w }

// My themes: cards you move through sideways, or the list. "" = cards.
function viewPref(v) { return v === "list" ? "list" : v === "" || v === "cards" ? "" : null }

function fileUrl(path) {
  if (typeof path !== "string" || path.charAt(0) !== "/" || path.indexOf("/../") !== -1 || /[\u0000-\u001f]/.test(path)) return ""
  return "file://" + path.split("/").map(encodeURIComponent).join("/")
}
function wallLabel(file) { return typeof file !== "string" ? "" : themeTitle(file.replace(/\.[^.]+$/, "").replace(/^\d+[-_ ]/, "")) }
// Put a theme on the desktop and, when a picture is named, start it with that picture. Omarchy's own commands only:
// omarchy-theme-set <theme>, then omarchy-theme-bg-set <file inside the theme now in use, or your own pictures>.
// Arguments: theme, "t" (the theme's picture) or "o" (your own), file name ("" = the theme only).
function useThemeScript() {
  return 'case "$1" in ""|.*|-*|*/*) exit 1 ;; esac; case "$3" in .*|-*|*/*) exit 1 ;; esac\n'
    + 'c="$HOME/.local/state/omarchy/current"; n=; [ -f "$c/theme.name" ] && IFS= read -r n < "$c/theme.name"\n'
    + 'if [ "$n" != "$1" ]; then omarchy-theme-set "$1" || exit 1; fi\n'
    + '[ -n "$3" ] || exit 0\n'
    + 'if [ "$2" = o ]; then b="$HOME/.config/omarchy/backgrounds/$1/$3"; else b="$c/theme/backgrounds/$3"; fi\n'
    + '[ -f "$b" ] || exit 0\n'
    + '[ "$(readlink -- "$c/background" 2>/dev/null)" = "$b" ] && exit 0\n'
    + 'exec omarchy-theme-bg-set "$b"'
}
// Remove a theme with Omarchy's own command, only when it is a real folder among YOUR themes (never a link, never
// one that comes with Omarchy) and not the theme in use. Argument: the folder name.
function removeThemeScript() {
  return 'case "$1" in ""|.*|-*|*/*) exit 1 ;; esac\n'
    + 'd="$HOME/.config/omarchy/themes/$1"; [ -d "$d" ] && [ ! -L "$d" ] || exit 1\n'
    + 'n=; c="$HOME/.local/state/omarchy/current/theme.name"; [ -f "$c" ] && IFS= read -r n < "$c"; [ "$n" != "$1" ] || exit 1\n'
    + 'exec omarchy-theme-remove "$1"'
}
function myThemeArg(name) { return typeof name === "string" && MY_THEME_RE.test(name) ? name : "" }
// { name, kind: t|o, file } for useThemeScript, or null. The file may be "" (the theme only); a video is a picture too.
function useThemeArgs(name, key) {
  var n = myThemeArg(name)
  if (n === "") return null
  if (key === "" || key === undefined || key === null) return { name: n, kind: "t", file: "" }
  if (typeof key !== "string" || !/^[ot]\//.test(key)) return null
  var f = wallName(key.slice(2))
  return f === "" ? null : { name: n, kind: key.charAt(0), file: f }
}

// ---- Show: narrow a list to what is installed, what is not, one source, or verified plugins ----
var SHOWS = ["installed", "missing", "official", "aur", "verified"]
function showMode(v) { return typeof v === "string" && SHOWS.indexOf(v) !== -1 ? v : "" }
function showFits(it, mode, installed, themes) {
  if (mode === "verified") return it.kind === "plugin" && it.verified === true
  if (mode === "official") return official(it)
  if (mode === "aur") return it.kind === "app" && it.method === "aur"
  var here = it.kind === "app" ? isInstalled(installed, it) : it.kind === "theme" && themes && themes.known ? (themeName(themes, it) !== "" ? "yes" : "no") : ""
  return mode === "installed" ? here === "yes" : mode === "missing" ? here === "no" : true
}
// The choices that make sense for this list: only those that keep some entries and leave some out.
function showChoices(list, installed, themes) {
  var out = []
  if (!Array.isArray(list) || list.length < 2) return out
  for (var m = 0; m < SHOWS.length; m++) {
    var n = 0
    for (var i = 0; i < list.length; i++) if (showFits(list[i], SHOWS[m], installed, themes)) n++
    if (n > 0 && n < list.length) out.push({ id: SHOWS[m], count: n })
  }
  return out
}
function showFilter(list, mode, installed, themes) {
  var how = showMode(mode), out = []
  if (!Array.isArray(list)) return out
  if (how === "") return list
  for (var i = 0; i < list.length; i++) if (showFits(list[i], how, installed, themes)) out.push(list[i])
  return out
}

// ---- More like this: a few entries of the same kind and category that share the most words, popular ones first ----
function similar(items, entry, max) {
  var out = [], hits = [], words = {}, i, w
  if (!Array.isArray(items) || !entry || typeof entry.low !== "string") return out
  var parts = entry.low.split(/[^a-z0-9+#]+/)
  for (i = 0; i < parts.length; i++) if (parts[i].length > 3 && !STOP.hasOwnProperty(parts[i])) words["w" + parts[i]] = true
  for (i = 0; i < items.length; i++) {
    var it = items[i]
    if (it.kind !== entry.kind || it.cat !== entry.cat || it.id === entry.id) continue
    var s = 0, seen = {}, p = it.low.split(/[^a-z0-9+#]+/)
    for (w = 0; w < p.length; w++) if (words["w" + p[w]] && !seen["w" + p[w]]) { seen["w" + p[w]] = true; s += 10 }
    hits.push([s + Math.min(9, Math.log(1 + (typeof it.pop === "number" ? it.pop : 0))), i])
  }
  hits.sort(function(a, b) { return b[0] - a[0] || a[1] - b[1] })
  for (i = 0; i < hits.length && i < max; i++) out.push(items[hits[i][1]])
  return out
}

// ---- App screenshots shipped with this plugin (assets/appshots/<id>.jpg): one small picture per app that has one ----
function shotFile(shots, entry) {
  if (!shots || !entry || entry.kind !== "app" || typeof entry.id !== "string" || !ID_RE.test(entry.id) || shots["i:" + entry.id] !== true) return ""
  return "assets/appshots/" + entry.id + ".jpg"
}

// The day each undated theme last changed (assets/theme-dates.json): { "<id>": "YYYY-MM-DD" }, each one checked.
function parseDates(text) {
  var out = {}, o, n = 0
  if (typeof text !== "string" || text.length === 0 || text.length > 1024 * 1024) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o)) return out
  for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k) && ID_RE.test(k) && typeof o[k] === "string" && DATE_RE.test(o[k]) && dayParts(o[k]) && n++ < MAX_ITEMS) out["t:" + k] = o[k]
  return out
}

// ---- 2.0: three layouts, logo tiles, Discover ----
// How app shelves and lists are drawn: rows (logo, name, one line), tiles (the logos), cards (a card in the logo's colour).
var LAYOUTS = ["rows", "tiles", "cards"]
function layoutPref(v) { return v === "" ? "" : LAYOUTS.indexOf(v) !== -1 ? v : null }
function layoutOf(v) { return LAYOUTS.indexOf(v) !== -1 ? v : "cards" }   // nothing chosen: Colour cards
// The picture of a layout in the first-opening chooser: one of three fixed files of this plugin.
function layoutPicture(v) { return v === "rows" ? "assets/layouts/rows.png" : v === "tiles" ? "assets/layouts/tiles.png" : "assets/layouts/cards.png" }

// assets/icon-colors.json: the measured main colour of an app's logo, { id: "rrggbb" }.
function parseColors(text) {
  var out = {}, o, k
  if (typeof text !== "string" || text.length === 0 || text.length > 256 * 1024) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o)) return out
  for (k in o) if (ID_RE.test(k) && typeof o[k] === "string" && /^[0-9a-f]{6}$/.test(o[k])) out["c:" + k] = "#" + o[k]
  return out
}
function logoColor(colors, entry) {
  var c = colors && entry && entry.kind === "app" && typeof entry.id === "string" ? colors["c:" + entry.id] : ""
  return typeof c === "string" ? c : ""
}

// assets/icons-big/index.json: every shipped logo has a copy prepared for the logo tiles; "full" lists the logos that
// are a full square of their own (shown edge to edge, without a plate).
function parseBig(text) {
  var out = { ready: false, full: {} }, o, i
  if (typeof text !== "string" || text.length === 0 || text.length > 256 * 1024) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || !Array.isArray(o.full)) return out
  for (i = 0; i < o.full.length && i < 6000; i++) if (typeof o.full[i] === "string" && ID_RE.test(o.full[i])) out.full["i:" + o.full[i]] = true
  out.ready = true
  return out
}
function bigIconFile(big, icons, entry) {
  var f = iconFile(icons, entry)
  return f !== "" && big && big.ready === true ? "assets/icons-big/" + entry.id + ".png" : f
}
function isFullLogo(big, entry) { return !!(big && entry && entry.kind === "app" && typeof entry.id === "string" && big.full["i:" + entry.id] === true) }

// assets/discover.json: what the store shows on its own Discover page (a copy made when this plugin was released).
function parseDiscover(text) {
  var out = { hero: [], trending: { title: "", ids: [] }, collections: [], week: "" }, o, i, h, k
  function ids(list, max) { var r = [], j; if (Array.isArray(list)) for (j = 0; j < list.length && r.length < max; j++) { var v = list[j] && typeof list[j] === "object" ? list[j].id : list[j]; if (typeof v === "string" && ID_RE.test(v)) r.push(v) } return r }
  if (typeof text !== "string" || text.length === 0 || text.length > 64 * 1024) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object") return out
  if (Array.isArray(o.hero)) for (i = 0; i < o.hero.length && out.hero.length < 10; i++) {
    h = o.hero[i]
    if (h && typeof h.id === "string" && ID_RE.test(h.id)) out.hero.push({ id: h.id, label: clean(h.label, 40), headline: clean(h.headline, 90) })
  }
  if (o.trending && typeof o.trending === "object") out.trending = { title: clean(o.trending.title, 40), ids: ids(o.trending.items, 40) }
  if (Array.isArray(o.collections)) for (i = 0; i < o.collections.length && out.collections.length < 8; i++) {
    k = o.collections[i]
    if (k && typeof k === "object") out.collections.push({ title: clean(k.title, 40), ids: ids(k.apps, 40) })
  }
  if (typeof o.themeOfWeek === "string" && ID_RE.test(o.themeOfWeek)) out.week = o.themeOfWeek
  return out
}

// Logos first: entries with a real logo lead in their own order, the others follow at the end; nothing twice (by
// name), nothing that an earlier shelf of the page already shows (taken: a map of keys, filled here).
function logosFirst(list, icons, taken) {
  var have = [], rest = [], seen = {}, i, e, k
  if (!Array.isArray(list)) return have
  for (i = 0; i < list.length; i++) {
    e = list[i]; k = keyOf(e)
    if (k === "" || seen[e.nameLow] === true || (taken && taken[k] === true)) continue
    seen[e.nameLow] = true
    ;(iconFile(icons, e) !== "" ? have : rest).push(e)
  }
  if (taken) for (i = 0; i < have.length; i++) taken[keyOf(have[i])] = true
  return have.concat(rest)
}
// A whole list with its logos leading: the same entries in the same order, those without a logo moved to the end.
function logosLead(list, icons) {
  var have = [], rest = [], i
  if (!Array.isArray(list)) return have
  for (i = 0; i < list.length; i++) (iconFile(icons, list[i]) !== "" ? have : rest).push(list[i])
  return rest.length === 0 ? list : have.concat(rest)
}
function logoCount(list, icons) { var n = 0, i; if (Array.isArray(list)) for (i = 0; i < list.length; i++) if (iconFile(icons, list[i]) !== "") n++; return n }

// The shelves of the Discover page, top to bottom like the store's own: the featured cards (with the store's label and
// headline), trending, the first collection, new apps, themes (the theme of the week first). An app shows once on
// the page; an app without a logo is never featured and never leads a shelf.
function discoverPage(disc, catalog, icons, previews) {
  var out = { heroes: [], trending: { title: "", list: [] }, essentials: { title: "", list: [] }, fresh: [], themes: [], week: "" }
  var byId = {}, taken = {}, items, i, e, list, themes = [], week = null
  if (!catalog || !Array.isArray(catalog.items)) return out
  items = catalog.items
  for (i = 0; i < items.length; i++) if (items[i].kind === "app") byId["a:" + items[i].id] = items[i]
  function pick(ids) { var r = [], j; for (j = 0; j < ids.length; j++) if (byId["a:" + ids[j]]) r.push(byId["a:" + ids[j]]); return r }
  if (disc && Array.isArray(disc.hero)) for (i = 0; i < disc.hero.length; i++) {
    e = byId["a:" + disc.hero[i].id]
    if (e && iconFile(icons, e) !== "" && taken[keyOf(e)] !== true) { taken[keyOf(e)] = true; out.heroes.push({ e: e, label: disc.hero[i].label, headline: disc.hero[i].headline }) }
  }
  if (out.heroes.length === 0) {   // no Discover data: the catalogue's own featured picks
    list = featuredPicks(catalog.featured, icons)
    for (i = 0; i < list.length && out.heroes.length < 5; i++) if (iconFile(icons, list[i]) !== "") { taken[keyOf(list[i])] = true; out.heroes.push({ e: list[i], label: "", headline: "" }) }
  }
  if (disc && disc.trending) out.trending = { title: disc.trending.title, list: logosFirst(pick(disc.trending.ids), icons, taken) }
  if (disc && disc.collections && disc.collections[0]) out.essentials = { title: disc.collections[0].title, list: logosFirst(pick(disc.collections[0].ids), icons, taken) }
  list = []
  if (Array.isArray(catalog.fresh)) for (i = 0; i < catalog.fresh.length; i++) if (catalog.fresh[i].kind === "app") list.push(catalog.fresh[i])
  out.fresh = logosFirst(list, icons, taken)
  list = sortItems(items.filter(function(t) { return t.kind === "theme" }), "popular")
  for (i = 0; i < list.length; i++) {
    if (previewFile(previews, list[i]) === "") continue
    if (week === null && disc && disc.week !== "" && (list[i].id === disc.week || list[i].id.indexOf(disc.week + "-") === 0)) week = list[i]
    else if (themes.length < 60) themes.push(list[i])
  }
  out.themes = week ? [week].concat(themes) : themes
  out.week = week ? week.id : ""
  return out
}

// How many cards of at least `min` fit a shelf `width` wide, and how wide each is. When the shelf holds more than
// fit, a strip of the next card (`peek`) shows at the edge: the hint that it goes on.
function shelfFit(width, min, gap, peek, count) {
  var n, w
  if (!(width > 0) || !(min > 0)) return { n: 1, w: 0 }
  n = Math.max(1, Math.floor((width + gap) / (min + gap)))
  if (count > n) { n = Math.max(1, Math.floor((width - peek) / (min + gap))); w = Math.floor((width - peek - n * gap) / n) }
  else w = Math.floor((width - (n - 1) * gap) / n)
  return { n: n, w: Math.max(1, w) }
}
