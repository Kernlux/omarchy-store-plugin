// Maintainer tool: refresh the catalog copy shipped inside the plugin (assets/catalog.json).
// Run from the repository root: node tools/snapshot-catalog.js
// It reads the store app's local catalog on this computer and keeps only what the mini store shows. No network.
const fs = require("fs"), path = require("path"), os = require("os")
const from = path.join(process.env.XDG_CACHE_HOME || path.join(os.homedir(), ".cache"), "omarchy-store", "catalog.json")
const c = JSON.parse(fs.readFileSync(from, "utf8"))
const cut = (s, n) => (typeof s === "string" ? s.replace(/\s+/g, " ").trim().slice(0, n) : "")
const out = {
  generated_at: c.generated_at,
  categories: (c.categories || []).map((k) => ({ id: k.id, name: k.name })),
  featured: { hero: ((c.featured || {}).hero || []).map((h) => ({ app: h.app })), collections: ((c.featured || {}).collections || []).slice(0, 1).map((k) => ({ apps: k.apps })) },
  apps: c.apps.filter((a) => a.archived !== true && a.available !== false).map((a) => ({ added: a.added, added_bulk: a.added_bulk ? true : undefined, stars: a.stars || undefined, reviews: a.reviews || undefined, id: a.id, name: a.name, category: a.category, summary: cut(a.summary, 160), description: cut(a.description, 800), install: { method: (a.install || {}).method, packages: (a.install || {}).packages }, package: { name: (a.package || {}).name, repo: (a.package || {}).repo, size: (a.package || {}).size, updated: cut((a.package || {}).updated, 10), popularity: (a.package || {}).popularity || undefined, votes: (a.package || {}).votes || undefined }, developer: cut(a.developer, 60), license: cut(a.license, 40), version: cut((a.package || {}).version || a.release, 40) })),
  themes: (c.themes || []).filter((t) => t.archived !== true).map((t) => ({ id: t.id, name: t.name, description: cut(t.description, 600), author: cut(t.author, 60), license: cut(t.license, 40), palette: Array.isArray(t.palette) ? t.palette.slice(0, 9) : [], updated: cut(t.updated, 10) || undefined, stars: t.stars || undefined, install_name: cut(t.install_name, 64) || undefined })),
}
const to = path.join(__dirname, "..", "assets", "catalog.json")
fs.writeFileSync(to, JSON.stringify(out) + "\n")
// Model.js names the day this copy was made: a catalog found on a computer is used only when it is at least this new.
const model = path.join(__dirname, "..", "Model.js"), day = String(c.generated_at).slice(0, 10), was = fs.readFileSync(model, "utf8")
if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || !/^var SHIPPED_DAY = "\d{4}-\d{2}-\d{2}"$/m.test(was)) throw new Error("cannot set SHIPPED_DAY")
fs.writeFileSync(model, was.replace(/^var SHIPPED_DAY = "\d{4}-\d{2}-\d{2}"$/m, `var SHIPPED_DAY = "${day}"`))
console.log(`${out.apps.length} apps, ${out.themes.length} themes, ${fs.statSync(to).size} bytes -> assets/catalog.json (catalog of ${out.generated_at})`)
