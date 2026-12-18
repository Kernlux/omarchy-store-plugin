.pragma library
// Shown in the widget's Settings page; the self-check keeps it equal to manifest.json.
var VERSION = "1.7.0"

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

function clean(s, max) {
  if (typeof s !== "string") return ""
  return s.replace(BAD_CHARS, " ").replace(/\s+/g, " ").trim().slice(0, max)
}

// A long text cut at a word, ending in an ellipsis.
function brief(s, max) {
  var t = clean(s, 4000)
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

function item(kind, o, tag) {
  if (!o || typeof o !== "object" || typeof o.id !== "string" || !ID_RE.test(o.id)) return null
  var name = clean(o.name, 60)
  if (name === "") return null
  var about = brief(o.description, 700)
  var summary = kind === "app" ? clean(o.summary, 160) : about.slice(0, 160)
  var by = clean(kind === "app" ? o.developer : o.author, 60)
  var colors = []
  if (kind === "theme" && Array.isArray(o.palette))
    for (var i = 0; i < o.palette.length && colors.length < 9; i++) if (typeof o.palette[i] === "string" && HEX_RE.test(o.palette[i])) colors.push(o.palette[i])
  var from = kind === "app" ? origin(o) : { pkgs: [], method: "", repo: "", pkg: "", size: "", updated: "" }
  return { kind: kind, id: o.id, name: name, summary: summary, about: about, by: by, license: licence(o.license), version: version(o), colors: colors,
           added: "", when: arrived(kind, o), pop: popularity(kind, o), pkgs: from.pkgs, method: from.method, repo: from.repo, pkg: from.pkg, size: from.size, updated: from.updated,
           tag: tag, cat: kind === "theme" ? "themes" : (typeof o.category === "string" ? o.category : ""),
           nameLow: name.toLowerCase(), low: (name + " " + o.id + " " + summary + " " + tag + " " + by).toLowerCase() }
}

function parseCatalog(text) {
  var out = { items: [], featured: [], fresh: [], sections: [], valid: false }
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
  for (i = 0; i < picks.length && out.featured.length < 12; i++) {
    if (typeof picks[i] !== "string" || used["a:" + picks[i]] || !apps["a:" + picks[i]]) continue
    used["a:" + picks[i]] = true; out.featured.push(apps["a:" + picks[i]])
  }
  // Shelves for the front page: featured, then the store's categories in the store's order, then themes.
  var counts = {}
  for (i = 0; i < out.items.length; i++) counts["c:" + out.items[i].cat] = (counts["c:" + out.items[i].cat] || 0) + 1
  fresh.sort(function(a, b) { return a[0] < b[0] ? 1 : a[0] > b[0] ? -1 : a[1] - b[1] })   // newest first
  for (i = 0; i < fresh.length; i++) out.fresh.push(fresh[i][2])
  if (out.featured.length > 0) out.sections.push({ id: "featured", name: "", count: out.featured.length })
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

function sectionItems(catalog, id) {
  if (!catalog || !Array.isArray(catalog.items)) return []
  if (id === "featured") return catalog.featured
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
  legal: "https://omarchystore.com/legal/", about: "https://omarchystore.com/about/",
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

// File name of an entry's shipped icon, or "" when there is none. The id is checked again here.
function iconFile(icons, entry) {
  if (!icons || !entry || entry.kind !== "app" || typeof entry.id !== "string" || !ID_RE.test(entry.id) || icons["i:" + entry.id] !== true) return ""
  return "assets/icons/" + entry.id + ".png"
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
    seen["p:" + c.id] = true; counts["c:" + cat] = (counts["c:" + cat] || 0) + 1
    out.items.push({ kind: "plugin", id: c.id, name: name, summary: summary, about: summary, by: by, license: clean(c.l, 40),
                     version: /^[0-9A-Za-z][0-9A-Za-z._+~-]{0,23}$/.test(v) ? v : "", colors: [], verified: c.ok === true, when: arrived("plugin", c), pop: popularity("plugin", c),
                     tag: names["c:" + cat] || "", cat: "plugin:" + cat, nameLow: name.toLowerCase(), low: (name + " " + c.id + " " + summary + " " + by).toLowerCase() })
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
    if (typeof o[k] === "string") out["s:" + k] = clean(o[k], 200)
    else if (o[k] && typeof o[k] === "object" && !Array.isArray(o[k])) {
      var forms = {}
      for (var f in o[k]) if (Object.prototype.hasOwnProperty.call(o[k], f) && /^(zero|one|two|few|many|other)$/.test(f) && typeof o[k][f] === "string") forms[f] = clean(o[k][f], 200)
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
function assemble(catalog, plugins, tr) {
  if (!catalog || !catalog.valid) return null
  var t = tr && tr.valid ? tr : { cats: {}, apps: {} }
  function catName(id, name) { return t.cats["c:" + id] || name }
  function one(it) {
    var x = it.kind === "app" ? t.apps["a:" + it.id] : null, tag = it.kind === "theme" ? it.tag : catName(it.cat.replace(/^plugin:/, ""), it.tag)
    if (!x && tag === it.tag) return it
    var c = {}
    for (var k in it) c[k] = it[k]
    c.tag = tag
    if (x) { if (x[0] !== "") c.summary = x[0]; if (x[1] !== "") c.about = x[1]; c.low = it.low + " " + x[0].toLowerCase() }
    return c
  }
  var out = { items: [], featured: [], fresh: [], sections: [], pluginSections: [], pluginCount: 0, valid: true }, byId = {}, i, it
  for (i = 0; i < catalog.items.length; i++) { it = one(catalog.items[i]); out.items.push(it); if (it.kind === "app") byId["a:" + it.id] = it }
  for (i = 0; i < catalog.featured.length; i++) out.featured.push(byId["a:" + catalog.featured[i].id] || catalog.featured[i])
  if (Array.isArray(catalog.fresh)) for (i = 0; i < catalog.fresh.length; i++) out.fresh.push(byId["a:" + catalog.fresh[i].id] || catalog.fresh[i])
  for (i = 0; i < catalog.sections.length; i++) out.sections.push({ id: catalog.sections[i].id, name: catName(catalog.sections[i].id, catalog.sections[i].name), count: catalog.sections[i].count })
  if (plugins && plugins.valid) {
    for (i = 0; i < plugins.items.length; i++) out.items.push(one(plugins.items[i]))
    for (i = 0; i < plugins.sections.length; i++) out.pluginSections.push({ id: plugins.sections[i].id, name: catName(plugins.sections[i].id.replace(/^plugin:/, ""), plugins.sections[i].name), count: plugins.sections[i].count })
    out.pluginCount = plugins.items.length
    out.sections.push({ id: "plugins", name: "", count: plugins.items.length })
  }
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
