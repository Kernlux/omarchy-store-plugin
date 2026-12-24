// Self-check for kernlux.omarchy-store. Run from the repository root: node tests/selfcheck.js
// No dependencies, no network, no display.
const fs = require("fs"), path = require("path"), vm = require("vm"), assert = require("assert")
const dir = path.join(__dirname, "..")
const read = (f) => fs.readFileSync(path.join(dir, f), "utf8")
const M = {}; vm.createContext(M); vm.runInContext(read("Model.js").replace(/^\.pragma library\s*$/m, ""), M)
const NOW = 1800000000
const ok = (o) => JSON.stringify(o)
const same = (a, b) => assert.strictEqual(JSON.stringify(a), JSON.stringify(b))
let n = 0; const t = (name, fn) => { fn(); n++; console.log("ok -", name) }

// ---- pacman's output is untrusted ----
t("updates: well-formed lines become name, old and new version", () => same(M.parseUpdates("linux 6.1-1 -> 6.2-1\nyay 12.0-1 -> 1:12.1-1\n"), [{ name: "linux", from: "6.1-1", to: "6.2-1" }, { name: "yay", from: "12.0-1", to: "1:12.1-1" }]))
t("updates: none", () => { for (const s of ["", "\n\n", undefined, null, 7]) same(M.parseUpdates(s), []) })
t("updates: ignored packages are not listed", () => same(M.parseUpdates("linux 6.1-1 -> 6.2-1 [ignored]\nyay 1 -> 2").map((u) => u.name), ["yay"]))
for (const bad of ['<img src="https://example.invalid/t"> 1 -> 2', "<b>x</b> 1 -> 2", "error: failed to init", "a b c d e", "$(id) 1 -> 2", "-flag 1 -> 2", "pkg 1 => 2", "UPPER 1 -> 2", "x".repeat(90) + " 1 -> 2", "pkg <b>1</b> -> 2", "pkg 1 -> <i>2</i>", "pkg 1 -> $(id)"])
  t("updates: markup-shaped or odd line not listed: " + bad.slice(0, 30), () => same(M.parseUpdates(bad + "\nok 1 -> 2").map((u) => u.name), ["ok"]))
t("updates: list is capped, oversize output rejected", () => { assert.strictEqual(M.parseUpdates("p 1 -> 2\n".repeat(20000)).length, 9999); assert.strictEqual(M.parseUpdates("p 1 -> 2\n".repeat(200000)).length, 0) })
t("updates command: fixed text, read-only pacman query, no network tools", () => { const c = M.updatesCommand()
  assert.strictEqual(c, 'd="${TMPDIR:-/tmp}/checkup-db-$(id -u)"; if [ -O "$d" ] && [ -d "$d/sync" ] && [ -e "$d/local" ]; then LC_ALL=C exec pacman -Qu --dbpath "$d"; else LC_ALL=C exec pacman -Qu; fi')
  assert(!/-S|checkupdates|sudo|curl|wget/.test(c)) })

// ---- the commands are fixed ----
const HEAD = 'a="$HOME/.local/bin/omarchy-store-desktop"; [ -x "$a" ] || a=$(command -v omarchy-store-desktop) || exec xdg-open https://omarchystore.com/; "$a"'
const TAIL = ' & sleep 0.4; exec omarchy-launch-or-focus com.omarchystore.Store true'
t("three fixed commands, exact text", () => { assert.strictEqual(M.command("store"), HEAD + TAIL)
  assert.strictEqual(M.command("updates"), HEAD + " --updates" + TAIL); assert.strictEqual(M.command("installed"), HEAD + " --installed" + TAIL) })
for (const bad of ["", "update-all", "--updates; id", "constructor", "__proto__", "toString", undefined, null, 7])
  t("unknown view runs nothing: " + String(bad), () => assert.strictEqual(M.command(bad), ""))

// ---- the catalog file is untrusted too ----
const cat = (o) => M.parseCatalog(ok(o))
const app = (o) => Object.assign({ id: "demo", name: "Demo", summary: "A demo app", category: "tools" }, o)
t("catalog: good entry", () => { const r = cat({ apps: [app({})], categories: [{ id: "tools", name: "Tools" }], themes: [{ id: "night", name: "Night", description: "Dark", author: "Someone" }] })
  assert(r.valid && r.items.length === 2); same([r.items[0].kind, r.items[0].tag, r.items[0].cat, r.items[1].kind, r.items[1].cat], ["app", "Tools", "tools", "theme", "themes"])
  same(r.sections, [{ id: "tools", name: "Tools", count: 1 }, { id: "themes", name: "", count: 1 }]); same(M.sectionItems(r, "tools").map((i) => i.id), ["demo"]); same(M.sectionItems(r, "nope"), []) })
t("catalog: the copy shipped with the plugin is valid and complete", () => { const r = M.parseCatalog(read("assets/catalog.json"))
  assert(r.valid && r.items.length > 1000 && r.sections.length > 5 && r.featured.length > 0); assert(fs.statSync(path.join(dir, "assets/catalog.json")).size < 2 * 1024 * 1024) })
t("shelf pictures: one glyph each, unknown ids get the default", () => { for (const id of ["featured", "themes", "games", "nope", "__proto__", "constructor"]) assert.strictEqual([...M.glyph(id)].length, 1) })
for (const bad of ["../x", "a b", "A", "", "x;id", "$(id)", "a/b", "x".repeat(65), 7, null])
  t("catalog: bad id dropped: " + String(bad).slice(0, 20), () => assert.strictEqual(cat({ apps: [app({ id: bad })] }).items.length, 0))
t("catalog: markup-shaped name stays literal text, control characters removed", () => { const r = cat({ apps: [app({ name: '<b>x</b>\u0000\n\u202e<img src=x>', summary: "a\tb\r\nc" })] })
  assert.strictEqual(r.items[0].name, "<b>x</b> <img src=x>"); assert.strictEqual(r.items[0].summary, "a b c") })
t("catalog: long text is cut", () => { const r = cat({ apps: [app({ name: "n".repeat(500), summary: "s".repeat(5000), description: "d".repeat(50000), developer: "v".repeat(900) })] }).items[0]
  same([r.name.length, r.summary.length], [60, 160]) })
t("catalog: archived, unavailable, nameless and duplicate entries dropped", () => assert.strictEqual(
  cat({ apps: [app({ archived: true }), app({ id: "b", available: false }), app({ id: "c", name: "" }), app({ id: "d" }), app({ id: "d", name: "Twin" }), "x", null, 3] }).items.map((i) => i.name).join(), "Demo"))
t("catalog: featured keeps the store's order, known apps only", () => same(
  cat({ apps: [app({ id: "a" }), app({ id: "b" }), app({ id: "c" })], featured: { hero: [{ app: "c" }, { app: "nope" }, null, { app: 5 }], collections: [{ apps: ["a", "c", "<b>"] }] } }).featured.map((i) => i.id), ["c", "a"]))
for (const [why, s] of [["not json", "<html>"], ["empty", ""], ["no apps", "{}"], ["array", "[]"], ["apps not a list", '{"apps":{}}'], ["undefined", undefined]])
  t("catalog rejected: " + why, () => assert.strictEqual(M.parseCatalog(s).valid, false))
const shop = cat({ apps: [app({ id: "btop", name: "btop", summary: "Monitor" }), app({ id: "top-notes", name: "Top Notes", summary: "Notes" }), app({ id: "editor", name: "Editor", summary: "Edits video on top" })] }).items
t("search: every word must match; name matches first", () => { same(M.search(shop, "top", 10).map((i) => i.id), ["top-notes", "btop", "editor"])
  same(M.search(shop, "video edit", 10).map((i) => i.id), ["editor"]); same(M.search(shop, "TOP", 1).map((i) => i.id), ["top-notes"]) })
t("search: empty or odd input finds nothing", () => { for (const q of ["", "   ", null, undefined, 7, "zzzz"]) same(M.search(shop, q, 10), []); same(M.search(null, "a", 10), []) })
t("page address: fixed site, checked id only", () => { assert.strictEqual(M.pageUrl("app", "btop"), "https://omarchystore.com/app/btop/"); assert.strictEqual(M.pageUrl("theme", "tokyo-night"), "https://omarchystore.com/theme/tokyo-night/")
  for (const [k, i] of [["app", "a;id"], ["app", "../x"], ["app", "a/b"], ["app", ""], ["app", "x y"], ["app", "$(id)"], ["page", "btop"], ["", "btop"], ["app", null], ["app", "-x"]]) assert.strictEqual(M.pageUrl(k, i), "", k + " " + i) })

