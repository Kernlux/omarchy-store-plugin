.pragma library
// Shown in the widget's Settings page; the self-check keeps it equal to manifest.json.
var VERSION = "1.2.0"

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
var MAX_CATALOG_BYTES = 20 * 1024 * 1024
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

function item(kind, o, tag) {
  if (!o || typeof o !== "object" || typeof o.id !== "string" || !ID_RE.test(o.id)) return null
  var name = clean(o.name, 60)
  if (name === "") return null
  var about = brief(o.description, 400)
  var summary = kind === "app" ? clean(o.summary, 160) : about.slice(0, 160)
  var by = clean(kind === "app" ? o.developer : o.author, 60)
  var colors = []
  if (kind === "theme" && Array.isArray(o.palette))
    for (var i = 0; i < o.palette.length && colors.length < 9; i++) if (typeof o.palette[i] === "string" && HEX_RE.test(o.palette[i])) colors.push(o.palette[i])
  return { kind: kind, id: o.id, name: name, summary: summary, about: about, by: by, license: clean(o.license, 40), version: version(o), colors: colors,
           tag: tag, cat: kind === "theme" ? "themes" : (typeof o.category === "string" ? o.category : ""),
           nameLow: name.toLowerCase(), low: (name + " " + o.id + " " + summary + " " + tag + " " + by).toLowerCase() }
}

function parseCatalog(text) {
  var out = { items: [], featured: [], sections: [], valid: false }
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_CATALOG_BYTES) return out
  var o
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!o || typeof o !== "object" || Array.isArray(o) || !Array.isArray(o.apps)) return out
  var tags = {}, i, c
  if (Array.isArray(o.categories)) for (i = 0; i < o.categories.length && i < 100; i++) {
    c = o.categories[i]
    if (c && typeof c.id === "string" && ID_RE.test(c.id)) tags["c:" + c.id] = clean(c.name, 30)
  }
  var apps = {}, seen = {}, it
  for (i = 0; i < o.apps.length && out.items.length < MAX_ITEMS; i++) {
    c = o.apps[i]
    if (!c || c.archived === true || c.available === false) continue
    it = item("app", c, typeof c.category === "string" ? (tags["c:" + c.category] || "") : "")
    if (!it || seen["a:" + it.id]) continue
    seen["a:" + it.id] = true; apps["a:" + it.id] = it; out.items.push(it)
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
  if (out.featured.length > 0) out.sections.push({ id: "featured", name: "", count: out.featured.length })
  if (Array.isArray(o.categories)) for (i = 0; i < o.categories.length && i < 100; i++) {
    c = o.categories[i]
    if (c && typeof c.id === "string" && tags["c:" + c.id] && counts["c:" + c.id] && c.id !== "themes" && c.id !== "featured")
      out.sections.push({ id: c.id, name: tags["c:" + c.id], count: counts["c:" + c.id] })
  }
  if (counts["c:themes"]) out.sections.push({ id: "themes", name: "", count: counts["c:themes"] })
  out.valid = true
  return out
}

function sectionItems(catalog, id) {
  if (!catalog || !Array.isArray(catalog.items)) return []
  if (id === "featured") return catalog.featured
  var out = []
  for (var i = 0; i < catalog.items.length; i++) if (catalog.items[i].cat === id) out.push(catalog.items[i])
  return out
}

// A picture for each shelf, from the bar's icon font. Unknown shelves get a plain grid.
var GLYPHS = { featured: "\u{F04CE}", ai: "\u{F06A9}", browsers: "\u{F059F}", communication: "\u{F0369}", "developer-tools": "\u{F0174}",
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
function themeId(v) { return typeof v === "string" && ID_RE.test(v) ? v : "" }   // "" = the desktop's own theme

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
    var bg = theme.background, dark = lum(bg) < 0.4, safe = dark ? "#f2f5fa" : "#101318"
    var fg = rgb(theme.foreground) ? theme.foreground : safe
    if (contrast(fg, bg) < 4.5) fg = safe
    var ac = rgb(theme.accent) ? theme.accent : "#7aa2f7"
    if (contrast(ac, bg) < 2.2) ac = mix(ac, safe, 0.45)
    p = { bg0: bg, bg1: bg, bg2: bg, fg: fg, accent: ac }
  } else {
    var s = SHADES[glassMode(shade)]
    p = { bg0: s.bg0, bg1: s.bg1, bg2: s.bg2, fg: s.fg, accent: s.accent }
  }
  p.ink = ink(p.accent)
  p.light = lum(p.bg1) > 0.4
  return p
}

// The themes Terminal can wear (assets/term-themes.json, the store's curated list). Every colour is checked.
function parseTermThemes(text) {
  var out = [], o
  if (typeof text !== "string" || text.length === 0 || text.length > 200000) return out
  try { o = JSON.parse(text) } catch (e) { return out }
  if (!Array.isArray(o)) return out
  for (var i = 0; i < o.length && out.length < 40; i++) {
    var t = o[i]
    if (!t || typeof t !== "object" || typeof t.id !== "string" || !ID_RE.test(t.id) || typeof t.background !== "string" || !HEX_RE.test(t.background)) continue
    var name = clean(t.name, 40)
    if (name === "") continue
    out.push({ id: t.id, name: name, background: t.background, foreground: typeof t.foreground === "string" && HEX_RE.test(t.foreground) ? t.foreground : "",
               accent: typeof t.accent === "string" && HEX_RE.test(t.accent) ? t.accent : "" })
  }
  return out
}

function termTheme(list, id) {
  if (!Array.isArray(list) || themeId(id) === "") return null
  for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i]
  return null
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
                     version: /^[0-9A-Za-z][0-9A-Za-z._+~-]{0,23}$/.test(v) ? v : "", colors: [], verified: c.ok === true,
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
  var out = { items: [], featured: [], sections: [], pluginSections: [], pluginCount: 0, valid: true }, byId = {}, i, it
  for (i = 0; i < catalog.items.length; i++) { it = one(catalog.items[i]); out.items.push(it); if (it.kind === "app") byId["a:" + it.id] = it }
  for (i = 0; i < catalog.featured.length; i++) out.featured.push(byId["a:" + catalog.featured[i].id] || catalog.featured[i])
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
