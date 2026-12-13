// Maintainer tool: refresh the plugin list and the translated app texts shipped inside the plugin
// (assets/plugins.json, assets/translations/<language>.json).
// Run from the repository root: node tools/snapshot-extras.js <dist folder of a local Omarchy Store site checkout>
// It reads files from that folder and the store app's local catalog, and keeps only what the mini store shows. No network.
const fs = require("fs"), path = require("path"), os = require("os")
if (process.argv.length !== 3) { console.error("usage: node tools/snapshot-extras.js <site dist folder>"); process.exit(2) }
const site = process.argv[2], assets = path.join(__dirname, "..", "assets")
const cut = (s, n) => (typeof s === "string" ? s.replace(/\s+/g, " ").trim().slice(0, n) : "")
const ID = /^[a-z0-9][a-z0-9._+-]{0,63}$/

const p = JSON.parse(fs.readFileSync(path.join(site, "plugins.json"), "utf8"))
const plugins = { generated_at: p.generated_at, categories: (p.categories || []).map((c) => ({ id: c.id, name: c.name })),
  plugins: p.plugins.filter((x) => ID.test(x.id)).map((x) => ({ id: x.id, n: cut(x.n, 60), d: cut(x.d, 200), a: cut(typeof x.a === "string" ? x.a.replace(/\s*<[^>]*@[^>]*>/g, "").replace(/\S+@\S+\.\S+/g, "") : "", 60), v: cut(x.v, 24), c: x.c, l: cut(x.l, 40), ok: x.ok === true })) }
fs.writeFileSync(path.join(assets, "plugins.json"), JSON.stringify(plugins) + "\n")
console.log(`${plugins.plugins.length} plugins, ${fs.statSync(path.join(assets, "plugins.json")).size} bytes -> assets/plugins.json`)

const cache = path.join(process.env.XDG_CACHE_HOME || path.join(os.homedir(), ".cache"), "omarchy-store", "catalog.json")
const c = JSON.parse(fs.readFileSync(cache, "utf8"))
const apps = c.apps.filter((a) => a.archived !== true && a.available !== false && ID.test(a.id))
const out = path.join(assets, "translations"); fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(out)
const ready = JSON.parse(fs.readFileSync(path.join(site, "assets-relaunch", "i18n", "manifest.json"), "utf8")).ready
for (const lang of ready) {
  if (!/^[a-z]{2}$/.test(lang)) continue
  const t = JSON.parse(fs.readFileSync(path.join(site, "assets-relaunch", "i18n", lang + ".json"), "utf8")), ui = t.ui || {}, desc = t.desc || {}
  const cats = {}, texts = {}
  for (const k of (c.categories || []).concat(p.categories || [])) if (typeof ui[k.name] === "string") cats[k.id] = cut(ui[k.name], 30)
  for (const a of apps) { const s = cut(ui[a.summary], 160), l = cut(desc[a.id], 420); if (s || l) texts[a.id] = [s, l] }
  const file = path.join(out, lang + ".json")
  fs.writeFileSync(file, JSON.stringify({ cats, apps: texts }) + "\n")
  console.log(`${lang}: ${Object.keys(cats).length} category names, ${Object.keys(texts).length} apps, ${fs.statSync(file).size} bytes`)
}

// The themes the store's Terminal look can wear (the store's curated list), with just the colours the mini store uses.
const vm = require("vm"), sandbox = { window: {} }
vm.runInNewContext(fs.readFileSync(path.join(site, "skins.js"), "utf8"), sandbox)
const HEX = /^#[0-9a-fA-F]{6}$/, pick = (p, k) => (typeof p[k] === "string" && HEX.test(p[k]) ? p[k] : "")
const themes = (sandbox.window.CURATED || []).map((id) => (sandbox.window.SKINS || []).find((t) => t.id === id)).filter((t) => t && ID.test(t.id) && t.palette && pick(t.palette, "background"))
  .map((t) => ({ id: t.id, name: cut(t.name, 40), author: cut(t.author, 60), background: pick(t.palette, "background"), foreground: pick(t.palette, "foreground") || pick(t.palette, "bright_foreground"),
                 accent: pick(t.palette, "accent") || pick(t.palette, "color4"), muted: pick(t.palette, "muted") || pick(t.palette, "dark_foreground") || pick(t.palette, "color8") }))
fs.writeFileSync(path.join(assets, "term-themes.json"), JSON.stringify(themes) + "\n")
console.log(`${themes.length} terminal themes -> assets/term-themes.json`)