// ---- an entry's page ----
t("page: description, licence, version and colours are cut and checked", () => {
  const r = M.parseCatalog(JSON.stringify({ apps: [{ id: "demo", name: "Demo", description: "<b>d</b>" + "d".repeat(5000), license: "l".repeat(900), package: { version: "17:5.3.0-1" } },
    { id: "odd", name: "Odd", version: "<img src=x>" }, { id: "tag", name: "Tag", release: "v2.1" }],
    themes: [{ id: "th", name: "Th", palette: ["#0f0d1c", "red", "#4CC2FF", "javascript:x", 7, "#12345", "#abcdef"].concat(Array(20).fill("#111111")) }] }))
  const [a, o, g, th] = r.items
  same([a.about.length, a.about.slice(0, 8), a.about.slice(-1), a.license.length, a.version], [700, "<b>d</b>", "\u2026", 40, "5.3.0"])
  same([M.brief("one two three four five six", 16), M.brief("short", 16), M.brief(null, 16)], ["one two three\u2026", "short", ""]); same([o.version, g.version], ["", "2.1"])
  assert.strictEqual(th.colors.length, 9); for (const c of th.colors) assert(/^#[0-9a-fA-F]{6}$/.test(c)); same(a.colors, []) })
t("look: only glass or terminal", () => { same(["terminal", "glass", "", null, undefined, "<b>", 7, {}].map(M.look), ["terminal", "glass", "glass", "glass", "glass", "glass", "glass", "glass"]) })

// ---- plugins and translations ----
t("plugins: checked ids, categories, verified flag; markup stays text", () => {
  const r = M.parsePlugins(JSON.stringify({ categories: [{ id: "system", name: "System" }, { id: "other", name: "Other" }], plugins: [
    { id: "dev.x.stats", n: "<b>Stats</b>", d: "d".repeat(900), a: "A", v: "1.2.3", c: "system", l: "MIT", ok: true }, { id: "../x", n: "Bad" }, { id: "a.b", n: "" }, { id: "dev.x.stats", n: "Dup" },
    { id: "odd.cat", n: "Odd", c: "__proto__", v: "<v>", ok: "yes" }, null, 7] }))
  same(r.items.map((i) => [i.kind, i.id, i.name, i.cat, i.verified, i.version, i.summary.length]), [["plugin", "dev.x.stats", "<b>Stats</b>", "plugin:system", true, "1.2.3", 200], ["plugin", "odd.cat", "Odd", "plugin:other", false, "", 0]])
  same(r.sections, [{ id: "plugin:system", name: "System", count: 1 }, { id: "plugin:other", name: "Other", count: 1 }])
  for (const bad of ["", "{}", "[]", null, '{"plugins":[]}']) assert.strictEqual(M.parsePlugins(bad).valid, false)
  assert.strictEqual(M.pageUrl("plugin", "dev.x.stats"), "https://omarchystore.com/plugin/dev.x.stats/") })
t("plugins: the shipped list is valid", () => { const r = M.parsePlugins(read("assets/plugins.json")); assert(r.valid && r.items.length > 1000 && r.sections.length > 3) })
t("translations: only the store's languages, file name from a checked code", () => {
  same(["es", "es-MX", "ZH_cn", "en", "", null, "../x", "xx", "es/../../x", 7].map(M.translationFile), ["assets/translations/es.json", "assets/translations/es.json", "assets/translations/zh.json", "", "", "", "", "", "", ""]) })
t("translations: checked ids, cut texts, odd shapes ignored", () => {
  const r = M.parseTranslations(JSON.stringify({ cats: { tools: "Herramientas", "../x": "no", ok2: 7 }, apps: { demo: ["Resumen", "L".repeat(900)], "a/b": ["x", "y"], bad: "str", __proto__: ["p", "q"] } }))
  same(Object.keys(r.cats), ["c:tools"]); same(Object.keys(r.apps), ["a:demo"]); same([r.apps["a:demo"][0], r.apps["a:demo"][1].length], ["Resumen", 400])
  for (const bad of ["", "nope", "[]", null]) assert.strictEqual(M.parseTranslations(bad).valid, false) })
t("assemble: catalog + plugins + translations; English stays searchable; originals untouched", () => {
  const c = M.parseCatalog(JSON.stringify({ categories: [{ id: "tools", name: "Tools" }], apps: [{ id: "demo", name: "Demo", category: "tools", summary: "A sample", description: "Long" }], themes: [{ id: "th", name: "Th" }], featured: { hero: [{ app: "demo" }] } }))
  const p = M.parsePlugins(JSON.stringify({ categories: [{ id: "system", name: "System" }], plugins: [{ id: "a.b", n: "Meter", c: "system" }] }))
  const tr = M.parseTranslations(JSON.stringify({ cats: { tools: "Herramientas", system: "Sistema" }, apps: { demo: ["Una muestra", "Largo"] } }))
  const all = M.assemble(c, p, tr)
  same(all.sections, [{ id: "featured", name: "", count: 1 }, { id: "tools", name: "Herramientas", count: 1 }, { id: "themes", name: "", count: 1 }, { id: "plugins", name: "", count: 1 }])
  same(all.pluginSections, [{ id: "plugin:system", name: "Sistema", count: 1 }]); same(all.items.map((i) => [i.id, i.summary, i.tag]), [["demo", "Una muestra", "Herramientas"], ["th", "", ""], ["a.b", "", "Sistema"]])
  same([all.featured[0].about, c.items[0].summary, c.items[0].tag], ["Largo", "A sample", "Tools"]); same(M.search(all.items, "sample", 5).map((i) => i.id), ["demo"]); same(M.search(all.items, "muestra", 5).map((i) => i.id), ["demo"])
  same(M.sectionItems(all, "plugin:system").map((i) => i.id), ["a.b"])
  const plain = M.assemble(c, null, null); same(plain.sections.map((s) => s.id), ["featured", "tools", "themes"]); same(plain.items[0].summary, "A sample"); assert.strictEqual(M.assemble(null, p, tr), null) })
t("translations: every shipped file is valid and names only real apps", () => { const ids = new Set(M.parseCatalog(read("assets/catalog.json")).items.map((i) => i.id))
  const files = fs.readdirSync(path.join(dir, "assets/translations")).sort(); same(files, ["de", "el", "es", "fr", "it", "ja", "ru", "zh"].map((l) => l + ".json"))
  for (const f of files) { const r = M.parseTranslations(read("assets/translations/" + f)); assert(r.valid && Object.keys(r.apps).length > 1000 && Object.keys(r.cats).length > 5, f) } })

// ---- opening a page inside the store app: the script is run for real against stand-in programs ----
t("page path for the app: checked id only", () => { same([M.pagePath("app", "btop"), M.pagePath("plugin", "dev.x.y"), M.pagePath("theme", "t-1")], ["/app/btop/", "/plugin/dev.x.y/", "/theme/t-1/"])
  for (const [k, i] of [["app", "../x"], ["app", "a/b"], ["app", "$(id)"], ["app", "a;b"], ["page", "btop"], ["app", ""], ["app", null], ["app", "-x"], ["app", "/evil.example"]]) assert.strictEqual(M.pagePath(k, i), "", k + " " + i) })
t("open in app: fixed script, page only as arguments", () => { const s = M.openInAppScript(); assert(!/omarchystore\.com|\/app\/|\$\{|eval/.test(s)); same(s.match(/"\$[12]"/g), ['"$2"', '"$1"']); assert(!/\$[12](?!")/.test(s.replace(/"\$[12]"/g, ""))) })
{
  const cp = require("child_process"), os = require("os")
  const run = (app) => { // app: "new" (knows --open), "old" (exit 2 on unknown options), "none"
    const home = fs.mkdtempSync(path.join(os.tmpdir(), "oss-")), bin = path.join(home, "bin"), log = path.join(home, "log")
    fs.mkdirSync(bin); fs.mkdirSync(path.join(home, ".local/bin"), { recursive: true })
    const stub = (file, body) => fs.writeFileSync(file, "#!/bin/bash\n" + body + "\n", { mode: 0o755 })
    for (const n of ["xdg-open", "omarchy-launch-or-focus"]) stub(path.join(bin, n), `echo "${n} $*" >> "${log}"`)
    stub(path.join(bin, "sleep"), ":")
    if (app !== "none") stub(path.join(home, ".local/bin/omarchy-store-desktop"), `echo "app $*" >> "${log}"\n` + (app === "old" ? '[ $# -eq 0 ] || exit 2' : "exit 0"))
    const r = cp.spawnSync("/bin/bash", ["-c", M.openInAppScript(), "omarchy-store", "/app/$(touch pwned)/", "https://omarchystore.com/app/x/"], { env: { HOME: home, PATH: bin }, cwd: home })
    cp.spawnSync("/bin/sleep", ["0.3"])
    const out = fs.existsSync(log) ? fs.readFileSync(log, "utf8").trim().split("\n").sort() : [], pwned = fs.existsSync(path.join(home, "pwned"))
    fs.rmSync(home, { recursive: true, force: true }); return { out, pwned, status: r.status }
  }
  t("open in app: an app that knows --open gets the page and nothing else runs", () => same(run("new"), { out: ["app --open /app/$(touch pwned)/"], pwned: false, status: 0 }))
  t("open in app: an older app is opened and brought forward instead", () => same(run("old"), { out: ["app ", "app --open /app/$(touch pwned)/", "omarchy-launch-or-focus com.omarchystore.Store true"], pwned: false, status: 0 }))
  t("open in app: with no app the page opens in the browser", () => same(run("none"), { out: ["xdg-open https://omarchystore.com/app/x/"], pwned: false, status: 0 }))
}

// ---- static checks on the QML ----
const qmlFiles = fs.readdirSync(dir).filter((f) => f.endsWith(".qml"))
const qml = qmlFiles.map(read).join("\n"), code = (qml + read("Model.js")).replace(/(^|\s)\/\/.*$/mg, "")
t("every Text item is PlainText", () => {
  let count = 0
  for (const f of qmlFiles) { const lines = read(f).split("\n")
    lines.forEach((line, i) => { const m = /^(\s*)Text \{\s*$/.exec(line); if (!m) return
      const end = lines.findIndex((l, j) => j > i && l === m[1] + "}"); assert(end > i, f + ":" + (i + 1))
      assert(lines.slice(i, end).some((l) => /^\s*textFormat: Text\.PlainText\s*$/.test(l)), `Text without PlainText at ${f}:${i + 1}`); count++ }) }
  assert(count >= 8, "found " + count)
})
t("no rich/auto text anywhere", () => assert(!/Text\.(RichText|StyledText|MarkdownText|AutoText)/.test(qml)))
t("no Timer, sockets or web requests", () => assert(!/\b(Timer|XMLHttpRequest|WebSocket|Socket|fetch|execDetached)\b|0\.0\.0\.0/.test(code)))
t("ten processes, all fixed text: update count, app present, bounded read, remove question, installed list, themes list, Refresh, the My themes listing, the version check on a click, and the screensavers listing", () => { same(code.match(/\bProcess \{/g).length, 10); assert(/active: root\.opened && root\.showMine && root\.mineTab === "savers"/.test(qml) && /command: \["bash", "-c", Model\.saversScript\(\)\]/.test(qml)); assert(/active: root\.opened && root\.showMine\s*sourceComponent: Component \{\s*Process \{\s*id: mineProcess\s*command: \["bash", "-c", Model\.myThemesScript\(\)\]/.test(qml)); assert(/active: root\.opened && root\.removeAsk !== ""/.test(qml) && /command: \["bash", "-c", Model\.canRemoveScript\(\), "omarchy-store", ask\.modelData\]/.test(qml) && /exitCode === 0 && ask\.modelData === root\.removeAsk/.test(qml)); assert(/active: root\.opened\s*sourceComponent: Component \{\s*Process \{\s*id: installedProcess\s*command: \["bash", "-c", Model\.installedCommand\(\)\]/.test(qml)); assert.strictEqual(M.installedCommand(), "LC_ALL=C exec pacman -Qq"); assert(/Process \{\s*id: updatesProcess\s*command: \["bash", "-c", Model\.updatesCommand\(\)\]/.test(qml)) })
t("pacman's log is watched, never read", () => assert(/path: "\/var\/log\/pacman\.log"\s*preload: false/.test(qml)))
t("pictures are files only, never the network: the plugin's own, and in My themes the pictures inside the theme folders on this computer", () => { for (const f of ["assets/icon.png", "assets/lockup.png", "assets/wordmark-light.png"]) assert(fs.statSync(path.join(dir, f)).size > 1000)
  same([...new Set([...qml.matchAll(/source: ([^\n]+)/g)].map((m) => m[1]).filter((s) => !s.includes("Panel.qml")))].sort(), ["Model.fileUrl(wall.path)", 'Qt.resolvedUrl("assets/icon.png")', 'Qt.resolvedUrl("assets/lockup.png")', 'Qt.resolvedUrl("assets/wordmark-light.png")', "Qt.resolvedUrl(logo.file)", "Qt.resolvedUrl(pagePreview.file)", "Qt.resolvedUrl(pageShot.file)", "card.store.pictureOf(card.e)", 'tile.file !== "" ? Qt.resolvedUrl(tile.file) : ""'].sort())
  // the two new ones resolve inside the plugin only: a logo prepared for the tiles, a shipped preview or screenshot
  assert(/function pictureOf\(e\) \{ var f = e && e\.kind === "theme" \? Model\.previewFile\(previews, e\) : Model\.shotFile\(shots, e\); return f === "" \? "" : Qt\.resolvedUrl\(f\) \}/.test(qml) && /readonly property string file: store && e \? store\.bigFile\(e\) : ""/.test(read("LogoTile.qml")) && M.bigIconFile({ ready: true, full: {} }, { "i:../x": true }, { kind: "app", id: "../x" }) === "")
  // Wall.qml is the only place a file outside the plugin is drawn, and its path is always one the My themes listing named
  same([...new Set(qml.match(/\n\s+path: [^\n]+/g).map((s) => s.trim()).filter((s) => !/Qt\.resolvedUrl|appCatalogPath|ownCatalogPath|Quickshell\.env|pacman\.log|modelData$|root\.(stage|refresh)|shippedCatalogPath/.test(s)))].sort(), ['path: card.info ? card.info.pic : ""', 'path: card.theme && card.theme.hero ? card.theme.hero.path : ""', 'path: mine.picked && mine.picked.thumb ? mine.picked.path : ""', 'path: thumb.modelData.thumb ? thumb.modelData.path : ""'])
  assert(/sourceSize\.width: wall\.wide\s*fillMode: Image\.PreserveAspectCrop\s*clip: true\s*smooth: true\s*asynchronous: true/.test(read("Wall.qml")))
  same(["/home/a/.config/omarchy/themes/x/backgrounds/1 a(b).jpg", "/a/../etc/passwd", "relative.jpg", "/a\nb.jpg", "", null, "/a/#?%.png"].map(M.fileUrl), ["file:///home/a/.config/omarchy/themes/x/backgrounds/1%20a(b).jpg", "", "", "", "", "", "file:///a/%23%3F%25.png"])
  assert(!/Image \{[^}]*source: [^\n]*(http|\+)/.test(qml)); same(qml.match(/readonly property string file: [^\n]+/g).sort(), ["readonly property string file: Model.previewFile(root.previews, root.entry)", "readonly property string file: Model.shotFile(root.shots, root.entry)", 'readonly property string file: store && e ? store.bigFile(e) : ""'])
  // every other picture goes through Logo, whose file comes from Model.iconFile / Model.previewFile
  same([...new Set(qml.match(/\n\s+file: [^\n]+/g).map((s) => s.trim()))].sort(), ["file: root.entryFile(like.modelData)", "file: root.entryFile(pick.modelData)", "file: root.entryFile(root.entry)", "file: root.entryFile(row.modelData)", "file: tile.store.entryFile(tile.e)"])
  assert(qml.includes("function entryFile(e) { return Model.iconFile(icons, e) || Model.pluginIconFile(pluginIcons, e) || Model.previewFile(previews, e) }")) })
t("previews: themes only, ids from the shipped list; every shipped file is a listed JPEG", () => { const ix = M.parseIconIndex(read("assets/previews/index.json"))
  same([M.previewFile(ix, { kind: "theme", id: "tokyo-night" }), M.previewFile(ix, { kind: "app", id: "tokyo-night" }), M.previewFile(ix, { kind: "theme", id: "../x" }), M.previewFile(ix, { kind: "theme", id: "no-such-theme-here" }), M.previewFile(null, { kind: "theme", id: "tokyo-night" })], ["assets/previews/tokyo-night.jpg", "", "", "", ""])
  const ids = JSON.parse(read("assets/previews/index.json")), files = fs.readdirSync(path.join(dir, "assets/previews")).filter((f) => f !== "index.json").sort(); same(files, ids.map((i) => i + ".jpg").sort()); assert(ids.length > 300)
  for (const f of files) { const b = fs.readFileSync(path.join(dir, "assets/previews", f)); assert(b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff && b.length < 80000, f) } })
t("helper: fixed answers for known questions, catalog matches for the rest, markup stays text", () => { const items = M.assemble(M.parseCatalog(read("assets/catalog.json")), M.parsePlugins(read("assets/plugins.json")), null).items
  const A = (q) => M.helperAnswer(q, items)
  assert(/never goes online/.test(A("is this safe?").text) && A("is this safe?").items.length === 0); assert(/banner/.test(A("How do updates work?").text)); assert(/Wear this theme/.test(A("how do I change the look").text))
  assert(/package manager/.test(A("how do i install btop").text)); assert(A("how do i install btop").items.some((i) => i.id === "btop")); assert(A("How do I install an app?").items.length === 0)
  assert(A("something like Photoshop").items.some((i) => /gimp|krita/.test(i.id)), "photoshop"); assert(A("A password manager").items.some((i) => /keepass|bitwarden/.test(i.id)), "password")
  assert(A("tokyo theme").items.every((i) => i.kind === "theme") && A("tokyo theme").items.length > 0); assert(A("clock plugin").items.every((i) => i.kind === "plugin"))
  assert(/couldn't find/.test(A("zzqqxx").text)); same(A("").items, []); assert(/Store Helper/.test(A("").text) && /Store Helper/.test(A(null).text))
  for (const q of ['<img src=x onerror=1>', "$(id)", "x".repeat(5000), 7, {}, "constructor", "__proto__"]) { const r = A(q); assert(typeof r.text === "string" && Array.isArray(r.items) && r.items.length <= 5) }
  for (const c of M.HELP_CHIPS) assert(A(c).text.length > 20, c); for (const h of M.HELP) assert(!/https?:|<|>/.test(h[2]), h[2].slice(0, 30)) })
t("icons: only ids from the shipped list, checked, apps only", () => { const ix = M.parseIconIndex(JSON.stringify(["btop", "../x", "a/b", 7, null, "A", "ok-1"]))
  same(Object.keys(ix), ["i:btop", "i:ok-1"]); for (const bad of ["", "{}", "nope", null, undefined, "x".repeat(2e6)]) same(M.parseIconIndex(bad), {})
  assert.strictEqual(M.iconFile(ix, { kind: "app", id: "btop" }), "assets/icons/btop.png")
  for (const e of [{ kind: "app", id: "missing" }, { kind: "theme", id: "btop" }, { kind: "app", id: "../x" }, { kind: "app", id: "constructor" }, null, { kind: "app" }]) assert.strictEqual(M.iconFile(ix, e), "")
  assert.strictEqual(M.iconFile(null, { kind: "app", id: "btop" }), "") })
t("icons: every shipped file is listed, a 64 px PNG, and nothing else is in the folder", () => { const ids = JSON.parse(read("assets/icons/index.json")), files = fs.readdirSync(path.join(dir, "assets/icons")).filter((f) => f !== "index.json").sort()
  same(files, ids.map((i) => i + ".png").sort()); assert(ids.length > 100)
  for (const f of files) { const b = fs.readFileSync(path.join(dir, "assets/icons", f)); assert(b.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) && b.readUInt32BE(16) === 64 && b.readUInt32BE(20) === 64 && b.length < 40000, f) } })
t("icons added beyond the store's own: each has its source and its app's licence on record", () => { const ids = new Set(JSON.parse(read("assets/icons/index.json"))), src = JSON.parse(read("assets/icon-sources.json")), keys = Object.keys(src)
  assert(keys.length > 300); for (const k of keys) { assert(ids.has(k), k); const v = src[k]; assert(["flathub", "arch-package", "repository"].includes(v.from) && typeof v.origin === "string" && v.origin.length > 1 && typeof v.license === "string" && v.license.length > 1, k) } })
t("no shipped file outside the code has a name that looks like an installer (the marketplace's scanner stops on one)", () => {
  const bad = []; for (const f of fs.readdirSync(path.join(dir, "assets"), { recursive: true })) if (/install|setup/i.test(path.basename(String(f)))) bad.push(f)
  same(bad, []); for (const f of ["snapshot-icons.py", "snapshot-icons-extra.py", "snapshot-previews.py", "snapshot-shots.py", "snapshot-plugin-icons.py"]) assert(read("tools/" + f).includes('ID_RE = re.compile(r"^(?!.*(?:install|setup))[a-z0-9]'), f) })
t("after an update: the version on disk is read from the plugin's own manifest, and a notice asks for one shell restart", () => {
  same([M.manifestVersion(read("manifest.json")), M.manifestVersion('{"version":"9.9.9"}'), M.manifestVersion('{"version":"<b>1.0.0</b>"}'), M.manifestVersion('{"version":7}'), M.manifestVersion("["), M.manifestVersion("x".repeat(9000)), M.manifestVersion(null)], [M.VERSION, "9.9.9", "", "", "", "", ""])
  same([M.restartNeeded(M.VERSION), M.restartNeeded("9.9.9"), M.restartNeeded(""), M.restartNeeded(null)], [false, true, false, false])
  assert(/path: Qt\.resolvedUrl\("manifest\.json"\)[^\n]*\n\s*printErrors: false\n\s*watchChanges: true\n\s*onFileChanged: reload\(\)\n\s*onLoaded: root\.diskVersion = Model\.manifestVersion\(text\(\)\)/.test(qml) && qml.includes('visible: root.front && root.group === "" && Model.restartNeeded(root.diskVersion)') && /omarchy restart shell/.test(read("README.md"))) })
t("right click: a small menu; turning the plugin off asks first, uses only Omarchy's own command with this plugin's fixed id, and says how to turn it on again", () => {
  same(M.PLUGIN_ID, JSON.parse(read("manifest.json")).id); const bw = read("BarWidget.qml"), panel = read("Panel.qml")
  assert(bw.includes('if (mouseButton === Qt.RightButton) root.openMenu()') && bw.includes('onLongPressed: root.openMenu()') && bw.includes('function turnOff() { Commons.Util.execArgv(["omarchy-plugin-disable", Model.PLUGIN_ID]) }'))
  same(panel.match(/host\.turnOff\(\)/g).length, 1); assert(panel.includes('if (!yes || !host) return\n    host.turnOff()\n    root.close()') && panel.includes('else if (id === "turnOff") { menuChoice = 0; menuAsk = true }'))
  assert(panel.includes('readonly property var menuRows: ["open", "menuMini", "turnOff"]') && panel.includes('model: root.showMenu && root.menuAsk ? ["cancel", "turnOffYes"] : []') && panel.includes('text: "omarchy plugin enable " + Model.PLUGIN_ID'))
  assert(!/setPluginEnabled|pluginRegistry|shell\.json|\brm\b/.test(bw + panel.replace(/\/\/.*$/mg, "")), "nothing but the command"); assert(/omarchy plugin disable kernlux\.omarchy-store[\s\S]*omarchy plugin enable kernlux\.omarchy-store/.test(read("README.md"))) })
t("icon plates: a dark icon on a see-through background gets a light plate on dark looks, a pale one a dark plate on the White look", () => {
  const raw = JSON.parse(read("assets/icon-tones.json")), ids = new Set(JSON.parse(read("assets/icons/index.json"))), tn = M.parseTones(read("assets/icon-tones.json"))
  for (const k of ["dark", "light"]) for (const i of raw[k]) assert(ids.has(i), i); assert(raw.dark.includes("rabbit-ears") && !raw.dark.some(i => raw.light.includes(i)))
  const re = { kind: "app", id: "rabbit-ears" }, pale = { kind: "app", id: raw.light[0] }
  same([M.iconPlate(tn, re, false), M.iconPlate(tn, re, true), M.iconPlate(tn, pale, true), M.iconPlate(tn, pale, false), M.iconPlate(tn, { kind: "theme", id: "rabbit-ears" }, false), M.iconPlate(tn, { kind: "app", id: "vlc" }, false), M.iconPlate({}, re, false)], ["light", "", "dark", "", "", "", ""])
  same(Object.keys(M.parseTones('{"dark":["ok-id","<b>","../x",7],"light":"no"}')), ["d:ok-id"]); same(M.parseTones("["), {}); same((qml.match(/plate: root\.entryPlate\(/g) || []).length, 4) })
t("no remote code fetched by the plugin: no git, nothing piped into a shell; the one update path is Update now = Omarchy's updater in a visible terminal, one fixed line that waits for Enter", () => {
  const all = ["BarWidget.qml", "Panel.qml", "MyThemes.qml", "Wall.qml", "Logo.qml", "Slab.qml", "BoundedFile.qml", "Discover.qml", "Shelf.qml", "Card.qml", "LogoTile.qml", "GetPill.qml", "Carousel.qml", "Model.js"].map(read).join("\n").replace(/^\s*\/\/.*$/mg, "")
  assert(all.includes('var UPDATE_HINT = "omarchy plugin update " + PLUGIN_ID') && read("Panel.qml").includes('+ "\\n" + Model.UPDATE_HINT'), "the update command is shown as text")
  const us = M.updateScript(); same(us, 'echo "Omarchy Store plugin: update"; echo; echo "This runs Omarchy\'s own updater for this plugin:"; echo "  omarchy plugin update kernlux.omarchy-store --yes"; echo "then, after one more Enter:"; echo "  omarchy restart shell"; echo; read -r -p "Press Enter to update, or Ctrl+C to leave. " _; echo; if omarchy plugin update kernlux.omarchy-store --yes; then echo; read -r -p "Press Enter to restart the bar, or Ctrl+C to do it later. " _; omarchy restart shell; else echo; echo "The update did not work. Nothing was restarted."; false; fi')
  assert(!/[$`|&<>]|sudo|curl|wget|\bgit\b|eval/.test(us) && us.indexOf("read -r -p") < us.indexOf("if omarchy plugin update") && us.lastIndexOf("read -r -p") < us.indexOf("omarchy restart shell;"), "fixed line: no variable, pipe or redirect; Enter before the update and before the restart")
  same(M.UPDATE_TERMINAL, "omarchy-launch-floating-terminal-with-presentation"); same((all.match(/updateScript\(\)/g) || []).length, 2); same((all.match(/UPDATE_TERMINAL/g) || []).length, 2)
  assert(read("BarWidget.qml").includes('function updatePlugin() { Commons.Util.execArgv([Model.UPDATE_TERMINAL, Model.updateScript()]) }') && (all.match(/updatePlugin\(\)/g) || []).length === 2 && read("Panel.qml").includes('onClicked: if (root.hostWidget) root.hostWidget.updatePlugin()'), "run only by a click on Update now")
  assert(!/omarchy-plugin-update|omarchy-plugin-add|plugin update|plugin add|\bgit\b|\.git\b|\bwget\b|\bpip\b|\bnpm\b|\beval\b|\| *(ba)?sh\b|bash <\(|source <\(/.test(all.replace('var UPDATE_HINT = "omarchy plugin update " + PLUGIN_ID', "")), "no updater, no git, nothing piped into a shell")
  same((all.match(/\bcurl\b/g) || []).length, (read("Model.js").replace(/^\s*\/\/.*$/mg, "").match(/\bcurl\b/g) || []).length); assert(!/\bcurl\b/.test(["BarWidget.qml", "Panel.qml", "MyThemes.qml"].map(read).join("").replace(/^\s*\/\/.*$/mg, "")))
  for (const f of fs.readdirSync(path.join(dir, "i18n"))) { const o = JSON.parse(read("i18n/" + f)); for (const k of ["selfRunning", "selfUpToDate", "selfUpdated", "selfNotGit", "selfFailed"]) assert(!(k in o), f + " " + k) }
  assert(read("Panel.qml").includes('text: root.tr("version").arg(Model.VERSION)') && /never updates itself on its own and never fetches code itself/.test(read("README.md"))) })
t("check for update: on a click only, one fixed https address, 4 KiB of data read as a version number and nothing else", () => {
  const sc = M.versionCheckScript(), panel = read("Panel.qml")
  same(M.VERSION_URL, "https://raw.githubusercontent.com/Kernlux/omarchy-store-plugin/main/manifest.json")
  assert(sc.startsWith('[ "$1" = "' + M.VERSION_URL + '" ] || exit 2; curl --proto =https --proto-redir =https --tlsv1.2 --max-redirs 0 --max-filesize 4096 --max-time 15 -fs -- "$1" | head -c 4096') && !/-o |>|mktemp|mv |sh -c|eval/.test(sc))
  assert(panel.includes('active: root.opened && root.checkState === "running"') && panel.includes('command: ["bash", "-c", Model.versionCheckScript(), "omarchy-store", Model.VERSION_URL]')); same(panel.match(/checkState = "running"/g).length, 1); same(panel.match(/root\.checkUpdate\(\)/g).length, 1)
  same([M.versionAnswer('{"version":"1.9.0"}', "1.8.3"), M.versionAnswer('{"version":"1.10.0"}', "1.9.9"), M.versionAnswer('{"version":"1.8.3"}', "1.8.3"), M.versionAnswer('{"version":"1.8.2"}', "1.8.3"), M.versionAnswer('{"version":"9.9.9; rm -rf ~"}', "1.8.3"), M.versionAnswer("<html>", "1.8.3"), M.versionAnswer('{"version":"2.0.0"}', "x"), M.versionAnswer("x".repeat(9000), "1.8.3")], ["newer", "newer", "same", "same", "", "", "", ""]) })
t("developer link: a click on the developer's name lists everything by them, by the store's own rule", () => {
  same(["Kernlux Development Labs", "  The VLC.team!! ", "Jörg Müller", "", "---", null].map(M.devSlug), ["kernlux-development-labs", "the-vlc-team", "j-rg-m-ller", "unknown", "unknown", "unknown"])
  same([M.devQuery("Kernlux Development Labs"), M.devQuery(""), M.devQuery("x".repeat(90)).length, M.ownerOf("VideoLAN/vlc"), M.ownerOf("novalue"), M.ownerOf(7)], ["by:Kernlux Development Labs", "", 63, "videolan", "", ""])
  const c = M.parseCatalog(read("assets/catalog.json")), ours = M.byDeveloper(c.items, "Kernlux Development Labs", 400), viaSearch = M.search(c.items, "by:Kernlux Development Labs", 400)
  assert(ours.length >= 2 && ours.every((e) => e.dev === "kernlux-development-labs") && ours.some((e) => e.id === "rabbit-ears") && ours.some((e) => e.id === "omarchy-store")); same(viaSearch.map((e) => e.id), ours.map((e) => e.id))
  const mk = (kind, id, dev, own, pop) => ({ kind, id, name: id, nameLow: id, dev, own, pop })
  const l = [mk("app", "a1", "x", "acme", 1), mk("app", "a2", "acme", "", 5), mk("app", "a3", "acme", "", 9), mk("theme", "t1", "", "acme", 0), mk("theme", "t2", "other", "acme", 0), mk("plugin", "p1", "acme", "", 0)]
  same(M.byDeveloper(l, "ACME", 400).map((e) => e.id), ["a3", "a2", "t1", "p1"]); same(M.byDeveloper([l[0], l[3]], "Acme", 400).map((e) => e.id), ["a1", "t1"]); same(M.byDeveloper(l, "", 400), []); same(M.byDeveloper(null, "x", 400), [])
  assert(qml.includes('onClicked: if (root.entry) root.openDeveloper(root.entry.by)') && qml.includes('filterInput.text = q') && M.VERSION === JSON.parse(read("manifest.json")).version) })
t("plugin icons: our own plugins show the store's icon, every shipped file is listed, nothing else is in the folder", () => {
  const ids = JSON.parse(read("assets/plugin-icons/index.json")), files = fs.readdirSync(path.join(dir, "assets/plugin-icons")).filter((f) => f !== "index.json").sort()
  same(files, ids.map((i) => i + ".png").sort()); assert(ids.includes("omarchy-store") && ids.includes("omarchy-store-screensaver"))
  const ix = M.parseIconIndex(read("assets/plugin-icons/index.json"))
  same([M.pluginIconFile(ix, { kind: "plugin", id: "omarchy-store" }), M.pluginIconFile(ix, { kind: "app", id: "omarchy-store" }), M.pluginIconFile(ix, { kind: "plugin", id: "nope" }), M.pluginIconFile(ix, { kind: "plugin", id: "../x" }), M.pluginIconFile({}, { kind: "plugin", id: "omarchy-store" })], ["assets/plugin-icons/omarchy-store.png", "", "", "", ""])
  assert(qml.includes('Model.iconFile(icons, e) || Model.pluginIconFile(pluginIcons, e) || Model.previewFile(previews, e)')) })
t("this plugin's own page in the plugin list shows the version that is running, not the one in the shipped list", () => {
  const me = M.parsePlugins(read("assets/plugins.json")).items.find((e) => e.id === "omarchy-store"); assert(me && me.version === M.VERSION, me && me.version) })
t("screensavers: listed read-only, chosen only through Omarchy's own switches, ids checked twice", () => {
  const cp = require("child_process"), os = require("os"), widget = read("BarWidget.qml")
  const ids = M.parseIconIndex(read("assets/screensaver-ids.json")); assert(ids["i:omarchy-store-screensaver"] === true && ids["i:omarchy"] !== true)
  const list = M.saversScript(), pick = M.saverScript()
  assert(!/\b(rm|mv|cp|touch|tee|curl|wget|sudo|eval|source)\b|>>|[^2]>[^/&]/.test(list.replace(/>\/dev\/null/g, "")), "the listing writes nothing")
  same(pick.match(/\bomarchy-[a-z-]+/g).sort(), ["omarchy-plugin-disable", "omarchy-plugin-enable", "omarchy-toggle-screensaver"]); assert(!/\b(rm|mv|cp|touch|tee|curl|wget|sudo|eval|git)\b/.test(pick))
  const hex = (t) => Buffer.from(t, "utf8").toString("hex"), head = "89504e470d0a1a0a0000000d49484452" + "00000320" + "00000258" + "0806000000" + "000000"
  const j = JSON.stringify([{ id: "omarchy.idle", name: "Idle", kinds: ["service"], enabled: true, firstParty: true }, { id: "omarchy-store-screensaver", name: "<b>Saver</b>", kinds: ["service", "panel"], enabled: true, firstParty: false },
    { id: "kernlux.omarchy-store", name: "Not a screensaver", kinds: ["bar-widget"], enabled: true, firstParty: false }, { id: "brianirish.screensaver", name: "No folder here", kinds: ["service"], enabled: true, firstParty: false }, { id: "../x", name: "bad" }])
  const text = ["o\t1\t1", "x\t" + hex("AB\u001b[31m\n<i>\u202e</i>\n"), "p\tomarchy-store-screensaver\t/home/u/.config/omarchy/plugins/omarchy-store-screensaver/assets/preview.png\t" + head, "p\tkernlux.omarchy-store\t\t", "j\t" + j].join("\n")
  const s = M.parseSavers(text, ids)
  same([s.known, s.own, s.off, s.list.length, s.list[0].id, s.list[0].name, s.list[0].on, s.list[0].panel, s.list[0].path.endsWith("/assets/preview.png")], [true, true, true, 1, "omarchy-store-screensaver", "<b>Saver</b>", true, true, true])
  same(s.art, "AB [31m\n<i> </i>"); same(M.hexText("zz"), ""); same(M.hexText("ff41"), " A")
  const evil = M.parseSavers(text.replace("/home/u/.config/omarchy/plugins/omarchy-store-screensaver/assets/preview.png", "/etc/../home/u/.config/omarchy/plugins/omarchy-store-screensaver/assets/preview.png"), ids); same(evil.list[0].path, "")
  same(M.parseSavers(text.replace(head, "00".repeat(32)), ids).list[0].path, ""); same(M.parseSavers("", ids).known, false); same(M.parseSavers(text, null).list.length, 0)
  same(M.saverList(s, "").map((x) => [x.id, x.on]), [["omarchy", false], ["omarchy-store-screensaver", true]]); same(M.saverList(s, "omarchy").map((x) => x.on), [true, false])
  same([M.saverArgs(s, "omarchy"), M.saverArgs(s, "omarchy-store-screensaver"), M.saverArgs(s, "kernlux.omarchy-store"), M.saverArgs(s, "-x"), M.saverArgs(null, "omarchy"), M.saverId("omarchy"), M.saverId("a/b"), M.saverId("a.b")], [["omarchy", "omarchy-store-screensaver"], ["omarchy-store-screensaver"], null, null, null, "", "", "a.b"])
  const H = fs.mkdtempSync(path.join(os.tmpdir(), "sv-")), flag = H + "/.local/state/omarchy/toggles/screensaver-off"
  fs.mkdirSync(H + "/bin"); fs.mkdirSync(path.dirname(flag), { recursive: true })
  for (const n of ["omarchy-plugin-disable", "omarchy-plugin-enable", "omarchy-toggle-screensaver"]) { fs.writeFileSync(H + "/bin/" + n, '#!/bin/bash\necho "' + n + ' $*" >> "$HOME/log"\n' + (n === "omarchy-toggle-screensaver" ? 'f="$HOME/.local/state/omarchy/toggles/screensaver-off"; if [ -e "$f" ]; then rm "$f"; else touch "$f"; fi\n' : "")); fs.chmodSync(H + "/bin/" + n, 0o755) }
  const run = (...a) => { fs.rmSync(H + "/log", { force: true }); const r = cp.spawnSync("bash", ["-c", pick, "omarchy-store", ...a], { env: { HOME: H, PATH: H + "/bin:/usr/bin" } }); return [r.status, fs.existsSync(H + "/log") ? fs.readFileSync(H + "/log", "utf8").trim().split("\n").join("|") : "", fs.existsSync(flag)] }
  try {
    same(run("omarchy", "a.b"), [0, "omarchy-plugin-disable a.b", false])                       // already on: the toggle is not pressed
    fs.writeFileSync(flag, ""); same(run("omarchy"), [0, "omarchy-toggle-screensaver", false])    // off: pressed once
    same(run("x.saver", "y.saver", "x.saver"), [0, "omarchy-plugin-disable y.saver|omarchy-plugin-enable x.saver", false])
    for (const bad of [["../x"], ["ok", "-rf"], [""], ["a", "omarchy"], ["A"], ["a b"], ["a;id"]]) same(run(...bad), [1, "", false])
  } finally { fs.rmSync(H, { recursive: true, force: true }) }
  assert(/function useSaver\(args\) \{\s*if \(Array\.isArray\(args\) && args\.length > 0 && args\.length <= 41\) Commons\.Util\.execArgv\(\["bash", "-c", Model\.saverScript\(\), "omarchy-store"\]\.concat\(args\)\)/.test(widget))
  assert(widget.includes('function previewSaver() { Commons.Util.execArgv(["omarchy-launch-screensaver", "force"]) }') && widget.includes('Commons.Util.execArgv(["omarchy-shell", "shell", "summon", plugin])')) })
t("my themes: cards to move through sideways and the list both stay, only the middle card can be chosen", () => {
  const reel = read("Carousel.qml"), mine = read("MyThemes.qml")
  assert(/orientation: ListView\.Horizontal/.test(reel) && /snapMode: ListView\.SnapOneItem/.test(reel) && /highlightRangeMode: ListView\.StrictlyEnforceRange/.test(reel) && /WheelHandler \{/.test(reel))
  same(reel.match(/if \(!card\.mid\) \{ strip\.currentIndex = card\.index; return \}/g).length, 2); assert(!/Process|execArgv|bar\.run|Timer \{|XMLHttpRequest/.test(reel))
  same((reel.match(/\bText \{/g) || []).length, (reel.match(/textFormat: Text\.PlainText/g) || []).length)
  assert(/id: themeReel/.test(mine) && /id: saverReel/.test(mine) && /id: cards\s*visible: !mine\.onSavers && !mine\.asCards/.test(mine) && /if \(id === "pick" \|\| t\.current\) mine\.store\.openMineTheme\(key\)/.test(mine))
  same([M.viewPref("list"), M.viewPref("cards"), M.viewPref(""), M.viewPref("x"), M.viewPref(3)], ["list", "", "", null, null]) })
t("the panel's size: dragged with the grip, kept within bounds, saved only as two checked numbers", () => {
  same([M.sizePref("620x180"), M.sizePref(""), M.sizePref("379x0"), M.sizePref("1601x0"), M.sizePref("620x1401"), M.sizePref("620x-901"), M.sizePref("620x-900"), M.sizePref("<b>"), M.sizePref("620x1;id"), M.sizePref(620)], ["620x180", "", null, null, null, null, "620x-900", null, null, null])
  same([M.parseSize("620x180"), M.parseSize("x"), M.clampSize(99999, -99999), M.clampSize(500.4, 20.6)], [{ w: 620, h: 180 }, { w: 0, h: 0 }, "1600x-900", "500x21"])
  same([M.widthForRight(900, 700, 10), M.widthForRight(900, 300, 10), M.widthForRight(600, 300, 10)], [400, 890, 590])   // centred under the button; at the screen's margin it grows away from it
  assert(/contentWidth: panel\.fittedContentWidth\(root\.showMenu \? Style\.space\(350\) : root\.wideW > 0 \? root\.wideW : Style\.space\(464\)\)/.test(qml), "the shell still caps the width to the screen")
  assert(/id: gripArea/.test(qml) && /onReleased: root\.sizeEnd\(\)/.test(qml) && /onDoubleClicked: root\.sizeReset\(\)/.test(qml) && /hostWidget\.save\("size", s === "464x0" \? "" : s\)/.test(qml))
  same((qml.match(/hostWidget\.save\("size"/g) || []).length, 2) })
t("letter for an entry without an icon", () => same(["btop", " zed", "", null, "<b>", "émile"].map(M.initial), ["B", "Z", "?", "?", "<", "É"]))
t("web addresses: the store, and the store's own community pages; nothing else", () => same([...new Set(code.match(/https?:\/\/[^\s"';]+/g))].sort(), ["https://discord.gg/zC5P7VtcZH", "https://omarchystore.com/", "https://omarchystore.com/about/", "https://omarchystore.com/catalog.json", "https://omarchystore.com/contact/", "https://omarchystore.com/developers/", "https://omarchystore.com/get-desktop/", "https://omarchystore.com/legal/", "https://omarchystore.com/submit/", "https://raw.githubusercontent.com/Kernlux/omarchy-store-plugin/main/manifest.json", "https://t.me/omarchystore", "https://www.tiktok.com/@omarchy.store", "https://www.youtube.com/@OmarchyStore", "https://x.com/omarchystore"]))
t("links: only the fixed list", () => { same(["submit", "discord", "nope", "__proto__", "constructor", "", null, "https://evil.example/"].map(M.linkUrl), ["https://omarchystore.com/submit/", "https://discord.gg/zC5P7VtcZH", "", "", "", "", "", ""])
  for (const m of qml.matchAll(/model: root\.showSettings \? (\[[^\n]*\]) : \[\]/g)) if (/submit|discord/.test(m[1])) for (const e of JSON.parse(m[1])) assert(M.linkUrl(Array.isArray(e) ? e[0] : e) !== "", String(e)) })
t("commands run only through Model.command", () => { same([...qml.matchAll(/bar\.run\(([^)]*)\)/g)].map((m) => m[1]), ["command"])
  assert(/var command = Model\.command\(view\)/.test(qml)) })
t("a store page opens as one argument to xdg-open, address from Model.pageUrl", () => { same([...qml.matchAll(/execArgv\((\[[^\]]*\])\)/g)].map((m) => m[1]).sort(), ['["bash", "-c", Model.handOffScript(), "omarchy-store", id, url, what]', '["bash", "-c", Model.openInAppScript(), "omarchy-store", path, url]', '["bash", "-c", Model.removeThemeScript(), "omarchy-store", gone]', '["bash", "-c", Model.useThemeScript(), "omarchy-store", use.name, use.kind, use.file]', '["omarchy-launch-screensaver", "force"]', '["omarchy-plugin-disable", Model.PLUGIN_ID]', '["omarchy-restart-shell"]', '["omarchy-shell", "shell", "summon", plugin]', '["omarchy-theme-set", theme]', '["xdg-open", link]', '["xdg-open", url]', '[Model.UPDATE_TERMINAL, Model.updateScript()]']); assert(/var link = Model\.linkUrl\(id\)/.test(qml))
  assert(/var url = Model\.pageUrl\(kind, id\)/.test(qml)) })
t("the catalog is read only while the menu is open: the app's, then the refreshed one, then the shipped copy", () => {
  assert(/Loader \{\s*active: root\.opened && root\.stage !== "shipped"\s*sourceComponent: Component \{\s*Item \{\s*Repeater \{\s*model: \[root\.stage \+ "#" \+ root\.reads\]/.test(qml))
  assert(/Loader \{\s*active: root\.opened && root\.stage === "shipped"\s*sourceComponent: Component \{\s*FileView \{\s*path: root\.shippedCatalogPath/.test(qml))
  assert(/readonly property string ownCatalogPath: cacheHome \+ "\/omarchy-store-plugin\/catalog\.json"/.test(qml) && /readonly property string appCatalogPath: cacheHome \+ "\/omarchy-store\/catalog\.json"/.test(qml)) })
t("no number on the bar button", () => assert(!/labelText/.test(read("BarWidget.qml"))))
t("the app is looked for in three fixed places, and nothing of it is read", () => { assert.strictEqual(M.appInstalledScript(), 'for a in "$HOME/.local/bin/omarchy-store-desktop" /usr/bin/omarchy-store-desktop /usr/local/bin/omarchy-store-desktop; do [ -f "$a" ] && [ -x "$a" ] && exit 0; done; exit 1')
  assert(/Process \{\s*id: appInstalledProcess\s*command: \["bash", "-c", Model\.appInstalledScript\(\)\]\s*running: true\s*onExited: function\(exitCode\) \{ root\.appInstalled = exitCode === 0; root\.appChecked = true \}/.test(qml)) })
t("files that are not the plugin's own are read with a size limit applied before they enter the shell", () => {
  // every FileView left reads a file shipped inside the plugin, or only watches (pacman's log, never read)
  const views = [...qml.matchAll(/FileView \{\s*path: ([^\n]+)/g)].map((m) => m[1])
  assert(views.length >= 6); for (const v of views) assert(/^Qt\.resolvedUrl\(|^root\.shippedCatalogPath$|^"\/var\/log\/pacman\.log"$/.test(v), v)
  assert(/readonly property string shippedCatalogPath: Qt\.resolvedUrl\("assets\/catalog\.json"\)/.test(qml))
  same([...qml.matchAll(/BoundedFile \{\s*path: ([^\n]+)\s*kind: "(\w+)"/g)].map((m) => m[2] + " " + m[1]).sort(), ['api apiProbe.modelData', 'catalog catalogProbe.modelData.charAt(0) === "a" ? root.appCatalogPath : root.ownCatalogPath', 'language (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/language"', 'packages baseProbe.modelData'])
  same(["catalog", "api", "packages", "language", "", "x", "__proto__", "constructor", null, 7].map(M.readLimit), [8388608, 2048, 262144, 64, 0, 0, 0, 0, 0, 0])
  assert(/command: \["bash", "-c", Model\.boundedReadScript\(\), "omarchy-store", file\.path, String\(Model\.readLimit\(file\.kind\) \+ 1\)\]/.test(qml) && /text\.length > 0 && text\.length <= Model\.readLimit\(file\.kind\)\) file\.loaded\(text\)\s*else file\.failed\(\)/.test(qml))
  // the command itself, run for real: a small file passes whole, an oversized or odd one passes nothing
  const cp = require("child_process"), os = require("os"), tmp = fs.mkdtempSync(path.join(os.tmpdir(), "bounded-")), run = (f, n) => cp.spawnSync("bash", ["-c", M.boundedReadScript(), "omarchy-store", f, String(n)], { encoding: "utf8", maxBuffer: 1 << 26 })
  try {
    const small = path.join(tmp, "small"), exact = path.join(tmp, "exact"), big = path.join(tmp, "big"), link = path.join(tmp, "link"), odd = path.join(tmp, "-n odd name")
    fs.writeFileSync(small, "hello\n"); fs.writeFileSync(exact, "x".repeat(100)); fs.writeFileSync(big, "x".repeat(101)); fs.symlinkSync("/dev/zero", link); fs.writeFileSync(odd, "ok")
    same([run(small, 101).stdout, run(small, 101).status], ["hello\n", 0]); same([run(exact, 101).stdout.length, run(exact, 101).status], [100, 0])
    same([run(big, 101).stdout, run(big, 101).status], ["", 4]); same([run(link, 101).stdout, run(link, 101).status], ["", 3]); same([run("/dev/zero", 101).stdout, run(tmp, 101).stdout, run(path.join(tmp, "none"), 101).stdout], ["", "", ""])
    same([run(odd, 101).stdout, run(small, "9; id").stdout, run(small, "").stdout, run(small, "-1").stdout], ["ok", "", "", ""])
    const huge = path.join(tmp, "huge"), fd = fs.openSync(huge, "w"); fs.ftruncateSync(fd, 3 * 1024 * 1024 * 1024); fs.closeSync(fd)   // 3 GiB sparse
    const r = run(huge, M.readLimit("catalog") + 1); same([r.stdout.length, r.status], [0, 4])
  } finally { fs.rmSync(tmp, { recursive: true, force: true }) }
  // a cache that cannot be read within the limit falls back to the shipped catalog
  assert(/onFailed: root\.applyCatalog\(""\)/.test(qml) && qml.includes('if (!Model.fresh(r)) { Qt.callLater(function() { if (root.opened && root.stage === "own") root.stage = "shipped" }); return }'))
  assert(M.parseCatalog("x".repeat(M.readLimit("catalog") + 1)).valid === false) })
t("settings: checked values only, saved through the shell in one place", () => { same([...qml.matchAll(/updateEntryInline\(([^)]*)\)/g)].map((m) => m[1]), ["root.moduleName, entry"])
  assert(qml.includes('var checked = key === "look" ? Model.look(value) : key === "glass" ? Model.glassMode(value) : key === "wear" ? Model.wearPref(value) : key === "lang" ? Model.lang(value) : key === "sort" ? Model.sortMode(value) : key === "favs" ? Model.favsPref(value) : key === "recent" ? Model.recentPref(value) : key === "mview" ? Model.viewPref(value) : key === "size" ? Model.sizePref(value) : key === "layout" ? Model.layoutPref(value) : key === "mini" ? Model.miniPref(value) : null'))
  same(["dark", "white", "glass", "", null, "<b>", 7].map(M.glassMode), ["dark", "white", "glass", "glass", "glass", "glass", "glass"]); const w = "nord|#2e3440|#d8dee9|#81a1c1"; same([w, "", "nord", "nord|#2e3440|#d8dee9", "../x|#2e3440|#d8dee9|#81a1c1", "nord|red|#d8dee9|#81a1c1", w + "|x", null, 7].map(M.wearPref), [w, "", "", "", "", "", "", "", ""])
  same(M.parseWear(w), { id: "nord", background: "#2e3440", foreground: "#d8dee9", accent: "#81a1c1" }); assert.strictEqual(M.parseWear("x"), null) })
t("wear: any catalog theme with colours; text colour from the ninth, else chosen to read", () => {
  const nine = { kind: "theme", id: "t9", colors: ["#101010", "#ff0000", "#1", "#2", "#3", "#4", "#5", "#6", "#eeeeee"].map((c) => c.length === 7 ? c : "#000000") }
  same([M.wearOf(nine), M.wearOf({ kind: "theme", id: "t3", colors: ["#fafafa", "#0000ff", "#00ff00"] }), M.wearOf({ kind: "theme", id: "t1", colors: ["#fafafa"] }), M.wearOf({ kind: "app", id: "a", colors: ["#000000", "#ffffff"] }), M.wearOf({ kind: "theme", id: "../x", colors: ["#000000", "#ffffff"] }), M.wearOf({ kind: "theme", id: "bad", colors: ["red", "#ffffff"] }), M.wearOf(null)],
       ["t9|#101010|#eeeeee|#ff0000", "t3|#fafafa|#fafafa|#0000ff", "", "", "", "", ""])
  const c3 = M.palette("terminal", "", M.parseWear("t3|#fafafa|#fafafa|#0000ff")); assert(c3.light && M.contrast(c3.fg, c3.bg1) >= 4.5)
  let n = 0; for (const it of M.parseCatalog(read("assets/catalog.json")).items) { const s = M.wearOf(it); if (s === "") continue; n++; const c = M.palette("terminal", "", M.parseWear(s)); assert(c && M.contrast(c.fg, c.bg1) >= 4.5 && M.contrast(c.accent, c.bg1) >= 2.2, it.id) }
  assert(n > 400, "wearable themes: " + n) })
t("colours: the store's three Glass shades, and a worn theme that always reads", () => {
  same([M.palette("glass", "glass").accent, M.palette("glass", "dark").bg1, M.palette("glass", "white").fg, M.palette("glass", "white").light, M.palette("glass", "nope").bg0], ["#4CC2FF", "#1c1c1e", "#1d1d1f", true, "#241d4a"])
  assert.strictEqual(M.palette("terminal", "white", null), null); assert.strictEqual(M.palette("terminal", "glass", { background: "red" }), null)
  const bad = M.palette("terminal", "", { background: "#101010", foreground: "#111111", accent: "#121212" }); assert(M.contrast(bad.fg, bad.bg1) >= 4.5 && M.contrast(bad.accent, bad.bg1) >= 2.2 && bad.light === false)
  const lightT = M.palette("terminal", "", { background: "#FFFCF0", foreground: "<b>", accent: "" }); same([lightT.fg, lightT.light, lightT.accent], ["#101318", true, "#7aa2f7"].map((v, i) => i === 2 ? lightT.accent : v)); assert(M.contrast(lightT.accent, "#FFFCF0") >= 2.2)
  same([M.ink("#4CC2FF"), M.ink("#0071e3"), M.ink("#ff4cc2ff"), M.ink("nope")], ["#0b0a16", "#ffffff", "#0b0a16", "#ffffff"]) })
t("version: shown from Model.VERSION, equal to the manifest", () => { assert.strictEqual(M.VERSION, JSON.parse(read("manifest.json")).version); assert(/root\.tr\("version"\)\.arg\(Model\.VERSION\)/.test(qml)) })
t("language choice: only the listed codes; file path from a checked code", () => { same(["es", "en", "ja", "", "xx", "../x", "es/../x", null, 7, "ES"].map(M.lang), ["es", "en", "ja", "", "", "", "", "", "", ""])
  same(M.LANGUAGE_NAMES.map((l) => l[0]).sort(), fs.readdirSync(path.join(dir, "i18n")).map((f) => f.replace(".json", "")).sort()); assert(qml.includes('path: Qt.resolvedUrl("i18n/" + root.language + ".json")') && qml.includes('readonly property string language: lang !== "" ? lang : systemLang')) })
t("chosen-language words: plain text, plural forms, odd input ignored", () => { const w = M.parseStrings(JSON.stringify({ open: "<b>Abrir</b>", pending: { one: "%1 uno", other: "%1 otros", bogus: "x" }, "bad key": "x", n: 7, arr: [] }))
  same([M.word(w, "open"), M.word(w, "pending"), M.word(w, "missing"), M.wordFor(w, "es", "pending", 1), M.wordFor(w, "es", "pending", 5), M.wordFor(w, "es", "open", 2)], ["<b>Abrir</b>", "%1 otros", "", "%1 uno", "%1 otros", "<b>Abrir</b>"])
  same(Object.keys(w).sort(), ["s:open", "s:pending"]); for (const bad of ["", "[]", "nope", null]) same(M.parseStrings(bad), {})
  same([1, 2, 5, 11, 21, 22, 25, 111].map((n) => M.pluralForm("ru", n)), ["one", "few", "many", "many", "one", "few", "many", "many"]); same([0, 1, 2].map((n) => M.pluralForm("fr", n)), ["one", "one", "other"]); same(M.pluralForm("ja", 1), "other")
  for (const f of fs.readdirSync(path.join(dir, "i18n"))) { const s = M.parseStrings(read("i18n/" + f)), c = f.replace(".json", ""); for (const n of [1, 2, 5, 21]) assert(M.wordFor(s, c, "pending", n).includes("%1"), f + n) } })
t("works on older Omarchy shells: no types that only newer shells have", () => assert(!/\b(Commons\.Translations|Commons\.I18n|I18n\.|FilterInput|WatchedFile|Style\.bar\.iconSize)\b/.test(code)))
t("system language: from the shell's file, then $LANG, else English", () => same([["fr\n", ""], ["", "de_DE.UTF-8"], ["xx", "ja_JP"], ["", ""], [null, undefined], ["../x", "C"], ["pt-BR", "en_US.UTF-8"]].map((a) => M.systemLanguage(a[0], a[1])), ["fr", "de", "ja", "en", "en", "en", "en"]))
t("numbers are plain digits", () => same([0, 7, 7586, -3, 2.9, NaN, "5", null].map(M.num), ["0", "7", "7586", "0", "2", "0", "0", "0"]))
t("nothing runs after the panel closes inside a click handler (the clicked item is gone by then)", () => { assert(!/root\.close\(\)\s*;\s*\S/.test(qml)); same(qml.match(/onClicked: root\.openLink\([^\n]+/g), ['onClicked: root.openLink("desktop")', "onClicked: root.openLink(morePill.modelData)", "onClicked: root.openLink(socialPill.modelData[0])"]) })
t("new apps: the 30 days before the catalog was made, newest first, bulk imports and bad dates left out", () => {
  const mk = (apps, g) => M.parseCatalog(JSON.stringify({ generated_at: g, categories: [{ id: "x", name: "X" }, { id: "new", name: "Fake" }], apps }))
  const A = (id, added, extra) => Object.assign({ id, name: id, category: "x", added }, extra || {})
  const c = mk([A("old", "2026-10-01"), A("b", "2026-12-01"), A("a", "2026-12-10"), A("bulk", "2026-12-09", { added_bulk: true }), A("bad", "<b>12</b>"), A("none"), A("edge", "2026-11-13"), A("gone", "2026-12-11", { archived: true })], "2026-12-13T06:01:03+00:00")
  same(c.fresh.map((i) => i.id), ["a", "b", "edge"]); same(c.sections.map((x) => x.id + ":" + x.count), ["new:3", "x:7"]); same(M.sectionItems(c, "new").map((i) => i.id), ["a", "b", "edge"])
  same(mk([A("a", "2026-12-10")], "nonsense").fresh, []); same(mk([A("a", "2026-12-10")], "nonsense").sections.map((x) => x.id), ["x"])
  const real = M.assemble(M.parseCatalog(read("assets/catalog.json")), M.parsePlugins(read("assets/plugins.json")), null)
  assert(real.fresh.length > 20 && real.sections[1].id === "new" && real.sections[1].count === real.fresh.length, "shipped new apps: " + real.fresh.length); assert(real.sections.length % 2 === 0, "front page tiles: " + real.sections.length) })
t("information: source, package, size and date are checked; odd values become unknown", () => {
  const mk = (extra) => M.parseCatalog(JSON.stringify({ categories: [{ id: "x", name: "X" }], apps: [Object.assign({ id: "a", name: "A", category: "x" }, extra)] })).items[0]
  const ok = mk({ install: { method: "pacman", packages: ["btop"] }, package: { name: "btop", repo: "extra", size: 1788991, updated: "2026-10-26T07:51:14+00:00" } })
  same([ok.method, ok.repo, ok.pkg, ok.size, ok.updated, M.official(ok)], ["pacman", "extra", "btop", "1.8 MB", "2026-10-26", true])
  const bad = mk({ install: { method: ["curl", "sh"].join(" | "), command: "rm -rf ~" }, package: { name: "$(id)", repo: "<b>x</b>", size: "9", updated: "yesterday" } })
  same([bad.method, bad.repo, bad.pkg, bad.size, bad.updated, M.official(bad)], ["", "", "", "", "", false])
  same([mk({}).method, mk({ install: "x", package: 7 }).size, M.official(mk({ install: { method: "pacman" }, package: { repo: "omarchy" } })), M.official(mk({ install: { method: "aur" }, package: { repo: "extra" } })), M.official(null)], ["", "", false, false, false])
  same([0, -1, 999, 1788991, 618434981, 3.2e9, 1e13, NaN, "5"].map(M.size), ["", "", "1 kB", "1.8 MB", "618.4 MB", "3.2 GB", "", "", ""])
  const real = M.parseCatalog(read("assets/catalog.json")).items.filter((i) => i.kind === "app"); assert(real.filter((i) => i.method !== "").length > real.length * 0.95 && real.filter((i) => i.size !== "").length > 1000)
  assert(!/command/.test(read("Model.js").match(/function origin[\s\S]*?\n}\n/)[0]), "the catalog's install command is never read") })
t("new apps: narrowed by category and by day; odd dates never become a day", () => {
  const L = [{ cat: "x", tag: "X", added: "2026-12-13" }, { cat: "y", tag: "Y", added: "2026-12-13" }, { cat: "y", tag: "Y", added: "2026-12-10" }, { cat: "y", tag: "Y", added: "<b>" }]
  same(M.freshCats(L).map((c) => c.id + c.name + c.count), ["yY3", "xX1"]); same(M.freshDays(L, "").map((x) => x.day + ":" + x.count), ["2026-12-13:2", "2026-12-10:1"]); same(M.freshDays(L, "x").map((x) => x.day + ":" + x.count), ["2026-12-13:1"])
  same([M.freshFilter(L, "", "").length, M.freshFilter(L, "y", "").length, M.freshFilter(L, "y", "2026-12-13").length, M.freshFilter(L, "x", "2026-12-10").length, M.freshFilter(null, "", "").length, M.freshCats(null).length, M.freshDays(7, "").length], [4, 3, 1, 0, 0, 0, 0])
  same([M.dayParts("2026-12-13"), M.dayParts("2026-13-01"), M.dayParts("x"), M.dayParts(null)], [{ year: 2026, month: 12, day: 13 }, null, null, null])
  const real = M.parseCatalog(read("assets/catalog.json")).fresh; assert(real.every((i) => M.dayParts(i.added)) && M.freshDays(real, "").length > 5 && M.freshCats(real).length > 5)
  assert(M.parseCatalog(read("assets/catalog.json")).items.filter((i) => i.added !== "").length === real.length) })
t("licence names are shown plainly", () => same(["MIT", "LicenseRef-proprietary=https://obsidian.md/eula", "LicenseRef-custom", "<b>x</b>", 7, "A".repeat(90)].map(M.licence), ["MIT", "proprietary", "custom", "<b>x</b>", "", "A".repeat(40)]))
t("install, update, remove: only handed to the desktop app, only when it says so, never run here", () => {
  same(M.parseApi('{"version":1,"actions":["open","install","update","remove","rm -rf","__proto__"]}'), { open: true, install: true, update: true, remove: true, removeCheck: "" })
  for (const bad of ["", "x", "[]", '{"version":2,"actions":["install"]}', '{"version":1,"actions":"install"}', '{"version":1}', " ".repeat(3000), null, 7]) same(M.parseApi(bad), { open: false, install: false, update: false, remove: false, removeCheck: "" })
  const inst = M.parseInstalled("btop\nobsidian\n$(id)\n<b>x</b>\n"); same([inst.known, Object.keys(inst.has).sort()], [true, ["p:btop", "p:obsidian"]]); same(M.parseInstalled("").known, false)
  const api = M.parseApi('{"version":1,"actions":["install","update","remove"]}'), e = (pkgs, kind) => ({ kind: kind || "app", id: "a", pkgs })
  same([M.isInstalled(inst, e(["btop"])), M.isInstalled(inst, e(["btop", "zz"])), M.isInstalled(inst, e([])), M.isInstalled(inst, e(["btop"], "theme")), M.isInstalled(M.parseInstalled(""), e(["btop"])), M.isInstalled(null, null)], ["yes", "no", "", "", "", ""])
  const sys = M.parseBase(Array.from({ length: 30 }, (_, i) => "sys" + i).join("\n") + "\nobsidian\n# a comment\n$(id)\n"), ok = (pkgs, o) => Object.assign({ kind: "app", id: "a", pkgs, method: "pacman", repo: "extra" }, o || {})
  same(M.handOffs(api, inst, [], e(["zz"]), sys), ["install"]); same(M.handOffs(api, inst, [{ name: "btop" }], ok(["btop"]), sys), ["update", "remove"]); same(M.handOffs(api, inst, [], ok(["btop"]), sys), ["remove"])
  // system apps: never Remove. No readable Omarchy list: no Remove for anything.
  same(M.handOffs(api, inst, [{ name: "obsidian" }], ok(["obsidian"]), sys), ["update"]); same(M.handOffs(api, inst, [], ok(["btop"], { repo: "omarchy" }), sys), []); same(M.handOffs(api, inst, [], ok(["btop"], { id: "omarchy-x" }), sys), [])
  same(M.handOffs(api, inst, [], ok(["btop"], { method: "omarchy" }), sys), []); same(M.handOffs(api, inst, [], ok(["btop"])), []); same(M.handOffs(api, inst, [], ok(["btop"]), M.parseBase("")), []); same(M.handOffs(api, inst, [], ok(["btop"]), M.parseBase("btop2\nx")), [])
  same(M.handOffs(api, inst, [], ok(["btop"]), M.addBase(M.parseBase(""), Array.from({ length: 30 }, (_, i) => "s" + i).join("\n"), false)), []); same(M.handOffs(api, inst, [], ok(["btop"]), M.addBase(sys, "btop\n", false)), [])
  same(M.baseFiles("/usr/share/omarchy")[0], "/usr/share/omarchy/install/omarchy-base.packages"); same([M.baseFiles("/x/../etc")[0], M.baseFiles("$(id)")[0], M.baseFiles(null)[0], M.baseFiles("/opt/omarchy/")[0]], ["/usr/share/omarchy/install/omarchy-base.packages", "/usr/share/omarchy/install/omarchy-base.packages", "/usr/share/omarchy/install/omarchy-base.packages", "/opt/omarchy/install/omarchy-base.packages"])
  assert(/Model\.handOffs\(api, installed, updates, entry, base, removeOk\)/.test(qml) && /active: root\.opened && root\.handsOff && root\.api\.remove/.test(qml))
  same(M.handOffs(M.parseApi(""), inst, [], e(["zz"])), []); same(M.handOffs(api, M.parseInstalled(""), [], e(["zz"])), []); same(M.handOffs(api, inst, [], e([])), []); same(M.handOffs(M.parseApi('{"version":1,"actions":["install"]}'), inst, [{ name: "btop" }], e(["btop"])), [])
  same(["install", "update", "remove", "open", "--install", "install; id", "", null].map(M.handOff), ["install", "update", "remove", "", "", "", "", ""])
  const hs = M.handOffScript(); assert(!/pacman|yay|paru|omarchy-pkg|makepkg|flatpak/.test(hs) && /"\$a" "--\$3" "\$1"/.test(hs) && /exec xdg-open "\$2"$/.test(hs))
  assert(/Commons\.Util\.execArgv\(\["bash", "-c", Model\.handOffScript\(\), "omarchy-store", id, url, what\]\)/.test(read("BarWidget.qml")))
  const mk = (i) => M.parseCatalog(JSON.stringify({ categories: [{ id: "x", name: "X" }], apps: [{ id: "a", name: "A", category: "x", install: i }] })).items[0].pkgs
  same([mk({ method: "pacman", packages: ["btop"] }), mk({ method: "aur", packages: ["a", "b"] }), mk({ method: "pacman", packages: ["ok", "$(id)"] }), mk({ method: "omarchy", packages: ["x"], command: "omarchy install x" }), mk({ method: "pacman", packages: "btop" }), mk(null)], [["btop"], ["a", "b"], [], [], [], []])
  assert(M.parseCatalog(read("assets/catalog.json")).items.filter((i) => i.kind === "app" && i.pkgs.length > 0).length > 2000) })
t("the desktop app's hand-off list is read from next to the app: home copy first, then the package's folder", () => assert(/model: \[Quickshell\.env\("HOME"\) \+ "\/\.local\/share\/omarchy-store\/plugin-api\.json", "\/usr\/share\/omarchy-store-desktop\/plugin-api\.json"\]/.test(qml) && /root\.apiFromHome && !home/.test(qml)))
t("remove waits for the desktop app's own yes when it offers that check", () => {
  const q = M.parseApi('{"version":1,"actions":["open","install","update","remove"],"removeCheck":"query"}'), plain = M.parseApi('{"version":1,"actions":["remove"],"removeCheck":"file"}')
  same([q.removeCheck, plain.removeCheck, M.parseApi('{"version":1,"actions":["remove"],"removeCheck":["query"]}').removeCheck], ["query", "", ""])
  const inst = M.parseInstalled("vlc\nbtop\n"), sys = M.parseBase(Array.from({ length: 30 }, (_, i) => "sys" + i).join("\n") + "\nbtop\n"), e = (id, pkgs, o) => Object.assign({ kind: "app", id, pkgs, method: "pacman", repo: "extra" }, o || {})
  same([M.handOffs(q, inst, [], e("vlc", ["vlc"]), sys), M.handOffs(q, inst, [], e("vlc", ["vlc"]), sys, ""), M.handOffs(q, inst, [], e("vlc", ["vlc"]), sys, "btop"), M.handOffs(q, inst, [], e("vlc", ["vlc"]), sys, "vlc")], [[], [], [], ["remove"]])
  same(M.handOffs(q, inst, [], e("btop", ["btop"]), sys, "btop"), [])   // the app's yes never overrules this plugin's own no
  same(M.handOffs(q, inst, [], e("vlc", ["vlc"]), M.parseBase(""), "vlc"), [])
  same([M.removeCandidate(q, inst, e("vlc", ["vlc"]), sys), M.removeCandidate(q, inst, e("btop", ["btop"]), sys), M.removeCandidate(q, inst, e("zz", ["zz"]), sys), M.removeCandidate(plain, inst, e("vlc", ["vlc"]), sys), M.removeCandidate(q, inst, e("VLC;id", ["vlc"]), sys), M.removeCandidate(q, inst, e("vlc", ["vlc"]), M.parseBase(""))], ["vlc", "", "", "", "", ""])
  const cs = M.canRemoveScript(); assert(/exec "\$a" --can-remove "\$1"$/.test(cs) && /\|\| exit 2;/.test(cs) && !/pacman|xdg-open/.test(cs)) })
t("no sudo, pkexec, wget, systemctl; the one download tool is named twice: inside Refresh and inside the version check", () => { const bare = code.replace(/`checkupdates`/g, "").replace(/var HELP = \[[\s\S]*?\n\]\n/, "")
  assert(!/\b(sudo|pkexec|wget|systemctl|checkupdates)\b/.test(bare)); same(bare.match(/\bcurl\b/g), ["curl", "curl"]); assert(/\bcurl\b/.test(M.refreshScript()) && /\bcurl\b/.test(M.versionCheckScript())) })   // the helper's question words are text, not commands
t("no retired names", () => { for (const f of fs.readdirSync(dir, {recursive:true})) { const p = path.join(dir, f)
  if (!f.startsWith(".git") && !f.startsWith("screenshots") && fs.statSync(p).isFile() && !/\.(png|jpg|webp)$/.test(f)) assert(!/old ?marquee/i.test(fs.readFileSync(p, "utf8")), f) } })
t("manifest", () => { const m = JSON.parse(read("manifest.json")); assert.strictEqual(m.id, "kernlux.omarchy-store"); assert.strictEqual(m.license, "MIT")
  assert.strictEqual(m.author, "Kernlux Development Labs"); assert(fs.existsSync(path.join(dir, m.entryPoints.barWidget)))
  for (const f of ["BarWidget.qml", "Panel.qml"]) assert(read(f).includes(`moduleName: "${m.id}"`), f) })
t("sort: store order, newest, most popular and by name; the list given is never changed", () => {
  same(["new", "popular", "name", "", "store", null, 7, "<b>", "__proto__"].map(M.sortMode), ["new", "popular", "name", "", "", "", "", "", ""]); same(M.SORTS, ["", "new", "popular", "name"])
  const r = M.parseCatalog(JSON.stringify({ generated_at: "2026-12-17T00:00:00Z", apps: [
    { id: "b", name: "Beta", added: "2026-11-01", stars: 10 }, { id: "a", name: "alpha", added: "2026-12-01", stars: 5, package: { repo: "extra" } },
    { id: "c", name: "Gamma", added: "<img>", stars: "9999", reviews: -5, package: { popularity: 1 / 0, votes: null } }, { id: "d", name: "Delta", added: "2026-12-01", stars: 100, added_bulk: true }],
    themes: [{ id: "t", name: "Th", updated: "2026-12-10T10:00:00Z", stars: 7 }] })), L = r.items, ids = (l) => l.map((i) => i.id).join("")
  same(L.map((i) => [i.when, i.pop]), [["2026-11-01", 30], ["2026-12-01", 75], ["", 0], ["2026-12-01", 300], ["2026-12-10", 7]])
  same([ids(M.sortItems(L, "")), ids(M.sortItems(L, "new")), ids(M.sortItems(L, "popular")), ids(M.sortItems(L, "name")), ids(M.sortItems(L, "<b>")), ids(L)], ["bacdt", "tdabc", "dabtc", "abdct", "bacdt", "bacdt"])
  assert(M.sortItems(L, "") === L && M.sortItems(L, "name") !== L); same([M.sortItems(null, "new"), M.sortItems("x", "name")], [[], []])
  same(M.parsePlugins(JSON.stringify({ categories: [{ id: "w", name: "W" }], plugins: [{ id: "p", n: "P", c: "w", s: 12, add: "2026-08-20" }, { id: "q", n: "Q", c: "w", s: "x", add: 5 }] })).items.map((i) => [i.when, i.pop]), [["2026-08-20", 12], ["", 0]])
  // the shipped data really carries what sorting needs, and the store's own New Apps list is unchanged by it
  const real = M.assemble(M.parseCatalog(read("assets/catalog.json")), M.parsePlugins(read("assets/plugins.json")), null), of = (k) => real.items.filter((i) => i.kind === k)
  for (const k of ["app", "theme", "plugin"]) { const l = of(k); const few = k === "theme"   // about half the themes carry a date and a quarter have stars; the rest sort last
    assert(l.filter((i) => i.when !== "").length > l.length * (few ? 0.4 : 0.9), k + " dates"); assert(l.filter((i) => i.pop > 0).length > l.length * (few ? 0.2 : 0.3), k + " popularity") }
  const g = M.sortItems(M.sectionItems(real, "games"), "new"); assert(g.length > 50); for (let i = 1; i < g.length; i++) assert(g[i - 1].when >= g[i].when || g[i].when === "")
  // the panel: one saved choice, sorted copy only where the drop-down shows, the caret is drawn
  assert(qml.includes('readonly property var shown: sortView && sort !== "" ? Model.sortItems(filtered, sort) : filtered') && qml.includes('function pickSort(mode) { if (hostWidget) hostWidget.setSort(mode); sortOpen = false; cursor = 0 }') && qml.includes('readonly property string sort: Model.sortMode(prefs.sort)'))
  assert(!qml.includes("cursorDelegate: Item {}") && /cursorDelegate: Rectangle \{[^}]*visible: filterInput\.activeFocus\s*SequentialAnimation \{\s*running: root\.opened && caret\.visible/.test(qml)) })
t("saved and recently viewed: checked keys only, newest first, capped; markup never becomes a key", () => {
  same([M.keyOf({ kind: "app", id: "vlc" }), M.keyOf({ kind: "theme", id: "nord" }), M.keyOf({ kind: "plugin", id: "a.b" }), M.keyOf({ kind: "app", id: "../x" }), M.keyOf({ kind: "x", id: "vlc" }), M.keyOf(null), M.keyOf("a:vlc")], ["a:vlc", "t:nord", "p:a.b", "", "", "", ""])
  same(M.parseKeys("a:vlc,t:nord,a:vlc,<b>,x:y,a:../etc,,p:a.b", 10), ["a:vlc", "t:nord", "p:a.b"]); same([M.parseKeys(null, 5), M.parseKeys(7, 5), M.parseKeys("a:x,".repeat(9000), 5)], [[], [], []])
  same([M.favsPref("a:vlc,<img>,t:nord"), M.recentPref("a:1,a:2,a:3,a:4,a:5,a:6,a:7,a:8,a:9,a:10,a:11,a:12,a:13"), M.favsPref({})], ["a:vlc,t:nord", "a:1,a:2,a:3,a:4,a:5,a:6,a:7,a:8,a:9,a:10,a:11,a:12", ""])
  same([M.toggleKey("a:vlc", "t:nord", 5), M.toggleKey("t:nord,a:vlc", "t:nord", 5), M.toggleKey("a:vlc", "<b>", 5), M.toggleKey("a:1,a:2", "a:3", 2)], ["t:nord,a:vlc", "a:vlc", "a:vlc", "a:3,a:1"])
  same([M.pushKey("a:1,a:2,a:3", "a:3", 3), M.pushKey("a:1,a:2,a:3", "a:4", 3), M.pushKey("", "bad", 3)], ["a:3,a:1,a:2", "a:4,a:1,a:2", ""]); same([M.hasKey("a:vlc,t:nord", "t:nord"), M.hasKey("a:vlc", ""), M.hasKey("a:vlc", "a:vl")], [true, false, false])
  const L = [{ kind: "app", id: "x" }, { kind: "theme", id: "x" }, { kind: "app", id: "y" }]; same(M.itemsFor(L, ["t:x", "a:gone", "a:y"]).map(M.keyOf), ["t:x", "a:y"]); same([M.itemsFor(null, ["a:x"]), M.itemsFor(L, null)], [[], []])
  assert(qml.includes('function toggleFav(e) { if (hostWidget && e) hostWidget.save("favs", Model.toggleKey(favs, Model.keyOf(e), Model.MAX_FAVS)) }') && qml.includes('if (hostWidget && recent !== hostWidget.recent) hostWidget.save("recent", recent)')) })
t("themes on this computer: folder names only, by a fixed read-only script; apply hands one checked name to Omarchy's own command", () => {
  const cp = require("child_process"), os = require("os"), home = fs.mkdtempSync(path.join(os.tmpdir(), "themes-")), sys = path.join(home, "sys")
  try {
    for (const n of ["nord", "my-theme", "Bad Name", "$(id)"]) fs.mkdirSync(path.join(home, ".config/omarchy/themes", n), { recursive: true }); fs.mkdirSync(path.join(sys, "themes/tokyo-night"), { recursive: true })
    fs.writeFileSync(path.join(home, ".config/omarchy/themes/a-file"), "x"); fs.mkdirSync(path.join(home, ".local/state/omarchy/current"), { recursive: true }); fs.writeFileSync(path.join(home, ".local/state/omarchy/current/theme.name"), "my-theme\nsecond line\n")
    const r = cp.spawnSync("bash", ["-c", M.themesScript()], { encoding: "utf8", env: { PATH: process.env.PATH, HOME: home, OMARCHY_PATH: sys } }), th = M.parseThemes(r.stdout)
    same([r.status, th.known, Object.keys(th.has).sort(), th.current], [0, true, ["t:my-theme", "t:nord", "t:tokyo-night"], "my-theme"])
    const none = M.parseThemes(cp.spawnSync("bash", ["-c", M.themesScript()], { encoding: "utf8", env: { PATH: process.env.PATH, HOME: path.join(home, "nobody"), OMARCHY_PATH: path.join(home, "nowhere") } }).stdout); same([none.known, Object.keys(none.has), none.current], [true, [], ""])
    same([M.themeName(th, { kind: "theme", install: "nord" }), M.themeName(th, { kind: "theme", install: "gone" }), M.themeName(th, { kind: "app", install: "nord" }), M.themeName(th, { kind: "theme", install: "../nord" }), M.themeName(M.parseThemes(""), { kind: "theme", install: "nord" }), M.themeName(null, null)], ["nord", "", "", "", "", ""])
  } finally { fs.rmSync(home, { recursive: true, force: true }) }
  assert(!/sudo|curl|\brm\b|>|\bcat\b/.test(M.themesScript().replace("2>/dev/null", ""))); same(["nord", "tokyo-night", "", "Nord", "a b", "-x", "$(id)", "a;b", null, 7].map(M.themeArg), ["nord", "tokyo-night", "", "", "", "", "", "", "", ""])
  same([M.parseThemes("=<b>\n<img>\nok\n").current, Object.keys(M.parseThemes("=<b>\n<img>\nok\n").has)], ["", ["t:ok"]])
  const it = M.parseCatalog(JSON.stringify({ apps: [], themes: [{ id: "a", name: "A", install_name: "a-theme" }, { id: "b", name: "B", install_name: "../b" }, { id: "c", name: "C" }] })).items; same(it.map((i) => i.install), ["a-theme", "", ""])
  assert(read("BarWidget.qml").includes('var theme = Model.themeArg(name)\n    if (theme !== "") Commons.Util.execArgv(["omarchy-theme-set", theme])') && qml.includes('if (hostWidget && themeHere !== "" && !themeCurrent) { hostWidget.applyTheme(themeHere); appliedTheme = themeHere }')) })
t("show: installed, not installed, by source, verified; only choices that split the list", () => {
  const ins = M.parseInstalled("vlc\n"), th = M.parseThemes("nord\n=nord\n"), mk = (id, o) => Object.assign({ kind: "app", id, pkgs: [id], method: "pacman", repo: "extra" }, o)
  const L = [mk("vlc"), mk("mpv"), mk("yay", { method: "aur", repo: "" }), { kind: "theme", id: "n", install: "nord" }, { kind: "theme", id: "g", install: "gone" }, { kind: "plugin", id: "p", verified: true }, { kind: "plugin", id: "q", verified: false }], ids = (l) => l.map((i) => i.id).join("")
  same(["installed", "missing", "official", "aur", "verified", "", "<b>", null].map((m) => ids(M.showFilter(L, m, ins, th))), ["vlcn", "mpvyayg", "vlcmpv", "yay", "p", "vlcmpvyayngpq", "vlcmpvyayngpq", "vlcmpvyayngpq"])
  same(M.showChoices(L, ins, th), [{ id: "installed", count: 2 }, { id: "missing", count: 3 }, { id: "official", count: 2 }, { id: "aur", count: 1 }, { id: "verified", count: 1 }])
  same([M.showChoices([mk("vlc"), mk("mpv")], M.parseInstalled(""), th), M.showChoices([mk("vlc")], ins, th), M.showChoices(null, ins, th), M.showFilter(null, "aur", ins, th)], [[], [], [], []]); assert(M.showFilter(L, "", ins, th) === L)
  same(["installed", "aur", "x", "", null, "__proto__"].map(M.showMode), ["installed", "aur", "", "", "", ""]) })
t("more like this: same kind and category, never itself, words in common first", () => {
  const real = M.assemble(M.parseCatalog(read("assets/catalog.json")), M.parsePlugins(read("assets/plugins.json")), null), vlc = real.items.find((i) => i.id === "vlc" && i.kind === "app"), like = M.similar(real.items, vlc, 5)
  assert(like.length === 5 && like.every((i) => i.kind === "app" && i.cat === vlc.cat && i.id !== "vlc")); same([M.similar(null, vlc, 5), M.similar(real.items, null, 5), M.similar([vlc], vlc, 5)], [[], [], []])
  const th = real.items.find((i) => i.kind === "theme"); assert(M.similar(real.items, th, 3).every((i) => i.kind === "theme" && i.id !== th.id)) })
t("refresh: one fixed address, only on a click, only without the desktop app; data that is then checked like any catalog", () => {
  const s = M.refreshScript(), cp = require("child_process"), os = require("os"), tmp = fs.mkdtempSync(path.join(os.tmpdir(), "refresh-"))
  assert.strictEqual(M.CATALOG_URL, "https://omarchystore.com/catalog.json"); for (const flag of ["--proto =https", "--proto-redir =https", "--max-redirs 0", "--max-filesize 8388608", "--max-time 40", "--tlsv1.2", '-- "$1"']) assert(s.includes(flag), flag)
  assert(!/sudo|\| *(ba)?sh|eval|chmod|\bsource\b|\$\{?2/.test(s) && !/-L\b|--location|-k\b|--insecure/.test(s))
  try { // any other address is refused before anything is fetched or written
    for (const u of ["https://example.com/catalog.json", "http://omarchystore.com/catalog.json", "https://omarchystore.com/catalog.json?x", "https://omarchystore.com/other", "", "-o/tmp/x"]) same(cp.spawnSync("bash", ["-c", s, "omarchy-store", u], { env: { PATH: process.env.PATH, HOME: tmp, XDG_CACHE_HOME: tmp } }).status, 2)
    same(fs.readdirSync(tmp), [])
  } finally { fs.rmSync(tmp, { recursive: true, force: true }) }
  assert(/Loader \{\s*active: root\.opened && root\.refreshing && root\.canRefresh\s*sourceComponent: Component \{\s*Process \{\s*id: refreshProcess\s*command: \["bash", "-c", Model\.refreshScript\(\), "omarchy-store", Model\.CATALOG_URL\]/.test(qml))
  assert(qml.includes("readonly property bool canRefresh: appChecked && !appInstalled") && qml.includes('function refresh() { if (canRefresh && !refreshing) { refreshState = ""; refreshing = true } }'))
  same(qml.match(/root\.refresh\(\)/g), ["root.refresh()"]); assert(/onClicked: root\.refresh\(\)/.test(qml) && !/refreshing = true/.test(qml.replace('refreshState = ""; refreshing = true', "")))
  // which catalog wins: the newer of the two found here, and only if it is not older than the shipped copy
  const mk = (day) => M.parseCatalog(JSON.stringify({ generated_at: day + "T00:00:00Z", apps: [] })), old = mk("2020-01-01"), a = mk("2099-01-01"), b = mk("2099-01-02"), bad = M.parseCatalog("{")
  same([M.newer(a, b) === b, M.newer(b, a) === b, M.newer(a, bad) === a, M.newer(null, b) === b, M.newer(bad, null), M.newer(a, a) === a], [true, true, true, true, null, true])
  same([M.fresh(a), M.fresh(old), M.fresh(bad), M.fresh(null), M.fresh(mk("not-a-day"))], [true, false, false, false, false])
  const shipped = M.parseCatalog(read("assets/catalog.json")); assert.strictEqual(M.SHIPPED_DAY, shipped.made); assert(M.fresh(shipped) && /^\d{4}-\d{2}-\d{2}$/.test(M.SHIPPED_DAY)) })
t("app screenshots: shipped copies only, apps only, ids from the shipped list; every file is a small listed JPEG", () => { const ix = M.parseIconIndex(read("assets/appshots/index.json")), ids = JSON.parse(read("assets/appshots/index.json"))
  same([M.shotFile(ix, { kind: "app", id: "vlc" }), M.shotFile(ix, { kind: "theme", id: "vlc" }), M.shotFile(ix, { kind: "app", id: "../x" }), M.shotFile(ix, { kind: "app", id: "no-such-app-here" }), M.shotFile(null, { kind: "app", id: "vlc" })], ["assets/appshots/vlc.jpg", "", "", "", ""])
  const files = fs.readdirSync(path.join(dir, "assets/appshots")).filter((f) => f !== "index.json").sort(); same(files, ids.map((i) => i + ".jpg").sort()); assert(ids.length > 300)
  const apps = new Set(M.parseCatalog(read("assets/catalog.json")).items.filter((i) => i.kind === "app").map((i) => i.id)); let total = 0
  for (const f of files) { const b = fs.readFileSync(path.join(dir, "assets/appshots", f)); total += b.length; assert(b[0] === 0xff && b[1] === 0xd8 && b.length < 120000, f); assert(apps.has(f.slice(0, -4)), f) }
  assert(total < 12 * 1024 * 1024, "screenshots take " + total); assert(!/dl\.flathub\.org|"screenshots"/.test(read("assets/catalog.json"))) })
t("theme dates: checked ids and days; an undated theme gets its day, a dated one keeps its own", () => {
  same(M.parseDates(JSON.stringify({ nord: "2026-11-02", "../x": "2026-11-02", bad: "yesterday", odd: "2026-13-40", n: 7 })), { "t:nord": "2026-11-02" }); same([M.parseDates("["), M.parseDates("[]"), M.parseDates(null)], [{}, {}, {}])
  const c = M.parseCatalog(JSON.stringify({ apps: [], themes: [{ id: "nord", name: "Nord" }, { id: "own", name: "Own", updated: "2026-12-01" }, { id: "none", name: "None" }] })), out = M.assemble(c, null, null, M.parseDates(JSON.stringify({ nord: "2026-11-02", own: "2020-01-01" })))
  same(out.items.map((i) => i.when), ["2026-11-02", "2026-12-01", ""]); same(c.items.map((i) => i.when), ["", "2026-12-01", ""]); same(M.assemble(c, null, null).items.map((i) => i.when), ["", "2026-12-01", ""])
  const real = M.assemble(M.parseCatalog(read("assets/catalog.json")), null, null, M.parseDates(read("assets/theme-dates.json"))).items.filter((i) => i.kind === "theme"); assert(real.filter((i) => i.when !== "").length > real.length * 0.9, "dated themes") })
t("featured shelf: the store's picks that have a shipped logo, in the store's order; letter tiles only when too few have one", () => {
  const ix = M.parseIconIndex(JSON.stringify(["a", "b", "c", "d", "e", "f"])), mk = (id) => ({ kind: "app", id }), ids = (l) => l.map((i) => i.id).join("")
  same([ids(M.featuredPicks(["x", "a", "y", "b", "c", "d", "e"].map(mk), ix)), ids(M.featuredPicks(["x", "a", "b"].map(mk), ix)), ids(M.featuredPicks(["x", "y"].map(mk), null))], ["abcde", "abx", "xy"])
  same([M.featuredPicks(null, ix), M.featuredPicks([], ix)], [[], []]); assert(M.featuredPicks("abcdefabcdefabcdef".split("").map(mk), ix).length === 12)
  const real = M.parseCatalog(read("assets/catalog.json")), shown = M.featuredPicks(real.featured, M.parseIconIndex(read("assets/icons/index.json")))
  assert(shown.length >= 5 && shown.every((i) => fs.existsSync(path.join(dir, "assets/icons", i.id + ".png"))), "a featured pick without a logo"); assert(real.sections[0].id === "featured" && real.sections[0].count <= 12)
  assert(qml.includes("readonly property var featuredItems: catalog ? Model.featuredPicks(catalog.featured, icons) : []") && qml.includes('sectionList = s.id === "featured" ? featuredItems : s.id === "new" || s.id === "themes" ? Model.sectionItems(catalog, s.id) : Model.logosLead(Model.sectionItems(catalog, s.id), icons)')) })
t("the catalog's day is always on the front page; Refresh and its ? only without the desktop app; the plugin list is read after the catalog", () => {
  assert(qml.includes('visible: root.front && root.group === "" && root.appChecked && root.catalog !== null') && /id: refreshButtons\s*visible: root\.canRefresh/.test(qml))
  assert(qml.includes('root.appInstalled ? "  \\u00B7  " + root.tr("catalogAuto") : ""'))
  // the long plugin list: only when something needs it, after the catalog, and only once
  assert(/active: root\.opened && root\.catalogState !== "loading" && root\.pluginsWanted && !root\.pluginsKept\s*sourceComponent: Component \{\s*FileView \{\s*path: Qt\.resolvedUrl\("assets\/plugins\.json"\)/.test(qml))
  assert(qml.includes('readonly property bool pluginsNeeded: query !== "" || group !== "" || showHelp || (entry !== null && entry.kind === "plugin") || Model.hasPluginKey(favs) || Model.hasPluginKey(recent)'))
  same(["p:a.b", "a:x,p:y", "a:x", "a:p:", "", null].map(M.hasPluginKey), [true, true, false, false, false, false])
  same([M.parsePluginHead(read("assets/plugins-head.json")), M.parsePluginHead('{"count":-1}'), M.parsePluginHead('{"count":"7"}'), M.parsePluginHead("["), M.parsePluginHead('{"count":99999}'), M.parsePluginHead(null)], [M.parsePlugins(read("assets/plugins.json")).items.length, 0, 0, 0, 0, 0])
  const c = M.parseCatalog(JSON.stringify({ apps: [{ id: "a", name: "A", category: "tools" }], categories: [{ id: "tools", name: "Tools" }] }))
  same([M.assemble(c, undefined, null).sections.map((s) => s.id + s.count), M.assemble(c, null, null).sections.map((s) => s.id + s.count)], [["tools1", "plugins-1"], ["tools1"]]); same(M.assemble(c, undefined, null, null, 7665).sections.map((s) => s.id + s.count), ["tools1", "plugins7665"]) })
t("opening is quick: clean text is only measured, an app's long text waits for its page, a catalog already read is not read again", () => {
  for (const s of ["plain words", "", "a  b", " a", "a ", "a\tb", "a\u00a0b", "a\nb\r\n c", "x\u202ey", "\u0000", "a\u2028b", "n".repeat(90)]) same(M.clean(s, 60), s.replace(M.BAD_CHARS, " ").replace(/\s+/g, " ").trim().slice(0, 60))
  const r = M.parseCatalog(JSON.stringify({ apps: [{ id: "a", name: "A", description: "  long\n\ntext <b>x</b> " + "w ".repeat(900) }, { id: "b", name: "B" }], themes: [{ id: "t", name: "T", description: "theme  text" }] }))
  assert(typeof Object.getOwnPropertyDescriptor(r.items[0], "about").get === "function"); assert(r.items[0].about.startsWith("long text <b>x</b> w w") && r.items[0].about.length <= 700 && r.items[0].about.endsWith("\u2026"))
  assert(Object.getOwnPropertyDescriptor(r.items[0], "about").value === r.items[0].about); same([r.items[1].about, r.items[2].about, JSON.parse(JSON.stringify(r.items[1])).about], ["", "theme text", ""])
  const copy = {}; for (const k in r.items[0]) copy[k] = r.items[0][k]; assert(copy.about === r.items[0].about)
  same([M.stamp("abc"), M.stamp(""), M.stamp(null)], ["3:abc:abc", "", ""]); assert(M.stamp("x".repeat(500) + "1") !== M.stamp("x".repeat(500) + "2") && M.stamp("x".repeat(500)) !== M.stamp("x".repeat(501)))
  assert(qml.includes('if (had && had.mark === mark) return had.result') && qml.includes('if (r.valid && r === baseCatalog && catalog !== null) { catalogState = "ready"; return }'))
  assert(!/catalog = null|baseCatalog = null;/.test(qml), "the catalog is kept between openings")
  same(qml.match(/active: root\.opened && !root\.warm\n/g).length, 10); assert(qml.includes("warm = shippedReads >= 10;")) })
t("no sentence in any word list is long enough to be cut", () => { for (const f of fs.readdirSync(path.join(dir, "i18n"))) { const o = JSON.parse(read("i18n/" + f))
  for (const k in o) for (const v of typeof o[k] === "string" ? [o[k]] : Object.values(o[k])) assert(v.length <= M.MAX_WORD - 40, f + " " + k + " is " + v.length + " long") } })
t("My themes: every theme folder and its pictures by one fixed read-only listing; names are checked, nothing is opened", () => {
  const cp = require("child_process"), os = require("os"), home = fs.mkdtempSync(path.join(os.tmpdir(), "mine-")), sys = path.join(home, "sys"), bin = path.join(home, "bin"), log = path.join(home, "log")
  const mk = (p, body) => { fs.mkdirSync(path.dirname(path.join(home, p)), { recursive: true }); fs.writeFileSync(path.join(home, p), body === undefined ? "x" : body) }
  const stub = (n, body) => { mk("bin/" + n, "#!/bin/bash\n" + body + "\n"); fs.chmodSync(path.join(bin, n), 0o755) }
  try {
    const png = (w, h) => { const b = Buffer.alloc(40); Buffer.from("89504e470d0a1a0a0000000d49484452", "hex").copy(b); b.writeUInt32BE(w, 16); b.writeUInt32BE(h, 20); return b }
    const jpg = Buffer.concat([Buffer.from("ffd8ffe000104a464946", "hex"), Buffer.alloc(40)]), pad = Buffer.alloc(40, 0x41)
    const bodies = { "2-b.png": png(3840, 2160), "10-z.jpg": jpg, "1-a.jpg": png(30000, 30000), "x y (2).webp": Buffer.concat([Buffer.from("524946460000000057454250565038580a00000000000000ff0e00", "hex"), Buffer.from("6f0800", "hex"), Buffer.alloc(20)]), "sys-only.jpg": pad }
    for (const f of ["2-b.png", "10-z.jpg", "1-a.jpg", "x y (2).webp", "clip.mp4", ".hidden.jpg", "notes.txt", "$(touch pwned).jpg", "bad;name.jpg"]) mk(".config/omarchy/themes/nord/backgrounds/" + f, bodies[f] || jpg)
    mk(".config/omarchy/themes/nord/backgrounds/tiny.jpg", "x")
    fs.mkdirSync(path.join(home, ".config/omarchy/themes/nord/backgrounds/intros")); fs.symlinkSync("/etc/passwd", path.join(home, ".config/omarchy/themes/nord/backgrounds/link.jpg"))
    mk(".config/omarchy/themes/My Theme/backgrounds/one.jpg", jpg); mk(".config/omarchy/themes/$(id)/backgrounds/a.jpg"); mk(".config/omarchy/themes/-dash/backgrounds/a.jpg"); mk(".config/omarchy/themes/bare/colors.toml")
    mk("elsewhere/backgrounds/w.jpg", jpg); fs.symlinkSync(path.join(home, "elsewhere"), path.join(home, ".config/omarchy/themes/linked"))
    mk("sys/themes/tokyo-night/backgrounds/1-t.jpg", jpg); mk("sys/themes/tokyo-night/backgrounds/2-t.jpg", jpg); mk("sys/themes/nord/backgrounds/sys-only.jpg", pad); mk("sys/themes/laptop-only/hardware", "some,board\n"); mk("sys/themes/laptop-only/backgrounds/a.jpg")
    mk(".config/omarchy/backgrounds/nord/own.jpg", jpg); mk(".config/omarchy/backgrounds/tokyo-night/mine.png", jpg)
    mk(".local/state/omarchy/current/theme.name", "nord\nsecond\n"); mk(".local/state/omarchy/current/theme/backgrounds/2-b.png"); fs.symlinkSync(path.join(home, ".local/state/omarchy/current/theme/backgrounds/2-b.png"), path.join(home, ".local/state/omarchy/current/background"))
    mk(".local/state/omarchy/theme-backgrounds/tokyo-night", path.join(home, ".local/state/omarchy/current/theme/backgrounds/2-t.jpg") + "\n"); mk(".local/state/omarchy/theme-backgrounds/My Theme", "/x/<b>.jpg\n")
    stub("omarchy-theme-available", "exit 1"); stub("omarchy-theme-set", `echo "set $*" >> "${log}"; printf '%s\\n' "$1" > "$HOME/.local/state/omarchy/current/theme.name"; mkdir -p "$HOME/.local/state/omarchy/current/theme/backgrounds"; : > "$HOME/.local/state/omarchy/current/theme/backgrounds/1-t.jpg"`)
    stub("omarchy-theme-bg-set", `echo "bg $*" >> "${log}"`); stub("omarchy-theme-remove", `echo "remove $*" >> "${log}"`)
    const env = { PATH: bin + ":" + process.env.PATH, HOME: home, OMARCHY_PATH: sys, OMARCHY_PACKAGED_THEMES_PATH: path.join(sys, "themes") }, sh = (script, ...args) => cp.spawnSync("bash", ["-c", script, "omarchy-store", ...args], { encoding: "utf8", env, cwd: home })
    const out = sh(M.myThemesScript()), my = M.parseMyThemes(out.stdout), list = M.myThemeList(my, [{ kind: "theme", install: "tokyo-night", name: "Tokyo Night <b>" }], null, null)
    same([out.status, my.known, my.current, my.shown], [0, true, "nord", "t/2-b.png"])
    same(list.map((x) => [x.name, x.title, x.kind, x.current, x.removable, x.start, x.walls.map((w) => w.key)]), [
      ["nord", "Nord", "u", true, false, "t/2-b.png", ["o/own.jpg", "t/1-a.jpg", "t/2-b.png", "t/10-z.jpg", "t/clip.mp4", "t/sys-only.jpg", "t/x y (2).webp"]],
      ["bare", "Bare", "u", false, true, "", []], ["linked", "Linked", "l", false, false, "", ["t/w.jpg"]], ["My Theme", "My Theme", "u", false, true, "", ["t/one.jpg"]],
      ["tokyo-night", "Tokyo Night <b>", "s", false, false, "t/2-t.jpg", ["o/mine.png", "t/1-t.jpg", "t/2-t.jpg"]]])
    // drawn as thumbnails: JPEGs, and other kinds only when their own header says they are small enough; the rest by name
    same(list[0].walls.filter((w) => w.thumb).map((w) => w.file), ["own.jpg", "2-b.png", "10-z.jpg", "x y (2).webp"])
    same([M.drawable(png(5000, 4000).toString("hex", 0, 32)), M.drawable(png(5000, 4001).toString("hex", 0, 32)), M.drawable(png(0, 9).toString("hex", 0, 32)), M.drawable("474946383961ff00ff00" + "0".repeat(44)), M.drawable("474946383961ffffffff" + "0".repeat(44)), M.drawable("41".repeat(32)), M.drawable("ffd8ff"), M.drawable(null)], [true, false, false, true, false, false, false, false])
    same(M.myThemeList(M.parseMyThemes(out.stdout.split("\n").slice(0, -3).join("\n")), [], null, null)[0].walls.filter((w) => w.thumb), [])   // a header line missing: nothing is drawn
    same([list[0].hero.file, list[0].first, list[1].hero, list[1].first, list[4].hero.file, M.wallOf(list[0], "t/clip.mp4").video, M.wallOf(list[0], "t/nope"), M.myTheme(list, "nope")], ["2-b.png", "t/2-b.png", null, "", "2-t.jpg", true, null, null])
    assert(list[0].walls.every((w) => w.path.startsWith(home + "/") && !w.path.includes("/../")) && !fs.existsSync(path.join(home, "pwned")))
    // what was just applied or removed here shows at once
    const after = M.myThemeList(my, [], { name: "tokyo-night", key: "o/mine.png" }, { "t:bare": true }); same(after.map((x) => [x.name, x.current, x.removable, x.start]), [["tokyo-night", true, false, "o/mine.png"], ["linked", false, false, ""], ["My Theme", false, true, ""], ["nord", false, true, ""]])
    for (const junk of ["", null, 7, "=<b>\n+x\nt\t../x\tu\t\nt\tok\tz\t\n/etc/passwd\n", "x".repeat(2000001)]) same(M.myThemeList(M.parseMyThemes(junk), [], null, null), [])
    same(M.parseMyThemes("=a\nr\tu\t/h/t\nt\ta\tu\t\n/h/t/a/backgrounds/../../../../etc/shadow.jpg\n/h/t/a/x/1.jpg\n/h/t/b/backgrounds/1.jpg\n/h/t/a/backgrounds/1.jpg\n/h/t/a/backgrounds/1.svg\n").themes[0].walls.map((w) => w.path), ["/h/t/a/backgrounds/1.jpg"])
    // the listing only lists
    assert(!/sudo|curl|\brm\b|\bcat\b|\bcp\b|\bmv\b|>(?!\/dev\/null)/.test(M.myThemesScript().replace(/2>\/dev\/null/g, "").replace(/>\/dev\/null 2>&1/g, "")))
    // choosing: Omarchy's own two commands, names as arguments
    const runs = (...args) => { fs.rmSync(log, { force: true }); fs.writeFileSync(path.join(home, ".local/state/omarchy/current/theme.name"), "nord\n"); const r = sh(M.useThemeScript(), ...args); return [r.status, fs.existsSync(log) ? fs.readFileSync(log, "utf8").trim().split("\n") : []] }
    const cur = home + "/.local/state/omarchy/current/theme/backgrounds/"
    same(runs("nord", "t", "2-b.png"), [0, []])                                                     // already showing
    fs.writeFileSync(cur + "1-a.jpg", "x"); same(runs("nord", "t", "1-a.jpg"), [0, ["bg " + cur + "1-a.jpg"]])
    same(runs("nord", "o", "own.jpg"), [0, ["bg " + home + "/.config/omarchy/backgrounds/nord/own.jpg"]])
    same(runs("tokyo-night", "t", "1-t.jpg"), [0, ["set tokyo-night", "bg " + cur + "1-t.jpg"]])
    same(runs("tokyo-night", "t", ""), [0, ["set tokyo-night"]]); same(runs("tokyo-night", "t", "gone.jpg"), [0, ["set tokyo-night"]])
    same(runs("$(touch pwned)", "t", "$(touch pwned).jpg"), [0, ["set $(touch pwned)"]]); assert(!fs.existsSync(path.join(home, "pwned")))
    same([runs("", "t", "a.jpg"), runs("../x", "t", "a.jpg"), runs("-x", "t", ""), runs("tokyo-night", "t", "../../x.jpg"), runs("tokyo-night", "t", "-x.jpg")], [[1, []], [1, []], [1, []], [1, []], [1, []]])
    same([["nord", "t/1-a.jpg"], ["My Theme", "o/x y (2).webp"], ["nord", ""], ["nord", "t/clip.mp4"], ["../nord", "t/a.jpg"], ["nord", "t/../a.jpg"], ["nord", "x/a.jpg"], ["nord", "t/a.svg"], ["-n", "t/a.jpg"], ["nord", "t/$(id).jpg"], ["a/b", ""], ["nord", 7], [null, null]].map((a) => { const u = M.useThemeArgs(a[0], a[1]); return u ? [u.name, u.kind, u.file] : null }),
      [["nord", "t", "1-a.jpg"], ["My Theme", "o", "x y (2).webp"], ["nord", "t", ""], ["nord", "t", "clip.mp4"], null, null, null, null, null, null, null, null, null])
    // removing: only your own real folder, never the theme in use, never Omarchy's own, never a link
    const rm = (name) => { fs.rmSync(log, { force: true }); fs.writeFileSync(path.join(home, ".local/state/omarchy/current/theme.name"), "nord\n"); const r = sh(M.removeThemeScript(), name); return [r.status, fs.existsSync(log) ? fs.readFileSync(log, "utf8").trim() : ""] }
    same([rm("bare"), rm("My Theme"), rm("nord"), rm("tokyo-night"), rm("linked"), rm("nope"), rm(""), rm("."), rm(".."), rm("nord/../bare"), rm("-rf")], [[0, "remove bare"], [0, "remove My Theme"], [1, ""], [1, ""], [1, ""], [1, ""], [1, ""], [1, ""], [1, ""], [1, ""], [1, ""]])
    assert(fs.existsSync(path.join(home, ".config/omarchy/themes/bare")), "the stub removed nothing; the script itself deletes nothing"); assert(!/\brm\b|sudo/.test(M.removeThemeScript()) && !/\brm\b|sudo|curl/.test(M.useThemeScript()))
    same(["nord", "My Theme", "a.b_c+d", "", ".x", "-x", "a/b", "..", "a\nb", "x".repeat(65), "$(id)", null].map(M.myThemeArg), ["nord", "My Theme", "a.b_c+d", "", "", "", "", "", "", "", "", ""])
  } finally { fs.rmSync(home, { recursive: true, force: true }) }
  const panel = read("Panel.qml"), bw = read("BarWidget.qml"), mt = read("MyThemes.qml")
  assert(!/Process|execArgv|Quickshell|FileView/.test(mt) && !/Process|execArgv|FileView/.test(read("Wall.qml")), "MyThemes and Wall draw only")
  assert(bw.includes('var use = Model.useThemeArgs(name, key)\n    if (use) Commons.Util.execArgv(') && bw.includes('var gone = Model.myThemeArg(name)\n    if (gone !== "") Commons.Util.execArgv('))
  // Remove: asked first, Cancel first, only for a removable theme; it is the last action and never the highlighted one
  assert(panel.includes('else if (id === "remove" && t.removable) mineAsk = true') && panel.includes('if (!yes || !t || !t.removable || !host) return') && same(panel.match(/host\.removeTheme\(/g).length, 1) === undefined)
  assert(mt.includes('model: ["cancel", "mineRemoveYes"]') && mt.includes('onClicked: mine.store.mineAnswer(answer.index === 1)') && /if \(t\.removable\) a\.push\(\{ id: "remove"[^\n]*\n\s*return a/.test(panel))
  same([M.themeTitle("tokyo-night"), M.themeTitle("my_theme"), M.themeTitle("<b>"), M.themeTitle(null), M.wallLabel("10-lcr-5.jpg"), M.wallLabel("x y (2).webp")], ["Tokyo Night", "My Theme", "<b>", "", "Lcr 5", "X Y (2)"]) })
t("i18n: in every language Cards and List are two different words, and no %-placeholder is lost", () => { const en = JSON.parse(read("i18n/en.json")), ph = (v) => (JSON.stringify(v).match(/%\d/g) || []).filter((x, i, l) => l.indexOf(x) === i).sort().join()
  for (const f of fs.readdirSync(path.join(dir, "i18n"))) { const o = JSON.parse(read("i18n/" + f)); same(new Set([o.viewList, o.viewCards]).size, 2, f); for (const k in en) same(ph(o[k]), ph(en[k]), f + " " + k) } })
t("i18n catalogs: same keys as en, every used key exists", () => { const en = JSON.parse(read("i18n/en.json")), keys = Object.keys(en).sort()
  for (const f of fs.readdirSync(path.join(dir, "i18n"))) same(Object.keys(JSON.parse(read("i18n/" + f))).sort(), keys)
  for (const m of qml.matchAll(/(?:strings\.tn?|root\.trn?|mine\.store\.trn?)\("([^"]+)"/g)) assert(m[1] in en, m[1])
  for (const m of qml.matchAll(/word: (?:[^\n]*? \? )?"([A-Za-z]+)"(?: : "([A-Za-z]+)")?/g)) for (const k of [m[1], m[2]]) assert(k === undefined || k in en, k)
  const used = new Set([...qml.matchAll(/(?:strings\.tn?|root\.trn?)\("([^"]+)"/g)].map((m) => m[1])); for (const k of keys) assert(used.has(k) || qml.includes(`"${k}"`), "unused key " + k) })
t("2.1 shelves: a shelf takes turns only while the mini store is open and showing Discover, waits under the pointer and ends once the person moves it; no Timer; the panel keeps clear of the dock's reserved space", () => {
  const sh = read("Shelf.qml"), pn = read("Panel.qml")
  assert(sh.includes('readonly property bool turning: turns && slides_on && !stopped && visible && store !== null && store.opened && store.discoverOn') && sh.includes('onTurningChanged: arm()') && sh.includes('HoverHandler { id: over; onHoveredChanged: if (turnClock.running) turnClock.paused = hovered }'))
  assert(sh.includes('function slide(direction) { mine();') && sh.includes('function nudge(direction) { mine();') && sh.includes('onActiveChanged: { if (active) { shelf.mine();') && !/\bTimer \{/.test(sh + read("Discover.qml")))
  assert(pn.includes('panel.fittedContentHeight(column.implicitHeight, root.roomH)') && pn.includes('hyprMon.lastIpcObject.reserved') && pn.includes('margin: Style.gapsOut + (root.sideBar ? root.dockRoom : 0)') && !/hyprctl/.test(pn)) })
t("2.1 pin: only the shell's own step-aside mode, only where the shell has it, off until clicked; Featured takes turns too", () => {
  const pn = read("Panel.qml"), sh = read("Shelf.qml")
  assert(pn.includes('property bool pinned: false') && pn.includes('readonly property bool canPin: "yielding" in panel') && pn.includes('Binding { target: panel; property: "yielding"; value: root.pinned && root.opened; when: root.canPin }'))
  assert(pn.includes('visible: root.canPin') && pn.includes('onClicked: root.pinned = !root.pinned') && sh.includes('property bool turns: true')) })
t("2.2 mini view: one validated value, off by default; mini shows the picks strip and the categories and no Discover or big cards", () => {
  same([M.miniPref(""), M.miniPref("on"), M.miniPref("off"), M.miniPref("<b>"), M.miniPref(1)], ["", "on", null, null, null])
  const pn = read("Panel.qml"), bw = read("BarWidget.qml")
  assert(pn.includes('readonly property bool mini: hostWidget !== null && hostWidget.mini === "on"') && pn.includes('readonly property bool discoverOn: !mini && front') && pn.includes('readonly property bool gridOn: !mini && section') && pn.includes('visible: root.mini && root.front && root.group === "" && root.catalog !== null'))
  assert(bw.includes('key === "mini" ? Model.miniPref(value)') && pn.includes('root.hostWidget.save("mini", miniPill.modelData)') && pn.includes('root.hostWidget.save("mini", root.mini ? "" : "on")')) })
t("2.1.1 header: the wordmark keeps its proportions and takes only the room beside the buttons", () => {
  const pn = read("Panel.qml")
  assert(pn.includes('readonly property real room: Math.max(Style.space(60), width - headTools.width - Style.space(10))') && pn.includes('width: Math.min(Math.round(Style.space(24) * 480 / 71), Math.round(headRow.room))') && pn.includes('height: Math.round(width * 71 / 480)') && pn.includes('id: headTools')) })
t("2.1 one look: Colour cards, whatever an older version saved; no layout choice left in the panel", () => {
  same([M.layoutOf(""), M.layoutOf("rows"), M.layoutOf("tiles"), M.layoutOf("../x"), M.layoutOf(undefined)], ["cards", "cards", "cards", "cards", "cards"])
  same([M.layoutPref("rows"), M.layoutPref(""), M.layoutPref("x")], ["rows", "", null]); assert(!/setLayout|layoutName|layoutPicture|pickLayout/.test(read("Panel.qml") + read("Discover.qml") + read("Model.js"))); assert(!fs.existsSync(path.join(dir, "assets/layouts"))) })
t("2.0 logo tiles: only a shipped logo gets a tile, from the plugin's own folder; colours are checked hex; hostile files give nothing", () => {
  const ids = JSON.parse(read("assets/icons/index.json")), big = JSON.parse(read("assets/icons-big/index.json")), ic = M.parseIconIndex(read("assets/icons/index.json")), b = M.parseBig(read("assets/icons-big/index.json"))
  for (const i of ids) assert(fs.existsSync(path.join(dir, "assets/icons-big", i + ".png")), i); for (const i of big.full) assert(ids.includes(i), i)
  for (const f of fs.readdirSync(path.join(dir, "assets/icons-big"))) assert(!/install|installer|setup|uninstall/i.test(f), f)
  const e = { kind: "app", id: ids[0] }
  same([M.bigIconFile(b, ic, e), M.bigIconFile(M.parseBig(""), ic, e), M.bigIconFile(b, ic, { kind: "app", id: "no-such-app" }), M.bigIconFile(b, ic, { kind: "theme", id: ids[0] }), M.bigIconFile(b, { "i:../x": true }, { kind: "app", id: "../x" })], ["assets/icons-big/" + ids[0] + ".png", "assets/icons/" + ids[0] + ".png", "", "", ""])
  same([M.parseBig("[").ready, M.parseBig('{"full":"x"}').ready, Object.keys(M.parseBig('{"full":["ok","<b>","../x",7]}').full)], [false, false, ["i:ok"]]); assert(M.isFullLogo(b, { kind: "app", id: big.full[0] }) && !M.isFullLogo(b, { kind: "theme", id: big.full[0] }) && !M.isFullLogo(null, e))
  const c = M.parseColors('{"ok":"1ed25e","bad":"red","<b>":"000000","up":"FFFFFF","long":"1234567","n":7}'); same(Object.keys(c), ["c:ok"]); same([M.logoColor(c, { kind: "app", id: "ok" }), M.logoColor(c, { kind: "theme", id: "ok" }), M.logoColor(c, { kind: "app", id: "bad" }), M.logoColor(null, null)], ["#1ed25e", "", "", ""])
  same([Object.keys(M.parseColors("[1]")).length, Object.keys(M.parseColors("x".repeat(300000))).length], [0, 0]); assert(Object.keys(M.parseColors(read("assets/icon-colors.json"))).length > 1000) })
t("2.0 Discover: the store's page as data, markup stays text, bad ids dropped; logos first, no app twice, no logo = never featured and never first", () => {
  const d = M.parseDiscover(JSON.stringify({ hero: [{ id: "a", label: "<b>NEW</b>\u202e", headline: "x".repeat(300) }, { id: "../x", label: "no" }, { id: "<img>" }, 7], trending: { title: "<i>T</i>", items: [{ id: "b" }, { id: "B!" }, "c", null] }, collections: [{ title: "E", apps: ["a", "b", "no way", 3] }, "x"], themeOfWeek: "../t" }))
  same(d.hero.map((h) => h.id), ["a"]); assert(d.hero[0].label.startsWith("<b>NEW</b>") && !/\u202e/.test(d.hero[0].label) && d.hero[0].headline.length === 90); same([d.trending.title, d.trending.ids, d.collections.length, d.collections[0].ids, d.week], ["<i>T</i>", ["b", "c"], 1, ["a", "b"], ""])
  same([M.parseDiscover("[").hero.length, M.parseDiscover("x".repeat(70000)).hero.length, M.parseDiscover("null").collections.length], [0, 0, 0])
  const A = (id, name) => ({ kind: "app", id, name, nameLow: name.toLowerCase() }), ic = { "i:a": true, "i:c": true, "i:d": true }, list = [A("b", "B"), A("a", "A"), A("a2", "A"), A("c", "C"), A("x", "X"), A("d", "D")], taken = { "a:d": true }
  same(M.logosFirst(list, ic, taken).map((e) => e.id), ["a", "c", "b", "x"]); same(Object.keys(taken).sort(), ["a:a", "a:c", "a:d"]); same(M.logosFirst("x", ic, null), []); same(M.logoCount(list, ic), 3)
  same(M.logosLead(list, ic).map((e) => e.id), ["a", "c", "d", "b", "a2", "x"]); same(M.logosLead(null, ic), []); const allLogo = [A("a", "A"), A("c", "C")]; assert(M.logosLead(allLogo, ic) === allLogo)
  const cat = M.assemble(M.parseCatalog(read("assets/catalog.json")), undefined, null, {}, 1), icons = M.parseIconIndex(read("assets/icons/index.json")), pv = M.parseIconIndex(read("assets/previews/index.json")), p = M.discoverPage(M.parseDiscover(read("assets/discover.json")), cat, icons, pv)
  assert(p.heroes.length >= 3 && p.heroes.every((h) => M.iconFile(icons, h.e) !== "")); const seen = new Set(p.heroes.map((h) => h.e.id))
  for (const s of [p.trending.list, p.essentials.list, p.fresh]) { assert(s.length > 0 && M.iconFile(icons, s[0]) !== ""); let gone = false; for (const e of s) { const has = M.iconFile(icons, e) !== ""; assert(!(has && gone), "a logo after an entry without one: " + e.id); if (!has) gone = true; else { assert(!seen.has(e.id), "twice: " + e.id); seen.add(e.id) } } }
  assert(p.themes.length > 10 && p.themes.every((e) => M.previewFile(pv, e) !== "") && (p.week === "" || p.themes[0].id === p.week))
  const none = M.discoverPage(M.parseDiscover(""), cat, icons, pv); assert(none.heroes.length > 0 && none.heroes.every((h) => M.iconFile(icons, h.e) !== "") && none.trending.list.length === 0); same(M.discoverPage(null, null, icons, pv).heroes, []) })
t("2.0 shelves: whole cards only at every width, a strip of the next one when there are more, never wider than the panel", () => {
  for (let w = 300; w <= 1700; w += 7) for (const [min, gap] of [[340, 24], [88, 12], [196, 10], [140, 10], [370, 10]]) for (const count of [1, 3, 500]) {
    const peek = min > 300 ? 64 : 40, f = M.shelfFit(w, min, gap, peek, count); assert(f.n >= 1 && f.w >= 1); const used = count > f.n ? f.n * f.w + f.n * gap + peek : f.n * f.w + (f.n - 1) * gap; assert(used <= w && used > w - f.n - 1, `${w} ${min} ${count}`); assert(f.n === 1 || f.w >= min, `${w} ${min}`) }
  same([M.shelfFit(0, 100, 10, 26, 5), M.shelfFit(NaN, 100, 10, 26, 5), M.shelfFit(400, 0, 10, 26, 5)], [{ n: 1, w: 0 }, { n: 1, w: 0 }, { n: 1, w: 0 }]) })
t("2.0 pages: the new files are drawing only (no process, no timer, no command, no file read), every text is plain text, a shelf builds only the cards on screen", () => {
  for (const f of ["Discover.qml", "Shelf.qml", "Card.qml", "LogoTile.qml", "GetPill.qml"]) { const s = read(f).replace(/(^|\s)\/\/.*$/mg, "")
    assert(!/\bProcess\b|\bTimer\b|execArgv|\.run\(|FileView|BoundedFile|XMLHttpRequest|http/.test(s), f); same((s.match(/\bText \{/g) || []).length, (s.match(/textFormat: Text\.PlainText/g) || []).length) }
  const sh = read("Shelf.qml"); assert(!/ListView/.test(sh) && sh.includes("readonly property int cells: Math.min(shelf.slides, shelf.fit.n + 2)") && sh.includes("model: reel.cells") && sh.includes("x: slot * reel.pitch - reel.pos") && sh.includes("glide.to = first * pitch") && sh.includes("readonly property var fit: Model.shelfFit(width, least, gap, peek, slides)"))
  assert(read("Card.qml").includes("onClicked: card.picked()") && read("Discover.qml").includes('readonly property var tabs: ["discover", "apps", "themes", "plugins", "myThemes", "saved"]')) })
console.log(`\n${n} checks passed`)
