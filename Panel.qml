import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The mini store under the bar button: browse the store's categories or search the whole catalog, read an entry's
// page right here, then open it in the Omarchy Store app or on the web. It wears the store's two looks, Glass and
// Terminal. The catalog is the store app's own local copy, or the copy shipped with this plugin when the app has
// none; it is read only while this menu is open and dropped when it closes. Every piece of text is plain text;
// names and descriptions come from a file and are never markup.
Panel {
  id: root
  moduleName: "kernlux.omarchy-store"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null

  property var catalog: null                // what the mini store shows: catalog + plugins, translated
  property var baseCatalog: null
  property var pluginList: null
  property var translations: null
  property string group: ""                 // "plugins" while the plugin categories are on the front grid
  property string catalogState: "loading"   // loading, ready, missing
  property string query: ""
  property string section: ""               // the open category; empty on the front page
  property string sectionTitle: ""
  property var sectionList: []
  // New Apps: the whole list, and what it is narrowed to ("" = all)
  property var freshAll: []
  property string freshCat: ""
  property string freshDay: ""
  property string freshCatName: ""
  property string freshMenu: ""             // which drop-down is open: "cat", "day" or ""
  // Lives here, not in the clicked row: choosing closes the drop-down, which destroys that row.
  function pickChoice(isCat, value, name) {
    if (isCat) { freshCatName = name; pickFresh(value, freshDay) } else pickFresh(freshCat, value)
    freshMenu = ""
  }
  readonly property bool freshView: section === "new" && query === "" && !entry && !showHelp && !showUpdates && !showSettings
  function pickFresh(cat, day) {
    if (cat !== freshCat && day !== "" && Model.freshFilter(freshAll, cat, day).length === 0) day = ""   // that day has nothing in the new category
    freshCat = cat; freshDay = day
    sectionList = Model.freshFilter(freshAll, cat, day)
    cursor = 0
  }
  // "13 Dec" in the chosen language
  function dayLabel(day) {
    var d = Model.dayParts(day)
    return d ? new Date(d.year, d.month - 1, d.day).toLocaleDateString(Qt.locale(hostWidget ? hostWidget.language : "en"), "d MMM") : ""
  }
  property int cursor: 0
  property var entry: null                  // the app or theme whose page is open
  property int action: 0                    // the highlighted button on that page
  property bool appInstalled: false
  property bool showUpdates: false          // the list of waiting updates is open
  property bool showSettings: false         // language and version
  // The small menu behind a right click on the bar button: the store app, the mini store, turn this plugin off
  property bool showMenu: false
  property bool menuWanted: false
  property bool menuAsk: false               // "Turn it off?" is showing
  property int menuChoice: 0                 // in that question: 0 = Cancel (where the keyboard starts), 1 = Turn off
  readonly property var menuRows: ["open", "menuMini", "turnOff"]
  function openMenu() {
    if (opened) { goHome(); showMenu = true; menuAsk = false; cursor = 0 }
    else { menuWanted = true; open() }
  }
  function menuRun(id) {
    if (id === "open") launch("store")
    else if (id === "menuMini") { showMenu = false; cursor = 0 }
    else if (id === "turnOff") { menuChoice = 0; menuAsk = true }
  }
  // The answer to "Turn it off?". Omarchy's own command does it; the bar button is gone a moment later.
  function menuAnswer(yes) {
    var host = hostWidget
    menuAsk = false
    if (!yes || !host) return
    host.turnOff()
    root.close()
  }

  // My themes: every theme on this computer, and inside one, the picture it starts with (MyThemes.qml draws it)
  property bool showMine: false
  property string mineTheme: ""             // the theme whose pictures are open
  property string minePick: ""              // the picture chosen there
  property bool mineAsk: false              // "Remove this theme?" is showing
  property var mine: Model.parseMyThemes("")
  property var mineNow: null                // what was just put on the desktop from here: { name, key }
  property var mineGone: ({})               // themes just removed from here
  readonly property var mineList: showMine ? Model.myThemeList(mine, catalog ? catalog.items : [], mineNow, mineGone) : []
  readonly property var mineOpen: mineTheme !== "" ? Model.myTheme(mineList, mineTheme) : null
  readonly property var mineActions: {
    var t = mineOpen, a = []
    if (!t) return a
    var w = Model.wallOf(t, minePick)
    if (t.current) { if (w) a.push({ id: "use", word: w.key === t.start ? "mineShowing" : "mineUse", done: w.key === t.start }) }
    else a.push({ id: "use", word: w ? "mineApplyWith" : "applyTheme", done: false })
    if (t.entry) a.push({ id: "page", word: "mineAbout", done: false })
    if (t.removable) a.push({ id: "remove", word: "mineRemove", done: false })   // last, never the highlighted one
    return a
  }
  // ---- The panel's size: drag the grip in its corner. Wider = the panel; taller = more of the list or a bigger card.
  readonly property var savedSize: Model.parseSize(hostWidget ? hostWidget.size : "")
  property bool sizing: false
  property real liveW: 0
  property real liveH: 0
  readonly property real unit: Style.space(100) / 100
  readonly property real wideW: (sizing ? liveW : savedSize.w) * unit       // 0 = the usual width
  readonly property real stretch: (sizing ? liveH : savedSize.h) * unit    // extra height for the open page
  // ---- Room on the screen. The panel never reaches into the space a dock keeps free at the bottom (the compositor's
  // own "reserved" numbers for this screen, which the shell already holds; nothing is run to get them).
  readonly property var hyprMon: panel.screen ? Hyprland.monitorFor(panel.screen) : null
  readonly property real dockRoom: {
    var r = hyprMon && hyprMon.lastIpcObject ? hyprMon.lastIpcObject.reserved : null
    if (!r || r.length < 4) return 0
    var b = Number(r[3]) || 0
    if (panel.barPos === "bottom") b = Math.max(0, b - panel.barThickness)
    return Math.max(0, Math.min(b, Style.space(400)))
  }
  // A bar at the side: the shell places the panel beside the button and only keeps its own margin to the screen
  // edge, so the margin grows by the dock's space (see the panel below). A bar on top: the panel hangs from the bar
  // and is simply not allowed to be taller than the room above the dock.
  readonly property bool sideBar: panel.barPos === "left" || panel.barPos === "right"
  readonly property real roomH: panel.availableCardHeight > 0 ? Math.max(Style.space(300), panel.availableCardHeight - (sideBar ? 0 : dockRoom)) : 0
  // What the open page may take: the room on the screen less everything around the page (header, search, footer).
  property real aroundH: Style.space(330)
  readonly property real fullPageH: roomH > 0 ? Math.max(Style.space(240), roomH - panel.verticalContentInset - aroundH) : Style.space(540)
  // Discover opens at the full room. Dragging the grip up makes it shorter, and it follows the hand; it cannot grow
  // past the room (the dock, the screen edge).
  readonly property real pageH: Math.max(Style.space(240), fullPageH + Math.min(0, stretch))
  // Measured only when the layout has settled (the column reports its new height), never while the grip is dragged:
  // a measurement taken mid-change would be wrong and make the panel jump.
  function remeasure() { var d = discoverLoader.item; if (d && root.discoverOn && root.opened && !root.sizing) measureAround(d.pageNow) }
  function measureAround(pageHeight) { var a = column.implicitHeight - pageHeight; if (a > 0 && Math.abs(a - aroundH) > 0.5) aroundH = a }
  // Newer shells ease the panel's height; while dragging it has to follow at once. Older shells have no such switch.
  function easeHeight(on) { if (panel.heightLive !== undefined) panel.heightLive = on }
  function sizeStart() { liveW = savedSize.w > 0 ? savedSize.w : 464; liveH = savedSize.h; sizing = true; easeHeight(false) }
  function sizeTo(w, h) { var p = Model.parseSize(Model.clampSize(w / unit, h / unit)); liveW = p.w; liveH = p.h }
  function sizeEnd() { if (!sizing) return; var s = Model.clampSize(liveW, liveH); if (hostWidget) hostWidget.save("size", s === "464x0" ? "" : s); sizing = false; easeHeight(root.opened); Qt.callLater(root.remeasure) }
  function sizeReset() { sizing = false; if (hostWidget) hostWidget.save("size", "") }

  // My themes has two tabs, Themes and Screensavers, and the themes show as cards to move through or as the list.
  property string mineTab: "themes"
  readonly property bool mineCards: (hostWidget ? hostWidget.mview : "") !== "list"
  property var saverIds: ({})               // the store's screensaver plugins, shipped with this plugin
  property var savers: Model.parseSavers("", null)
  property string saverNow: ""              // the screensaver just chosen from here
  readonly property var saverList: showMine && mineTab === "savers" ? Model.saverList(savers, saverNow) : []
  function setMineTab(tab) { if (tab === "themes" || tab === "savers") { mineTab = tab; cursor = 0 } }
  function setMineView(view) { if (hostWidget) hostWidget.save("mview", view === "list" ? "list" : "") ; cursor = 0 }
  function saverUse(id) {
    var args = Model.saverArgs(savers, id), host = hostWidget
    if (!args || !host) return
    for (var i = 0; i < saverList.length; i++) if (saverList[i].id === id && saverList[i].on) return
    host.useSaver(args)
    saverNow = id
  }
  function saverPreview() { if (hostWidget && savers.own) hostWidget.previewSaver() }
  function saverSettings(id) {
    var host = hostWidget, found = false
    for (var i = 0; i < savers.list.length; i++) if (savers.list[i].id === id && savers.list[i].panel) found = true
    if (!found || !host) return
    host.saverSettings(id)
    root.close()
  }
  function findSavers() { goHome(); filterInput.text = "screensaver"; cursor = 0 }
  function openMine() { goHome(); showMine = true }
  function openMineTheme(name) { var t = Model.myTheme(mineList, name); if (t) { mineAsk = false; minePick = t.first; mineTheme = t.name } }
  function pickWall(key) { if (mineOpen && Model.wallOf(mineOpen, key)) minePick = key }
  // A theme, and the picture it starts with, go to Omarchy's own commands as checked names (see BarWidget.useTheme).
  function mineApply(name, key) {
    var t = Model.myTheme(mineList, name), host = hostWidget
    if (!t || !host) return
    var w = Model.wallOf(t, key)
    if (t.current && (!w || w.key === t.start)) return
    host.useTheme(t.name, w ? w.key : "")
    mineNow = { name: t.name, key: w ? w.key : t.start }
    if (Model.themeArg(t.name) !== "") appliedTheme = t.name
  }
  function mineRun(id) {
    var t = mineOpen
    if (!t) return
    if (id === "use") mineApply(t.name, minePick)
    else if (id === "page") { var e = t.entry; showMine = false; mineTheme = ""; openEntry(e) }
    else if (id === "remove" && t.removable) mineAsk = true
  }
  // The answer to "Remove this theme?". Only a theme you installed, never the one in use, never one of Omarchy's own.
  function mineAnswer(yes) {
    var t = mineOpen, host = hostWidget
    mineAsk = false
    if (!yes || !t || !t.removable || !host) return
    var gone = {}
    for (var k in mineGone) gone[k] = true
    gone["t:" + t.name] = true
    host.removeTheme(t.name)
    mineTheme = ""
    mineGone = gone
  }
  property var icons: ({})                  // ids of the app icons shipped with this plugin
  property var previews: ({})               // ids of the theme previews shipped with this plugin
  property var tones: ({})                  // icons that need a plate behind them (Model.parseTones)
  function entryPlate(e) { return Model.iconFile(icons, e) === "" ? "" : Model.iconPlate(tones, e, light) }
  property bool showHelp: false             // the Store Helper is open
  property string helpQuery: ""
  readonly property var help: showHelp ? Model.helperAnswer(helpQuery, catalog ? catalog.items : []) : null

  // Saved (the heart) and recently viewed. Both are kept with the look and language; recently viewed is written
  // once, when the mini store closes.
  property var shots: ({})                  // ids of the app screenshots shipped with this plugin
  property var dates: ({})                  // the day undated themes last changed, shipped with this plugin
  readonly property string favs: hostWidget ? hostWidget.favs : ""
  property string recent: ""
  property string shelf: "featured"         // the tab of the front page's strip: featured, saved or recent
  readonly property var favItems: catalog && favs !== "" ? Model.itemsFor(catalog.items, Model.parseKeys(favs, Model.MAX_FAVS)) : []
  readonly property var recentItems: catalog && recent !== "" ? Model.itemsFor(catalog.items, Model.parseKeys(recent, Model.MAX_RECENT)) : []
  readonly property var featuredItems: catalog ? Model.featuredPicks(catalog.featured, icons) : []
  readonly property var shelfItems: !catalog ? [] : shelf === "saved" ? favItems : shelf === "recent" ? recentItems : featuredItems
  function isFav(e) { return Model.hasKey(favs, Model.keyOf(e)) }
  function toggleFav(e) { if (hostWidget && e) hostWidget.save("favs", Model.toggleKey(favs, Model.keyOf(e), Model.MAX_FAVS)) }
  function openEntry(e) { if (e) { action = 0; entry = e } }
  onEntryChanged: { pageFlick.contentY = 0; if (entry) recent = Model.pushKey(recent, Model.keyOf(entry), Model.MAX_RECENT) }
  // The whole list behind one tab of the strip.
  function openShelf(id) {
    var name = id === "saved" ? "saved" : id === "recent" ? "recent" : "featured"
    sectionList = name === "saved" ? favItems : name === "recent" ? recentItems : featuredItems
    freshAll = []; freshCat = ""; freshDay = ""; freshCatName = ""; freshMenu = ""
    sectionTitle = tr(name)
    section = name
    cursor = 0
  }
  readonly property var similar: entry && catalog ? Model.similar(catalog.items, entry, 5) : []
  property var pluginIcons: ({})            // ids of the plugin icons shipped with this plugin
  // 2.0: the logo tiles, the three layouts and the Discover page
  property var big: Model.parseBig("")       // the logos prepared for the tiles, shipped with this plugin
  property var colors: ({})                 // the measured colour of each logo, shipped with this plugin
  property var disc: Model.parseDiscover("") // what the store's Discover page showed when this plugin was released
  readonly property string layout: Model.layoutOf(hostWidget ? hostWidget.layout : "")
  readonly property var discover: catalog ? Model.discoverPage(disc, catalog, icons, previews) : null
  function bigFile(e) { return Model.bigIconFile(big, icons, e) }
  function fullLogo(e) { return Model.isFullLogo(big, e) }
  function pictureOf(e) { var f = e && e.kind === "theme" ? Model.previewFile(previews, e) : Model.shotFile(shots, e); return f === "" ? "" : Qt.resolvedUrl(f) }
  // A card's colour comes from its logo: the same hue, only darker (paler on a light look), so it never turns to mud.
  function tone(e) { var c = Model.logoColor(colors, e); return c !== "" ? Qt.color(c) : accent }
  function cardA(e) { var c = tone(e); return light ? Qt.hsva(c.hsvHue, Math.min(c.hsvSaturation, 0.30), 0.98, 1) : Qt.hsva(c.hsvHue, Math.min(Math.max(c.hsvSaturation, 0.55), 0.80), 0.56, 1) }
  function cardB(e) { var c = tone(e); return light ? Qt.hsva(c.hsvHue, Math.min(c.hsvSaturation, 0.12), 1, 1) : Qt.hsva(c.hsvHue, Math.min(Math.max(c.hsvSaturation, 0.55), 0.85), 0.26, 1) }
  // The full list behind a shelf of the Discover page.
  function openList(title, items) {
    sectionList = items
    freshAll = []; freshCat = ""; freshDay = ""; freshCatName = ""; freshMenu = ""
    sectionTitle = title
    section = "shelf"
    cursor = 0
  }
  function discoverLoaderItem() { return discoverLoader.item }
  function openPlugins() { goHome(); group = "plugins"; cursor = 0 }
  // Mini view: the small store without the big pictures (the picks strip, the categories, plain lists), for
  // whoever wants a small panel. Chosen in Settings, remembered.
  readonly property bool mini: hostWidget !== null && hostWidget.mini === "on"
  readonly property bool discoverOn: !mini && front && group === "" && catalog !== null
  // A category of apps is a grid of tiles or cards in those layouts; rows (and every mixed list) stay a list.
  readonly property bool gridOn: !mini && section !== "" && query === "" && !showHelp && shown.length > 0 && (shown[0].kind === "app" || shown[0].kind === "theme")
  readonly property var seeCards: gridOn ? shown.map(function(e, i) { return { key: String(i), title: e.name, sub: e.summary || "", pic: e.kind === "app" ? "" : String(pictureOf(e)).replace(/^file:\/\//, ""), art: "", entry: e, tile: e.kind === "app", marked: false, markWord: "", buttons: [{ id: "main", word: e.kind === "app" ? "get" : "view", primary: true }] } }) : []
  readonly property int gridCols: 1

  function entryFile(e) { return Model.iconFile(icons, e) || Model.pluginIconFile(pluginIcons, e) || Model.previewFile(previews, e) }

  readonly property int count: hostWidget ? hostWidget.count : 0
  readonly property var updates: hostWidget ? hostWidget.updates : []
  readonly property bool front: !listing && !entry && !showUpdates && !showSettings && !showHelp && !showMine && !showMenu
  readonly property var sections: catalog ? (group === "plugins" ? catalog.pluginSections : catalog.sections) : []
  readonly property string language: hostWidget ? hostWidget.language : "en"
  readonly property string translationFile: Model.translationFile(language)
  onTranslationFileChanged: { translations = null; translationsOf = ""; assemble() }

  function tr(key) { return hostWidget ? hostWidget.tr(key) : key }
  function trn(key, n) { return hostWidget ? hostWidget.trn(key, n) : key }
  readonly property bool listing: query !== "" || section !== ""
  // Sorting: a drop-down above category lists and search results. The choice is kept with the look and language.
  readonly property string sort: hostWidget ? hostWidget.sort : ""
  property bool sortOpen: false
  readonly property bool sortView: listing && !entry && !showHelp && !showUpdates && !showSettings && !freshView && (query !== "" || section !== "featured")
  // Lives here, not in the clicked row: choosing closes the drop-down, which destroys that row.
  function pickSort(mode) { if (hostWidget) hostWidget.setSort(mode); sortOpen = false; cursor = 0 }
  function sortName(mode) { return mode === "new" ? tr("sortNew") : mode === "popular" ? tr("sortPopular") : mode === "name" ? tr("sortName") : query !== "" ? tr("sortMatch") : tr("sortStore") }
  readonly property var listed: showHelp ? (help ? help.items : []) : query !== "" ? Model.search(catalog ? catalog.items : [], query, sortView && (sort !== "" || show !== "") ? 400 : 60) : sectionList
  // Show: a second drop-down that narrows the list (installed, not installed, one source, verified plugins).
  property string show: ""
  property bool showOpen: false
  readonly property var showChoices: sortView ? Model.showChoices(listed, installed, themes) : []
  readonly property string showOn: { for (var i = 0; i < showChoices.length; i++) if (showChoices[i].id === show) return show; return "" }
  readonly property var filtered: showOn !== "" ? Model.showFilter(listed, showOn, installed, themes) : listed
  readonly property var shown: sortView && sort !== "" ? Model.sortItems(filtered, sort) : filtered
  function toggleTool(which) { var s = which === "sort" && !sortOpen, f = which === "show" && !showOpen; sortOpen = s; showOpen = f }
  function pickShow(mode) { show = Model.showMode(mode); showOpen = false; cursor = 0 }
  function showName(mode) { return mode === "installed" ? tr("installed") : mode === "missing" ? tr("showMissing") : mode === "official" ? tr("showOfficial") : mode === "aur" ? tr("showAur") : mode === "verified" ? tr("showVerified") : tr("showAll") }
  // Where the catalog comes from. The catalogs found on this computer are read one after the other: the store
  // app's own, then the one Refresh fetched. The newer of the two is used if it is at least as new as the copy
  // shipped with this plugin; otherwise the shipped copy is.
  readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")
  readonly property string appCatalogPath: cacheHome + "/omarchy-store/catalog.json"
  readonly property string ownCatalogPath: cacheHome + "/omarchy-store-plugin/catalog.json"
  readonly property string shippedCatalogPath: Qt.resolvedUrl("assets/catalog.json").toString().replace(/^file:\/\//, "")
  property string stage: "app"              // app, own, then shipped
  property var found: null
  property int reads: 0
  // Refresh, for people without the desktop app: one download of the store's catalog, started only by a click.
  property bool appChecked: false
  property bool refreshing: false
  property string refreshState: ""          // "", done, failed
  property bool refreshHelp: false
  readonly property bool canRefresh: appChecked && !appInstalled
  function refresh() { if (canRefresh && !refreshing) { refreshState = ""; refreshing = true } }
  function refreshed(ok) { refreshState = ok ? "done" : "failed"; if (ok) { found = null; stage = "app"; reads++ } refreshing = false }
  // Themes on this computer, and the one in use
  property var themes: Model.parseThemes("")
  property string appliedTheme: ""
  readonly property string themeHere: Model.themeName(themes, entry)
  readonly property bool themeCurrent: themeHere !== "" && (appliedTheme !== "" ? appliedTheme : themes.current) === themeHere

  // ---- The look: Glass (the store's own night colours, soft cards) or Terminal (your theme, monospace, keycaps) ----
  readonly property bool glass: (hostWidget ? hostWidget.look : "glass") !== "terminal"
  readonly property var worn: Model.parseWear(hostWidget ? hostWidget.wear : "")
  // null = Terminal in the desktop's own theme: the shell's colours and its own popup background.
  readonly property var pal: Model.palette(glass ? "glass" : "terminal", hostWidget ? hostWidget.shade : "glass", worn)
  readonly property color fg: pal ? pal.fg : root.barForeground
  readonly property color accent: pal ? pal.accent : Commons.Color.accent
  readonly property color accentInk: pal ? pal.ink : Model.ink(String(Commons.Color.accent))
  readonly property bool frosted: glass && Commons.Color.popups.background.a < 0.99
  readonly property color surface: pal ? pal.bg1 : Commons.Color.popups.background
  readonly property bool light: pal ? pal.light : false
  readonly property string iconFamily: root.bar ? root.bar.fontFamily : Style.font.family
  readonly property string family: glass ? "sans-serif" : iconFamily
  readonly property real radius: glass ? Style.space(12) : Style.space(3)
  function tint(alpha) { return Qt.rgba(fg.r, fg.g, fg.b, alpha) }
  function glow(alpha) { return Qt.rgba(accent.r, accent.g, accent.b, alpha) }

  function open() { root.controller.show() }
  function close() { root.controller.hide() }
  // The pin: the mini store stays open while you work in other windows. It uses the shell's own "step aside" mode of
  // a panel (only the card takes clicks, a click elsewhere reaches the window under it and closes nothing). Shells
  // without that mode show no pin. The bar button, Escape or the pin itself close it as always.
  property bool pinned: false
  readonly property bool canPin: "yielding" in panel
  Binding { target: panel; property: "yielding"; value: root.pinned && root.opened; when: root.canPin }

  function reset() { section = ""; sectionTitle = ""; sectionList = []; freshAll = []; freshCat = ""; freshDay = ""; freshCatName = ""; freshMenu = ""; sortOpen = false; showOpen = false; show = ""; cursor = 0 }

  onOpenedChanged: {
    filterInput.text = ""
    query = ""
    entry = null
    showUpdates = false
    showSettings = false
    showMine = false; mineTheme = ""; minePick = ""; mineAsk = false; mineTab = "themes"
    showMenu = opened && menuWanted; menuWanted = false; menuAsk = false; menuChoice = 0
    if (checkState !== "running" && checkState !== "newer") checkState = ""
    reset()
    group = ""
    show = ""; shelf = "featured"; refreshHelp = false; refreshState = ""; refreshing = false
    if (opened) { Hyprland.refreshMonitors(); recent = hostWidget ? hostWidget.recent : ""; pluginsWanted = pluginsNeeded; pluginsKept = pluginsRead; warm = shippedReads >= 10; if (!warm) shippedReads = 0 }
    else {
      if (hostWidget && recent !== hostWidget.recent) hostWidget.save("recent", recent)
      // What was read stays until the shell restarts, so the next opening is instant. Every opening still reads
      // the catalog files again and takes a new one over if it changed (see applyCatalog).
      pluginsWanted = false; catalogState = baseCatalog ? "ready" : "loading"; stage = "app"; found = null; appInstalled = false; appChecked = false
      api = Model.parseApi(""); apiFromHome = false; base = Model.parseBase(""); removeOk = ""; installed = Model.parseInstalled("")
      themes = Model.parseThemes(""); appliedTheme = ""
      mine = Model.parseMyThemes(""); mineNow = null; mineGone = ({}); savers = Model.parseSavers("", null); saverNow = ""
    }
  }
  onQueryChanged: { cursor = 0; entry = null; sortOpen = false; showOpen = false; if (query !== "") { showUpdates = false; showSettings = false; showMine = false; mineTheme = ""; mineAsk = false; showMenu = false; menuAsk = false } }

  // The small lists shipped with the plugin (logos, pictures, screenshots, theme days, plugin count) are read once.
  property int shippedReads: 0
  property bool warm: false
  property bool pluginsKept: false
  property string translationsOf: ""
  // A catalog text that was already read is not worked through again.
  property var memo: ({})
  function parseOnce(text) {
    var mark = Model.stamp(text), had = memo["s:" + stage]
    if (had && had.mark === mark) return had.result
    var r = Model.parseCatalog(text)
    memo["s:" + stage] = { mark: mark, result: r }
    return r
  }
  function applyCatalog(text) {
    var r = parseOnce(text)
    if (stage === "app") { found = r.valid ? r : null; Qt.callLater(function() { if (root.opened && root.stage === "app") root.stage = "own" }); return }
    if (stage === "own") {
      r = Model.newer(found, r)
      found = null
      if (!Model.fresh(r)) { Qt.callLater(function() { if (root.opened && root.stage === "own") root.stage = "shipped" }); return }   // nothing new enough here: the shipped copy
    }
    if (r.valid && r === baseCatalog && catalog !== null) { catalogState = "ready"; return }   // the one already shown
    baseCatalog = r.valid ? r : null
    catalogState = r.valid ? "ready" : "missing"
    assemble()
  }

  property bool pluginsRead: false
  property int pluginTotal: 0
  // The long plugin list (thousands of entries) is read only once something needs it: a search, the Plugins
  // shelf, the helper, or a saved or recently viewed plugin. The front page shows its number from a tiny file.
  readonly property bool pluginsNeeded: query !== "" || group !== "" || showHelp || (entry !== null && entry.kind === "plugin") || Model.hasPluginKey(favs) || Model.hasPluginKey(recent)
  property bool pluginsWanted: false
  onPluginsNeededChanged: if (pluginsNeeded) pluginsWanted = true
  function assemble() { catalog = Model.assemble(baseCatalog, pluginsRead ? pluginList : undefined, translations, dates, pluginTotal) }

  function sectionName(s) {
    return s.id === "featured" ? root.tr("featured") : s.id === "new" ? root.tr("newApps") : s.id === "themes" ? root.tr("themes") : s.id === "plugins" ? root.tr("plugins") : s.name
  }

  function openSection(index) {
    var s = sections[index]
    if (!s) return
    if (s.id === "plugins") { group = "plugins"; cursor = 0; return }
    // a category opens with its logos leading; New Apps stays newest first
    sectionList = s.id === "featured" ? featuredItems : s.id === "new" || s.id === "themes" ? Model.sectionItems(catalog, s.id) : Model.logosLead(Model.sectionItems(catalog, s.id), icons)
    freshAll = s.id === "new" ? sectionList : []; freshCat = ""; freshDay = ""; freshCatName = ""; freshMenu = ""
    sectionTitle = sectionName(s)
    section = s.id
    cursor = 0
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.hostWidget || root, direction)
    return false
  }

  function move(dx, dy) {
    if (showMenu) {
      if (menuAsk) menuChoice = Math.max(0, Math.min(1, menuChoice + dx + dy))
      else cursor = Math.max(0, Math.min(menuRows.length - 1, cursor + dy))
      return
    }
    if (showSettings) { if (dx < 0) back(); return }
    if (showMine) {
      if (mineOpen) {
        var walls = mineOpen.walls, at = 0
        for (var w = 0; w < walls.length; w++) if (walls[w].key === minePick) at = w
        if (walls.length > 0 && !mineAsk) minePick = walls[Math.max(0, Math.min(walls.length - 1, at + dx + dy * 4))].key
      } else if (mineTab === "savers") { if (saverList.length > 0) cursor = Math.max(0, Math.min(saverList.length - 1, cursor + dx + dy)) }
      else if (mineList.length > 0) { cursor = Math.max(0, Math.min(mineList.length - 1, cursor + dx + dy * (mineCards ? 1 : 2))); if (mineLoader.item) mineLoader.item.reveal(cursor) }
      return
    }
    if (showHelp && !entry) { if (shown.length > 0) cursor = Math.max(0, Math.min(shown.length - 1, cursor + dy)); return }
    if (showUpdates) {
      if (dx < 0) { back(); return }
      if (updates.length > 0) cursor = Math.max(0, Math.min(updates.length - 1, cursor + dy))
    } else if (entry) {
      action = Math.max(0, Math.min(actions.length - 1, action + dx + dy))
    } else if (listing) {
      if (dx < 0 && query === "" && !(gridOn && cursor > 0)) { back(); return }
      if (shown.length > 0) cursor = Math.max(0, Math.min(shown.length - 1, cursor + dy * gridCols + (gridOn ? dx : 0)))
    } else if (discoverOn) {
      if (discoverLoader.item) discoverLoader.item.move(dx, dy)
    } else if (sections.length > 0) {
      cursor = Math.max(0, Math.min(sections.length - 1, cursor + dx + dy * 2))
    }
  }

  function activate(index) {
    if (showMenu) { if (menuAsk) menuAnswer(menuChoice === 1); else menuRun(menuRows[index]); return }
    if (showSettings) return
    if (showMine) {
      if (!mineOpen && mineTab === "savers") { if (saverList[index]) saverUse(saverList[index].id) }
      else if (!mineOpen) {
        // cards: Enter puts the theme in the middle on the desktop (the one in use opens its pictures); list: opens it
        var mt = mineList[index]
        if (mt && mineCards && !mt.current) mineApply(mt.name, "")
        else if (mt) openMineTheme(mt.name)
      }
      else if (!mineAsk && mineActions.length > 0 && mineActions[0].id === "use") mineRun("use")
      return
    }
    if (showHelp && !entry) { if (shown[index]) { cursor = index; action = 0; entry = shown[index] } return }
    if (showUpdates) { launch("updates"); return }
    if (entry) { run(actions[action]); return }
    if (discoverOn) { if (discoverLoader.item) discoverLoader.item.activate(); return }
    if (!listing) { openSection(index); return }
    if (shown[index]) { cursor = index; action = 0; entry = shown[index] }
  }

  // The front page, from anywhere: a click on the Omarchy Store wordmark.
  function goHome() { showHelp = false; helpQuery = ""; filterInput.text = ""; entry = null; showUpdates = false; showSettings = false; showMine = false; mineTheme = ""; mineAsk = false; showMenu = false; menuAsk = false; group = ""; reset() }
  function openHelp() { goHome(); showHelp = true }

  // What an entry's page offers: wear it (a theme with colours), open it in the store app, open it on the web.
  // What the installed desktop app accepts from this plugin, and the packages on this computer (asked only then)
  property var api: Model.parseApi("")
  property var installed: Model.parseInstalled("")
  readonly property bool handsOff: appInstalled && (api.install || api.update || api.remove)
  property var base: Model.parseBase("")   // Omarchy's own package lists: what is part of the system (never removable)
  // With a desktop app that answers `--can-remove`, Remove waits for its yes for exactly this app.
  readonly property string removeAsk: handsOff ? Model.removeCandidate(api, installed, entry, base) : ""
  property string removeOk: ""
  onRemoveAskChanged: removeOk = ""
  readonly property var handOffs: handsOff ? Model.handOffs(api, installed, updates, entry, base, removeOk) : []
  readonly property string onComputer: entry && entry.kind === "theme" ? (themes.known ? (themeHere !== "" ? "yes" : "no") : "") : Model.isInstalled(installed, entry)
  readonly property var actions: (themeHere !== "" ? ["apply"] : []).concat(entry && Model.wearOf(entry) !== "" ? ["wear"] : []).concat(handOffs.filter(function(a) { return a !== "remove" }))
    .concat(appInstalled ? ["openApp", "openWeb"] : ["openWeb"]).concat(handOffs.indexOf("remove") !== -1 ? ["remove"] : [])   // Remove comes last and is never the highlighted button
  readonly property bool wearing: entry !== null && worn !== null && !glass && entry.kind === "theme" && worn.id === entry.id

  function run(name) {
    if (name === "wear") { if (hostWidget && entry) { hostWidget.save("wear", Model.wearOf(entry)); hostWidget.setLook("terminal") } }
    else if (name === "apply") { if (hostWidget && themeHere !== "" && !themeCurrent) { hostWidget.applyTheme(themeHere); appliedTheme = themeHere } }
    else if (name === "openApp") openInApp()
    else if (name === "openWeb") openWeb()
    else if (Model.handOff(name) !== "") {
      var host = hostWidget, id = entry ? entry.id : ""
      if (!host || id === "") return
      host.handOff(name, id)
      root.close()
    }
  }

  // The list of all themes, from Settings.
  function openThemes() {
    goHome()
    for (var i = 0; i < sections.length; i++) if (sections[i].id === "themes") { openSection(i); return }
  }

  function openUpdates() { filterInput.text = ""; entry = null; reset(); showSettings = false; showUpdates = true }
  function openSettings() { goHome(); showSettings = true }

  function back() {
    if (freshView && freshMenu !== "") freshMenu = ""
    else if (sortOpen) sortOpen = false
    else if (showOpen) showOpen = false
    else if (refreshHelp) refreshHelp = false
    else if (showMenu && menuAsk) menuAsk = false
    else if (showMenu) root.close()
    else if (showSettings) showSettings = false
    else if (showMine && mineAsk) mineAsk = false
    else if (showMine && mineTheme !== "") mineTheme = ""
    else if (showMine) { showMine = false; cursor = 0 }
    else if (showHelp && entry) entry = null
    else if (showHelp && helpQuery !== "") filterInput.text = ""
    else if (showHelp) showHelp = false
    else if (showUpdates) { showUpdates = false; cursor = 0 }
    else if (entry) entry = null
    else if (query !== "") filterInput.text = ""
    else if (section !== "") leaveSection()
    else if (group !== "") { group = ""; cursor = Math.max(0, sections.length - 1) }
    else root.close()
  }

  // Back on the front page, the cursor rests on the category just left.
  function leaveSection() {
    var was = section
    reset()
    for (var i = 0; i < sections.length; i++) if (sections[i].id === was) cursor = i
  }

  function launch(view) {
    if (!hostWidget) return
    root.close()
    hostWidget.launch(view)
  }

  function openInApp() {
    if (!entry || !hostWidget) return
    var kind = entry.kind, id = entry.id
    root.close()
    hostWidget.openInApp(kind, id)
  }

  // A More or Community page. Lives here, not in the pill: closing the panel destroys the pill that was clicked.
  function openLink(id) {
    var host = hostWidget
    if (!host) return
    host.openLink(id)
    root.close()
  }

  function openWeb() {
    if (!entry || !hostWidget) return
    var kind = entry.kind, id = entry.id
    root.close()
    hostWidget.openPage(kind, id)
  }

  // An app's information rows: where it comes from, its package, size and last update.
  function info(e) {
    var out = []
    if (!e || e.kind !== "app") return out
    var src = e.method === "aur" ? root.tr("srcAur") : e.method === "omarchy" ? root.tr("srcOmarchy") : e.method === "pacman" ? (Model.official(e) ? root.tr("srcArch").arg(e.repo) : root.tr("srcRepo").arg(e.repo !== "" ? e.repo : "pacman")) : ""
    if (src !== "") out.push([root.tr("source"), src])
    if (e.pkg !== "") out.push([root.tr("package"), e.pkg])
    if (e.size !== "") out.push([root.tr("size"), e.size])
    if (e.updated !== "") out.push([root.tr("updated"), e.updated])
    return out
  }
  // One plain sentence on what that source means for trust. Facts from the catalog, not the store's live check.
  function trust(e) {
    if (!e || e.kind !== "app") return ""
    return e.method === "aur" ? root.tr("safeAur") : e.method === "omarchy" ? root.tr("safeOmarchy") : Model.official(e) ? root.tr("safeArch") : ""
  }

  // A click on the developer's name on a page: everything by that developer, like the developer page of the store.
  function openDeveloper(name) {
    var q = Model.devQuery(name)
    if (q === "") return
    goHome()
    filterInput.text = q
    cursor = 0
  }
  // The facts line in three parts, so the developer's name can be clicked: before it, the name, after it.
  function factsParts(e) {
    var pre = [e.kind === "theme" ? root.tr("themes") : e.kind === "plugin" ? root.tr("plugins") + ": " + e.tag : e.tag].filter(function(s) { return s !== "" }), post = []
    if (e.license !== "") post.push(e.license)
    if (e.version !== "") post.push(e.version)
    if (e.kind === "plugin") post.push(e.verified ? root.tr("verified") : root.tr("unverified"))
    return { pre: pre.join("  \u00b7  "), by: e.by !== "" ? root.tr("by").arg(e.by) : "", post: post.join("  \u00b7  ") }
  }
  function facts(e) {
    var out = [e.kind === "theme" ? root.tr("themes") : e.kind === "plugin" ? root.tr("plugins") + ": " + e.tag : e.tag]
    if (e.by !== "") out.push(root.tr("by").arg(e.by))
    if (e.license !== "") out.push(e.license)
    if (e.version !== "") out.push(e.version)
    if (e.kind === "plugin") out.push(e.verified ? root.tr("verified") : root.tr("unverified"))
    return out.filter(function(s) { return s !== "" }).join("  ·  ")
  }


  Loader {
    active: root.opened && root.stage !== "shipped"
    sourceComponent: Component {
      Item {
        Repeater {
          model: [root.stage + "#" + root.reads]
          Item {
            id: catalogProbe
            required property string modelData
            BoundedFile {
              path: catalogProbe.modelData.charAt(0) === "a" ? root.appCatalogPath : root.ownCatalogPath
              kind: "catalog"
              onLoaded: function(text) { root.applyCatalog(text) }
              onFailed: root.applyCatalog("")
            }
          }
        }
      }
    }
  }

  // Refresh: the one download, only after a click, only without the desktop app (see Model.refreshScript)
  Loader {
    active: root.opened && root.refreshing && root.canRefresh
    sourceComponent: Component {
      Process {
        id: refreshProcess
        command: ["bash", "-c", Model.refreshScript(), "omarchy-store", Model.CATALOG_URL]
        running: true
        onExited: function(exitCode) { root.refreshed(exitCode === 0) }
      }
    }
  }

  // This plugin's own manifest as it is on disk now: newer than the running code right after an update
  property string diskVersion: ""
  Loader {
    active: root.opened
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("manifest.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.diskVersion = Model.manifestVersion(text())
      }
    }
  }

  // "Check for update": only on a click. It reads the version number of the newest release (data, 4 KiB at most)
  // and says whether it is newer. It installs nothing: updating stays a command the person runs.
  property string checkState: ""            // "", "running", "same", "newer", "failed"
  property string newVersion: ""
  function checkUpdate() { if (checkState !== "running") { newVersion = ""; checkState = "running" } }
  Loader {
    active: root.opened && root.checkState === "running"
    sourceComponent: Component {
      Process {
        command: ["bash", "-c", Model.versionCheckScript(), "omarchy-store", Model.VERSION_URL]
        running: true
        stdout: StdioCollector {
          onStreamFinished: {
            var here = root.diskVersion !== "" ? root.diskVersion : Model.VERSION, a = Model.versionAnswer(text, here)
            root.newVersion = a === "newer" ? Model.manifestVersion(text) : ""
            root.checkState = a === "" ? "failed" : a
          }
        }
      }
    }
  }

  // Screensavers: what is on this computer, listed once each time that tab is opened (read-only, see Model.saversScript)
  Loader {
    active: root.opened && root.showMine && root.mineTab === "savers"
    sourceComponent: Component {
      Item {
        FileView {
          path: Qt.resolvedUrl("assets/screensaver-ids.json").toString().replace(/^file:\/\//, "")
          printErrors: false
          onLoaded: { root.saverIds = Model.parseIconIndex(text()); saversProcess.running = true }
        }
        Process {
          id: saversProcess
          command: ["bash", "-c", Model.saversScript()]
          stdout: StdioCollector {
            onStreamFinished: { root.saverNow = ""; root.savers = Model.parseSavers(text, root.saverIds) }
          }
        }
      }
    }
  }

  // My themes: the theme folders and the names of their picture files, listed once each time that page is opened
  Loader {
    active: root.opened && root.showMine
    sourceComponent: Component {
      Process {
        id: mineProcess
        command: ["bash", "-c", Model.myThemesScript()]
        running: true
        stdout: StdioCollector {
          onStreamFinished: root.mine = Model.parseMyThemes(text)
        }
      }
    }
  }

  // The themes on this computer and the one in use: folder names only
  Loader {
    active: root.opened
    sourceComponent: Component {
      Process {
        id: themesProcess
        command: ["bash", "-c", Model.themesScript()]
        running: true
        stdout: StdioCollector {
          onStreamFinished: root.themes = Model.parseThemes(text)
        }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/appshots/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.shots = Model.parseIconIndex(text()); root.shippedReads++ }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/theme-dates.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.dates = Model.parseDates(text()); root.shippedReads++; root.assemble() }
      }
    }
  }

  Loader {
    active: root.opened && root.stage === "shipped"
    sourceComponent: Component {
      FileView {
        path: root.shippedCatalogPath
        printErrors: false
        onLoaded: root.applyCatalog(text())
        onLoadFailed: root.applyCatalog("")
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/icons/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.icons = Model.parseIconIndex(text()); root.shippedReads++ }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/plugin-icons/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.pluginIcons = Model.parseIconIndex(text()); root.shippedReads++ }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/icon-tones.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.tones = Model.parseTones(text()); root.shippedReads++ }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/icons-big/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.big = Model.parseBig(text()); root.shippedReads++ }
      }
    }
  }
  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/icon-colors.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.colors = Model.parseColors(text()); root.shippedReads++ }
      }
    }
  }
  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/discover.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.disc = Model.parseDiscover(text()); root.shippedReads++ }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/previews/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.previews = Model.parseIconIndex(text()); root.shippedReads++ }
      }
    }
  }

  Loader {
    active: root.opened && !root.warm
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/plugins-head.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.pluginTotal = Model.parsePluginHead(text()); root.shippedReads++; if (root.catalog !== null && !root.pluginsRead) root.assemble() }
      }
    }
  }

  Loader {
    active: root.opened && root.catalogState !== "loading" && root.pluginsWanted && !root.pluginsKept
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/plugins.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.pluginList = Model.parsePlugins(text()); root.pluginsRead = true; root.assemble() }
        onLoadFailed: { root.pluginsRead = true; root.assemble() }
      }
    }
  }

  // The store's translations of category names and app texts, for the shell's language (English needs none)
  Loader {
    active: root.opened && root.translationFile !== "" && root.translationsOf !== root.translationFile
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl(root.translationFile).toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { var f = root.translationFile; root.translations = Model.parseTranslations(text()); root.assemble(); Qt.callLater(function() { root.translationsOf = f }) }
      }
    }
  }

  // Is the Omarchy Store app here? Its launcher sits in one of three fixed places; nothing of it is read.
  Loader {
    active: root.opened
    sourceComponent: Component {
      Process {
        id: appInstalledProcess
        command: ["bash", "-c", Model.appInstalledScript()]
        running: true
        onExited: function(exitCode) { root.appInstalled = exitCode === 0; root.appChecked = true }
      }
    }
  }

  // What the desktop app accepts (its own plugin-api.json, next to the app). Without that file no install button is
  // ever shown. The copy in the user's home wins: that is the app this plugin starts first.
  property bool apiFromHome: false
  Loader {
    active: root.opened
    sourceComponent: Component {
      Item {
        Repeater {
          model: [Quickshell.env("HOME") + "/.local/share/omarchy-store/plugin-api.json", "/usr/share/omarchy-store-desktop/plugin-api.json"]
          Item {
            id: apiProbe
            required property string modelData
            BoundedFile {
              path: apiProbe.modelData
              kind: "api"
              onLoaded: function(text) {
                var a = Model.parseApi(text), home = apiProbe.modelData.charAt(1) !== "u"
                if (!(a.open || a.install || a.update || a.remove) || (root.apiFromHome && !home)) return
                root.api = a
                if (home) root.apiFromHome = true
              }
            }
          }
        }
      }
    }
  }

  // What belongs to Omarchy itself (its own install lists): those apps never get a Remove button. Not readable = no
  // Remove button for anything.
  Loader {
    active: root.opened && root.handsOff && root.api.remove
    sourceComponent: Component {
      Item {
        Repeater {
          model: Model.baseFiles(Quickshell.env("OMARCHY_PATH"))
          Item {
            id: baseProbe
            required property string modelData
            required property int index
            BoundedFile {
              path: baseProbe.modelData
              kind: "packages"
              onLoaded: function(text) { root.base = Model.addBase(root.base, text, baseProbe.index === 0) }
            }
          }
        }
      }
    }
  }

  // The desktop app's own answer on Remove for the app on screen: one short read-only question, only while that
  // page is open. A new process per question, so an answer can never be taken for another app.
  Loader {
    active: root.opened && root.removeAsk !== ""
    sourceComponent: Component {
      Item {
        Repeater {
          model: [root.removeAsk]
          Item {
            id: ask
            required property string modelData
            Process {
              id: canRemoveProcess
              command: ["bash", "-c", Model.canRemoveScript(), "omarchy-store", ask.modelData]
              running: true
              onExited: function(exitCode) { if (exitCode === 0 && ask.modelData === root.removeAsk) root.removeOk = ask.modelData }
            }
          }
        }
      }
    }
  }

  // Which packages are on this computer: asked once per opening (a read-only local list).
  Loader {
    active: root.opened
    sourceComponent: Component {
      Process {
        id: installedProcess
        command: ["bash", "-c", Model.installedCommand()]
        running: true
        stdout: StdioCollector {
          onStreamFinished: root.installed = Model.parseInstalled(text)
        }
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    focusTarget: filterInput
    contentWidth: panel.fittedContentWidth(root.showMenu ? Style.space(350) : root.wideW > 0 ? root.wideW : Style.space(464))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, root.roomH)
    margin: Style.gapsOut + (root.sideBar ? root.dockRoom : 0)
    // pinned, the panel takes the keyboard when it is clicked and gives it back with a click elsewhere
    WlrLayershell.keyboardFocus: !panel.open ? WlrKeyboardFocus.None : root.pinned && root.canPin ? WlrKeyboardFocus.OnDemand : panel.focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    Item {
      id: keys
      anchors.fill: parent

      // The search line has the keyboard and offers every key here first; whatever is left is typed.
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) { root.back(); event.accepted = true }
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          root.switchPanel((event.modifiers & Qt.ShiftModifier) || event.key === Qt.Key_Backtab ? -1 : 1); event.accepted = true
        }
        else if (event.key === Qt.Key_Down) { root.move(0, 1); event.accepted = true }
        else if (event.key === Qt.Key_Up) { root.move(0, -1); event.accepted = true }
        else if (event.key === Qt.Key_PageDown) { if (root.entry) pageFlick.turn(1); else root.move(0, 5); event.accepted = true }
        else if (event.key === Qt.Key_PageUp) { if (root.entry) pageFlick.turn(-1); else root.move(0, -5); event.accepted = true }
        else if (event.key === Qt.Key_Left && root.query === "" && root.helpQuery === "") { root.move(-1, 0); event.accepted = true }
        else if (event.key === Qt.Key_Right && root.query === "" && root.helpQuery === "") { root.move(1, 0); event.accepted = true }
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.activate(root.cursor); event.accepted = true }
      }

      // The look's own background. Terminal in the desktop's own theme keeps the shell's popup instead.
      Rectangle {
        visible: root.pal !== null
        anchors.fill: parent
        anchors.margins: -panel.padding
        // Glass over a see-through shell popup (Omarchy's Glassy setting): let the blurred desktop show through.
        opacity: root.frosted ? 0.45 : 1
        gradient: Gradient {
          GradientStop { position: 0; color: root.pal ? root.pal.bg0 : "transparent" }
          GradientStop { position: 0.45; color: root.pal ? root.pal.bg1 : "transparent" }
          GradientStop { position: 1; color: root.pal ? root.pal.bg2 : "transparent" }
        }
      }

      // Glass: a glow of the store's blue from one side, and light falling on the top edge
      Rectangle {
        visible: root.glass && root.pal !== null
        anchors.fill: parent
        anchors.margins: -panel.padding
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: "transparent" }
          GradientStop { position: 1; color: root.glow(root.light ? 0.10 : 0.16) }
        }
      }

      Rectangle {
        visible: root.glass && root.pal !== null && !root.light
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: -panel.padding
        height: Style.space(150)
        gradient: Gradient {
          GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.13) }
          GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
        }
      }

      Column {
        id: column
        onImplicitHeightChanged: Qt.callLater(root.remeasure)
        width: parent.width
        spacing: Style.space(10)

        // Header: the official Omarchy Store wordmark, and the look switch
        Item {
          id: headRow
          visible: !root.showMenu
          width: parent.width
          height: Style.space(26)
          // What is left for the wordmark beside the buttons: in a narrow panel it gets smaller, in proportion,
          // and never runs under them.
          readonly property real room: Math.max(Style.space(60), width - headTools.width - Style.space(10))

          // Dark looks: the official lockup. Light looks: the official icon and light-background wordmark on a glass pill.
          Image {
            id: wordmark
            visible: !root.light
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Math.round(Style.space(24) * 480 / 71), Math.round(headRow.room))
            height: Math.round(width * 71 / 480)
            source: Qt.resolvedUrl("assets/lockup.png")
            sourceSize.height: Style.space(48)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
          }

          Rectangle {
            id: lightMark
            visible: root.light
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: lightRow.implicitWidth + Style.space(18)
            height: Style.space(28)
            radius: height / 2
            color: root.tint(0.05)
            border.width: 1
            border.color: root.tint(0.12)

            Row {
              id: lightRow
              anchors.centerIn: parent
              spacing: Style.space(7)

              Image {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(20)
                height: Style.space(20)
                source: Qt.resolvedUrl("assets/icon.png")
                sourceSize: Qt.size(128, 128)
                smooth: true
                mipmap: true
              }

              Image {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(Math.round(Style.space(10) * 1002 / 80), Math.max(Style.space(30), Math.round(headRow.room - Style.space(45))))
                height: Math.round(width * 80 / 1002)
                source: Qt.resolvedUrl("assets/wordmark-light.png")
                sourceSize.height: Style.space(40)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
              }
            }
          }

          MouseArea {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: root.light ? lightMark.width : wordmark.width
            height: parent.height
            cursorShape: Qt.PointingHandCursor
            onClicked: root.goHome()
          }

          Row {
            id: headTools
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)

            Repeater {
              model: ["glass", "terminal"]

              Item {
                id: lookPill
                required property string modelData
                readonly property bool on: (modelData === "glass") === root.glass
                width: lookText.implicitWidth + Style.space(18)
                height: Style.space(24)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: lookPill.on ? root.glow(0.22) : root.tint(lookArea.containsMouse ? 0.12 : 0.05)
                  border.width: 1
                  border.color: lookPill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: lookText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.tr(lookPill.modelData)
                  color: lookPill.on ? root.accent : root.fg
                  opacity: lookPill.on ? 1 : 0.7
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                }

                MouseArea {
                  id: lookArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.hostWidget) root.hostWidget.setLook(lookPill.modelData)
                }
              }
            }

            // The Store Helper
            Item {
              width: Style.space(26)
              height: Style.space(24)

              Rectangle {
                anchors.fill: parent
                radius: root.glass ? height / 2 : root.radius
                color: root.showHelp ? root.glow(0.22) : root.tint(helpArea.containsMouse ? 0.12 : 0.05)
                border.width: 1
                border.color: root.showHelp ? root.glow(0.7) : root.tint(0.14)
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "?"
                color: root.showHelp ? root.accent : root.fg
                opacity: root.showHelp ? 1 : 0.7
                font.family: root.family
                font.pixelSize: Style.font.body
                font.bold: true
              }

              MouseArea {
                id: helpArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.showHelp) root.goHome(); else root.openHelp() }
              }
            }

            // Pin: keep the mini store open
            Item {
              visible: root.canPin
              width: Style.space(26)
              height: Style.space(24)

              Rectangle {
                anchors.fill: parent
                radius: root.glass ? height / 2 : root.radius
                color: root.pinned ? root.glow(0.22) : root.tint(pinArea.containsMouse ? 0.12 : 0.05)
                border.width: 1
                border.color: root.pinned ? root.glow(0.7) : root.tint(0.14)
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.pinned ? "\u{F0403}" : "\u{F0931}"
                color: root.pinned ? root.accent : root.fg
                opacity: root.pinned ? 1 : 0.7
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              MouseArea {
                id: pinArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pinned = !root.pinned
              }
            }

            // Settings: language and version
            Item {
              width: Style.space(26)
              height: Style.space(24)

              Rectangle {
                anchors.fill: parent
                radius: root.glass ? height / 2 : root.radius
                color: root.showSettings ? root.glow(0.22) : root.tint(cogArea.containsMouse ? 0.12 : 0.05)
                border.width: 1
                border.color: root.showSettings ? root.glow(0.7) : root.tint(0.14)
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "\u{F0493}"
                color: root.showSettings ? root.accent : root.fg
                opacity: root.showSettings ? 1 : 0.7
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              MouseArea {
                id: cogArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.showSettings) root.back(); else root.openSettings() }
              }
            }
          }
        }

        // Search line
        Item {
          visible: !root.showMenu
          width: parent.width
          height: Style.space(36)

          Rectangle {
            anchors.fill: parent
            radius: root.glass ? height / 2 : root.radius
            color: root.tint(root.light ? 0.05 : 0.09)
            border.width: 1
            border.color: filterInput.text !== "" ? root.glow(0.55) : root.tint(0.12)
          }

          Text {
            id: searchIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.glass ? "\u{F0349}" : "\u276F"
            color: root.glass ? root.fg : root.accent
            opacity: root.glass ? 0.7 : 1
            font.family: root.iconFamily
            font.pixelSize: Style.font.icon
          }

          // The search line: typing only ever adds to the end, and every key is offered to the handler above first.
          TextInput {
            id: filterInput
            focus: true
            clip: true
            Keys.priority: Keys.BeforeItem
            Keys.forwardTo: [keys]
            Keys.onPressed: function(event) { if (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) event.accepted = true }
            // The caret: a thin bar in the accent colour that blinks while the mini store is open.
            cursorDelegate: Rectangle {
              id: caret
              width: Math.max(2, Style.space(2))
              radius: width / 2
              color: root.accent
              visible: filterInput.activeFocus
              SequentialAnimation {
                running: root.opened && caret.visible
                loops: Animation.Infinite
                onRunningChanged: if (!running) caret.opacity = 1
                PauseAnimation { duration: 560 }
                PropertyAction { target: caret; property: "opacity"; value: 0 }
                PauseAnimation { duration: 440 }
                PropertyAction { target: caret; property: "opacity"; value: 1 }
              }
            }
            onCursorPositionChanged: if (cursorPosition !== length) cursorPosition = length
            onSelectedTextChanged: if (selectedText) deselect()
            anchors.left: searchIcon.right
            anchors.leftMargin: Style.space(8)
            anchors.right: searchClear.left
            anchors.rightMargin: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            maximumLength: 64
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.body
            onTextChanged: { if (root.showHelp) { root.helpQuery = text; root.cursor = 0; root.entry = null } else root.query = text }
          }

          Text {
            anchors.fill: filterInput
            verticalAlignment: Text.AlignVCenter
            visible: filterInput.text === "" && !filterInput.preeditText
            textFormat: Text.PlainText
            text: root.showHelp ? root.tr("ask") : root.tr("search")
            elide: Text.ElideRight
            color: root.fg
            opacity: 0.5
            font.family: root.family
            font.pixelSize: Style.font.body
          }

          // Clear what was typed
          Item {
            id: searchClear
            anchors.right: parent.right
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(24)
            height: Style.space(24)

            Text {
              visible: filterInput.text !== ""
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "\u{F0156}"
              color: root.fg
              opacity: searchClearArea.containsMouse ? 1 : 0.55
              font.family: root.iconFamily
              font.pixelSize: Style.font.icon
            }

            MouseArea {
              id: searchClearArea
              enabled: filterInput.text !== ""
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: filterInput.text = ""
            }
          }
        }

        // Updates waiting: one click to the store's Updates page
        Item {
          visible: root.count > 0 && root.front && root.group === ""
          width: parent.width
          height: Style.space(36)

          Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: root.glow(updatesArea.containsMouse ? 0.32 : 0.18)
            border.width: 1
            border.color: root.glow(0.5)
          }

          Text {
            id: updatesIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "\u{F06B0}"
            color: root.accent
            font.family: root.iconFamily
            font.pixelSize: Style.font.icon
          }

          Text {
            anchors.left: updatesIcon.right
            anchors.leftMargin: Style.space(8)
            anchors.right: updatesGo.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.trn("pending", root.count).arg(Model.num(root.count))
            elide: Text.ElideRight
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          Text {
            id: updatesGo
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "\u{F0142}"
            color: root.fg
            opacity: 0.7
            font.family: root.iconFamily
            font.pixelSize: Style.font.icon
          }

          MouseArea {
            id: updatesArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openUpdates()
          }
        }

        // "Check for update" found a newer release: say so, show the command, and offer to run it in a visible terminal
        Item {
          visible: root.front && root.group === "" && root.checkState === "newer" && !Model.restartNeeded(root.diskVersion)
          width: parent.width
          height: newText.implicitHeight + updateButton.implicitHeight + Style.space(24)

          Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: root.glow(0.18)
            border.width: 1
            border.color: root.glow(0.5)
          }

          Text {
            id: newText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(12)
            anchors.topMargin: Style.space(9)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.tr("updateAvailable").arg(root.newVersion) + "\n" + Model.UPDATE_HINT
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          Button {
            id: updateButton
            anchors.left: parent.left
            anchors.leftMargin: Style.space(6)
            anchors.top: newText.bottom
            anchors.topMargin: Style.space(4)
            iconText: "\u{F01DA}"
            text: root.tr("updateNow")
            foreground: root.fg
            accent: root.accent
            fontFamily: root.family
            onClicked: if (root.hostWidget) root.hostWidget.updatePlugin()
          }
        }

        // After an update: the new files are on disk, the bar still runs the old code until the shell restarts
        Item {
          visible: root.front && root.group === "" && Model.restartNeeded(root.diskVersion)
          width: parent.width
          height: restartText.implicitHeight + restartButton.implicitHeight + Style.space(24)

          Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: root.glow(0.18)
            border.width: 1
            border.color: root.glow(0.5)
          }

          Text {
            id: restartText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(12)
            anchors.topMargin: Style.space(9)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.tr("restartNeeded").arg(root.diskVersion) + "\nomarchy restart shell"
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          Button {
            id: restartButton
            anchors.left: parent.left
            anchors.leftMargin: Style.space(6)
            anchors.top: restartText.bottom
            anchors.topMargin: Style.space(4)
            iconText: "\u{F0453}"
            text: root.tr("restartNow")
            foreground: root.fg
            accent: root.accent
            fontFamily: root.family
            onClicked: if (root.hostWidget) root.hostWidget.restartShell()
          }
        }

        // Inside a category or an entry's page: where you are, and the way back
        Item {
          visible: !root.showMenu && (root.showHelp || root.showSettings || root.showMine || root.showUpdates || root.entry !== null || ((root.section !== "" || root.group !== "") && root.query === ""))
          width: parent.width
          height: backButton.implicitHeight

          Button {
            id: backButton
            anchors.left: parent.left
            iconText: "\u{F004D}"
            text: root.showHelp ? (root.glass ? root.tr("helper") : "~/store/helper")
                : root.showSettings ? (root.glass ? root.tr("settings") : "~/store/settings")
                : root.showMine ? (root.glass ? (root.mineOpen ? root.mineOpen.title : root.tr("myThemes")) : "~/store/my-themes" + (root.mineOpen ? "/" + root.mineOpen.name : ""))
                : root.showUpdates ? (root.glass ? root.tr("updates") : "~/store/updates")
                : root.glass ? (root.query !== "" ? root.tr("searchTitle") : root.section !== "" ? root.sectionTitle : root.group !== "" ? root.tr("plugins") : root.tr("back"))
                             : (root.query !== "" ? "~/store" : root.section !== "" ? "~/store/" + root.section.replace("plugin:", "plugins/") : root.group !== "" ? "~/store/plugins" : "~/store")
            tooltipText: root.tr("back")
            foreground: root.fg
            accent: root.accent
            fontFamily: root.family
            onClicked: root.back()
          }

          Text {
            visible: root.entry === null && !root.showSettings && !root.showHelp
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: Model.num(root.showMine ? (root.mineOpen ? root.mineOpen.walls.length : root.mineTab === "savers" ? root.saverList.length : root.mineList.length) : root.showUpdates ? root.count : root.section !== "" ? root.shown.length : root.catalog ? root.catalog.pluginCount : 0)
            color: root.fg
            opacity: 0.55
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        // Front page: Discover and Apps, every shelf moved through sideways
        Loader {
          id: discoverLoader
          width: parent.width
          active: root.catalog !== null
          visible: root.discoverOn
          sourceComponent: Component { Discover { store: root } }
        }

        Column {
          id: shelfBlock
          // the mini view's front page: the picks strip with small logos, no big pictures
          visible: root.mini && root.front && root.group === "" && root.catalog !== null
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: Style.space(24)

            Row {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(2)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(16)

              Repeater {
                model: shelfBlock.visible ? ["featured", "saved", "recent"] : []

                Item {
                  id: shelfTab
                  required property string modelData
                  readonly property bool on: root.shelf === modelData
                  width: shelfTabText.implicitWidth
                  height: Style.space(24)

                  Text {
                    id: shelfTabText
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: root.tr(shelfTab.modelData)
                    color: root.fg
                    opacity: shelfTab.on ? 1 : shelfTabArea.containsMouse ? 0.85 : 0.5
                    font.family: root.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  Rectangle {
                    visible: shelfTab.on
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    width: parent.width
                    height: Style.space(2)
                    radius: root.glass ? height / 2 : 0
                    color: root.accent
                  }

                  MouseArea {
                    id: shelfTabArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shelf = shelfTab.modelData
                  }
                }
              }
            }

            Text {
              id: shelfAll
              visible: root.shelfItems.length > 5
              anchors.right: parent.right
              anchors.rightMargin: Style.space(2)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.tr("seeAll") + "  \u203A"
              color: root.accent
              opacity: shelfAllArea.containsMouse ? 1 : 0.85
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              id: shelfAllArea
              enabled: shelfAll.visible
              anchors.fill: shelfAll
              anchors.margins: -Style.space(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openShelf(root.shelf)
            }
          }

          Row {
            visible: root.shelfItems.length > 0
            spacing: Style.space(6)

            Repeater {
              model: shelfBlock.visible ? root.shelfItems.slice(0, 5) : []

              Item {
                id: pick
                required property var modelData
                width: (shelfBlock.width - Style.space(6) * 4) / 5
                height: Style.space(80)

                Slab {
                  anchors.fill: parent
                  glass: root.glass
                  light: root.light
                  fg: root.fg
                  accent: root.accent
                  surface: root.surface
                  radius: root.radius
                  hot: pickArea.containsMouse
                }

                Logo {
                  id: pickLogo
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.top: parent.top
                  anchors.topMargin: Style.space(10)
                  width: Style.space(40)
                  height: Style.space(40)
                  entry: pick.modelData
                  file: root.entryFile(pick.modelData)
                  plate: root.entryPlate(pick.modelData)
                  glass: root.glass
                  accent: root.accent
                  family: root.family
                  corner: root.radius
                }

                Text {
                  anchors.top: pickLogo.bottom
                  anchors.topMargin: Style.space(7)
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.space(5)
                  anchors.rightMargin: Style.space(5)
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  text: pick.modelData.name
                  elide: Text.ElideRight
                  color: root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                }

                MouseArea {
                  id: pickArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openEntry(pick.modelData)
                }
              }
            }
          }

          Item {
            visible: root.shelfItems.length === 0
            width: parent.width
            height: Style.space(80)

            Slab {
              anchors.fill: parent
              glass: root.glass
              light: root.light
              fg: root.fg
              accent: root.accent
              surface: root.surface
              radius: root.radius
            }

            Text {
              anchors.fill: parent
              anchors.margins: Style.space(14)
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              textFormat: Text.PlainText
              text: root.shelf === "saved" ? root.tr("nothingSaved") : root.tr("nothingRecent")
              wrapMode: Text.WordWrap
              color: root.fg
              opacity: 0.7
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }
          }
        }

        Text {
          visible: root.front && (root.mini || root.group !== "") && root.sections.length > 0
          leftPadding: Style.space(2)
          textFormat: Text.PlainText
          text: root.tr("categories")
          color: root.fg
          opacity: 0.55
          font.family: root.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        // Front page: the store's categories
        Grid {
          id: grid
          visible: root.front && (root.mini || root.group !== "") && root.sections.length > 0
          width: parent.width
          columns: 2
          spacing: Style.space(6)

          Repeater {
            model: root.front ? root.sections : []

            Item {
              id: tile
              required property var modelData
              required property int index
              readonly property bool hot: root.cursor === tile.index
              width: (grid.width - grid.spacing) / 2
              height: Style.space(40)

              Slab {
                anchors.fill: parent
                glass: root.glass
                light: root.light
                fg: root.fg
                accent: root.accent
                surface: root.surface
                radius: root.radius
                hot: tile.hot
              }

              Rectangle {
                id: tileBadge
                anchors.left: parent.left
                anchors.leftMargin: Style.space(7)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                width: Style.space(26)
                height: Style.space(26)
                radius: root.glass ? Style.space(8) : root.radius
                color: root.glow(tile.hot ? 0.3 : 0.16)
              }

              Text {
                id: tileIcon
                anchors.centerIn: tileBadge
                textFormat: Text.PlainText
                text: Model.glyph(tile.modelData.id)
                color: root.accent
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              Text {
                anchors.left: tileBadge.right
                anchors.leftMargin: Style.space(9)
                anchors.right: tileCount.left
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: tileBadge.verticalCenter
                textFormat: Text.PlainText
                text: root.sectionName(tile.modelData)
                elide: Text.ElideRight
                color: root.fg
                font.family: root.family
                font.pixelSize: Style.font.body
              }

              Text {
                id: tileCount
                anchors.right: parent.right
                anchors.rightMargin: Style.space(11)
                anchors.verticalCenter: tileBadge.verticalCenter
                textFormat: Text.PlainText
                text: tile.modelData.count >= 0 ? Model.num(tile.modelData.count) : ""
                color: root.fg
                opacity: 0.55
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: root.cursor = tile.index
                onClicked: root.openSection(tile.index)
              }
            }
          }
        }

        // My themes: the themes on this computer, and the picture each one starts with
        Item {
          visible: false
          width: parent.width
          height: Style.space(38)

          Slab {
            anchors.fill: parent
            glass: root.glass
            light: root.light
            fg: root.fg
            accent: root.accent
            surface: root.surface
            radius: root.radius
            hot: mineRowArea.containsMouse
          }

          Text {
            id: mineRowIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(13)
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
            textFormat: Text.PlainText
            text: "\u{F03D8}"
            color: root.accent
            font.family: root.iconFamily
            font.pixelSize: Style.font.icon
          }

          Text {
            id: mineRowName
            anchors.left: mineRowIcon.right
            anchors.leftMargin: Style.space(9)
            anchors.verticalCenter: mineRowIcon.verticalCenter
            textFormat: Text.PlainText
            text: root.tr("myThemes")
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          Text {
            anchors.left: mineRowName.right
            anchors.leftMargin: Style.space(10)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(13)
            anchors.verticalCenter: mineRowIcon.verticalCenter
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: Model.themeTitle(root.appliedTheme !== "" ? root.appliedTheme : root.themes.current) + "  \u203A"
            color: root.fg
            opacity: 0.6
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: mineRowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openMine()
          }
        }

        // How old the list is. Without the desktop app also a button that fetches the store's current one
        Column {
          id: refreshBlock
          visible: root.front && root.group === "" && root.appChecked && root.catalog !== null
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: Style.space(36)

            Slab {
              anchors.fill: parent
              glass: root.glass
              light: root.light
              fg: root.fg
              accent: root.accent
              surface: root.surface
              radius: root.radius
            }

            Text {
              id: refreshIcon
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "\u{F0450}"
              color: root.accent
              font.family: root.iconFamily
              font.pixelSize: Style.font.icon
            }

            Text {
              anchors.left: refreshIcon.right
              anchors.leftMargin: Style.space(8)
              anchors.right: refreshButtons.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.refreshing ? root.tr("refreshing") : root.refreshState === "failed" ? root.tr("refreshFailed")
                  : root.tr("catalogFrom").arg(root.dayLabel(root.catalog ? root.catalog.made : "")) + (root.refreshState === "done" ? "  \u00B7  " + root.tr("refreshed") : root.appInstalled ? "  \u00B7  " + root.tr("catalogAuto") : "")
              elide: Text.ElideRight
              color: root.fg
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              id: refreshButtons
              visible: root.canRefresh
              width: visible ? implicitWidth : 0
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              Item {
                width: refreshGoText.implicitWidth + Style.space(24)
                height: Style.space(24)
                opacity: root.refreshing ? 0.5 : 1

                Slab {
                  anchors.fill: parent
                  glass: root.glass
                  light: root.light
                  fg: root.fg
                  accent: root.accent
                  surface: root.surface
                  radius: root.glass ? height / 2 : root.radius
                  raised: false
                  filled: true
                  hot: refreshGoArea.containsMouse
                }

                Text {
                  id: refreshGoText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.tr("refresh")
                  color: root.accentInk
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }

                MouseArea {
                  id: refreshGoArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.refresh()
                }
              }

              Item {
                width: Style.space(24)
                height: Style.space(24)

                Slab {
                  anchors.fill: parent
                  glass: root.glass
                  light: root.light
                  fg: root.fg
                  accent: root.accent
                  surface: root.surface
                  radius: root.glass ? height / 2 : root.radius
                  raised: false
                  marked: true
                  hot: refreshWhyArea.containsMouse || root.refreshHelp
                }

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "?"
                  color: root.accent
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }

                MouseArea {
                  id: refreshWhyArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.refreshHelp = !root.refreshHelp
                }
              }
            }
          }

          // The question mark: why this button is here, and what makes it go away
          Item {
            visible: root.refreshHelp
            width: parent.width
            height: refreshWhyText.implicitHeight + Style.space(62)

            Slab {
              anchors.fill: parent
              glass: root.glass
              light: root.light
              fg: root.fg
              accent: root.accent
              surface: root.surface
              radius: root.radius
              marked: true
            }

            Text {
              id: refreshWhyText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.space(12)
              textFormat: Text.PlainText
              text: root.tr("refreshWhy")
              wrapMode: Text.WordWrap
              lineHeight: 1.15
              color: root.fg
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }

            Item {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.top: refreshWhyText.bottom
              anchors.topMargin: Style.space(10)
              width: getAppText.implicitWidth + getAppIcon.implicitWidth + Style.space(32)
              height: Style.space(28)

              Slab {
                anchors.fill: parent
                glass: root.glass
                light: root.light
                fg: root.fg
                accent: root.accent
                surface: root.surface
                radius: root.glass ? height / 2 : root.radius
                filled: true
                hot: getAppArea.containsMouse
              }

              Text {
                id: getAppIcon
                anchors.left: parent.left
                anchors.leftMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: "\u{F01DA}"
                color: root.accentInk
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              Text {
                id: getAppText
                anchors.left: getAppIcon.right
                anchors.leftMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.tr("getApp")
                color: root.accentInk
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              MouseArea {
                id: getAppArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openLink("desktop")
              }
            }
          }
        }

        // Notes: no catalog, or nothing found
        Text {
          visible: root.catalogState === "missing" || (root.catalogState === "ready" && !root.entry && (root.query !== "" || root.section === "saved" || root.section === "recent") && root.shown.length === 0)
          width: parent.width
          textFormat: Text.PlainText
          text: root.catalogState === "missing" ? root.tr("noCatalog") : root.query !== "" ? root.tr("noResults") : root.section === "saved" ? root.tr("nothingSaved") : root.tr("nothingRecent")
          wrapMode: Text.WordWrap
          color: root.fg
          opacity: 0.7
          font.family: root.family
          font.pixelSize: Style.font.body
          topPadding: Style.space(6)
          bottomPadding: Style.space(6)
        }

        // Settings: the language of the mini store, and what version this is
        Column {
          visible: root.showSettings
          width: parent.width
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            text: root.tr("look")
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showSettings ? ["glass", "dark", "white"] : []

              Item {
                id: shadePill
                required property var modelData
                readonly property bool on: root.glass && root.hostWidget !== null && root.hostWidget.shade === modelData
                width: shadePillText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: shadePill.on ? root.glow(0.22) : root.tint(shadePillArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: shadePill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: shadePillText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.tr(shadePill.modelData)
                  color: shadePill.on ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: shadePillArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.hostWidget) { root.hostWidget.save("glass", shadePill.modelData); root.hostWidget.setLook("glass") }
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            text: root.tr("viewMode")
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showSettings ? ["", "on"] : []

              Item {
                id: miniPill
                required property var modelData
                readonly property bool on: (modelData === "on") === root.mini
                width: miniPillText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: miniPill.on ? root.glow(0.22) : root.tint(miniPillArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: miniPill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: miniPillText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.tr(miniPill.modelData === "on" ? "viewMini" : "viewFull")
                  color: miniPill.on ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: miniPillArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.hostWidget) root.hostWidget.save("mini", miniPill.modelData)
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            text: root.tr("theme")
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showSettings ? ["myTheme", "browseThemes"] : []

              Item {
                id: themePill
                required property string modelData
                readonly property bool on: modelData === "myTheme" && !root.glass && root.worn === null
                width: themePillText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: themePill.on ? root.glow(0.22) : root.tint(themePillArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: themePill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: themePillText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.tr(themePill.modelData) + (themePill.modelData === "browseThemes" ? "  \u203A" : "")
                  color: themePill.on ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: themePillArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (themePill.modelData === "browseThemes") root.openThemes()
                    else if (root.hostWidget) { root.hostWidget.save("wear", ""); root.hostWidget.setLook("terminal") }
                  }
                }
              }
            }
          }

          Rectangle {
            width: parent.width
            height: 1
            color: root.tint(0.12)
          }

          Text {
            textFormat: Text.PlainText
            text: root.tr("language")
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showSettings ? [["", ""]].concat(Model.LANGUAGE_NAMES) : []

              Item {
                id: langPill
                required property var modelData
                readonly property bool on: root.hostWidget !== null && root.hostWidget.lang === modelData[0]
                width: langText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: langPill.on ? root.glow(0.22) : root.tint(langArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: langPill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: langText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: langPill.modelData[0] === "" ? root.tr("auto") : langPill.modelData[1]
                  color: langPill.on ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: langArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.hostWidget) root.hostWidget.setLang(langPill.modelData[0])
                }
              }
            }
          }

          Rectangle {
            width: parent.width
            height: 1
            color: root.tint(0.12)
          }

          Text {
            textFormat: Text.PlainText
            text: root.tr("more")
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showSettings ? ["submit", "developers", "contact", "legal", "about"] : []

              Item {
                id: morePill
                required property var modelData
                readonly property bool on: false
                width: morePillText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: morePill.on ? root.glow(0.22) : root.tint(morePillArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: morePill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: morePillText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.tr(morePill.modelData)
                  color: morePill.on ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: morePillArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openLink(morePill.modelData)
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            text: root.tr("community")
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showSettings ? [["discord", "Discord"], ["youtube", "YouTube"], ["tiktok", "TikTok"], ["x", "X"], ["telegram", "Telegram"]] : []

              Item {
                id: socialPill
                required property var modelData
                readonly property bool on: false
                width: socialPillText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: socialPill.on ? root.glow(0.22) : root.tint(socialPillArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: socialPill.on ? root.glow(0.7) : root.tint(0.14)
                }

                Text {
                  id: socialPillText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: socialPill.modelData[1]
                  color: socialPill.on ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  id: socialPillArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openLink(socialPill.modelData[0])
                }
              }
            }
          }

          Rectangle {
            width: parent.width
            height: 1
            color: root.tint(0.12)
          }

          Item {
            width: parent.width
            height: Style.space(44)

            Image {
              id: aboutIcon
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(40)
              height: Style.space(40)
              source: Qt.resolvedUrl("assets/icon.png")
              sourceSize: Qt.size(128, 128)
              smooth: true
              mipmap: true
            }

            Column {
              anchors.left: aboutIcon.right
              anchors.leftMargin: Style.space(12)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(3)

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: "Omarchy Store  \u00b7  " + root.tr("version").arg(Model.VERSION)
                elide: Text.ElideRight
                color: root.fg
                font.family: root.family
                font.pixelSize: Style.font.body
                font.bold: true
              }

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: "Kernlux Development Labs  \u00b7  MIT  \u00b7  omarchystore.com"
                elide: Text.ElideRight
                color: root.fg
                opacity: 0.7
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }
            }
          }
        }

        // The Store Helper: a fixed answer, things to ask, and (in the list below) the entries that fit
        Column {
          visible: root.showHelp && !root.entry
          width: parent.width
          spacing: Style.space(10)

          Item {
            width: parent.width
            height: helpText.implicitHeight + Style.space(22)

            Rectangle {
              anchors.fill: parent
              radius: root.radius
              color: root.glow(0.12)
              border.width: 1
              border.color: root.glow(0.35)
            }

            Text {
              id: helpText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(12)
              textFormat: Text.PlainText
              text: root.help ? root.help.text : ""
              wrapMode: Text.WordWrap
              lineHeight: 1.15
              color: root.fg
              font.family: root.family
              font.pixelSize: Style.font.body
            }
          }

          Flow {
            visible: root.helpQuery === ""
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.showHelp && root.helpQuery === "" ? Model.HELP_CHIPS : []

              Item {
                id: chip
                required property string modelData
                width: chipText.implicitWidth + Style.space(22)
                height: Style.space(28)

                Rectangle {
                  anchors.fill: parent
                  radius: root.glass ? height / 2 : root.radius
                  color: root.tint(chipArea.containsMouse ? 0.14 : 0.06)
                  border.width: 1
                  border.color: root.tint(0.14)
                }

                Text {
                  id: chipText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: chip.modelData
                  color: root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                }

                MouseArea {
                  id: chipArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: filterInput.text = chip.modelData
                }
              }
            }
          }
        }

        // Updates waiting: every package with its old and new version, then the way into the store's Updates page
        Text {
          visible: root.showUpdates && root.count === 0
          width: parent.width
          textFormat: Text.PlainText
          text: root.tr("noUpdates")
          wrapMode: Text.WordWrap
          color: root.fg
          opacity: 0.7
          font.family: root.family
          font.pixelSize: Style.font.body
          topPadding: Style.space(6)
          bottomPadding: Style.space(6)
        }

        ListView {
          id: updatesList
          visible: root.showUpdates && root.count > 0
          width: parent.width
          readonly property real rowHeight: Style.space(28)
          height: Math.min(contentHeight, rowHeight * Math.max(4, 10 + Math.floor(root.stretch / rowHeight)))
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height
          model: root.showUpdates ? root.updates : []
          currentIndex: root.showUpdates ? root.cursor : -1
          onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

          delegate: Item {
            id: upd
            required property var modelData
            required property int index
            readonly property bool hot: root.cursor === upd.index
            width: updatesList.width
            height: updatesList.rowHeight

            Rectangle {
              anchors.fill: parent
              radius: root.radius
              color: upd.hot ? root.tint(0.1) : "transparent"
            }

            Text {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.right: updVersions.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: (root.glass ? "" : (upd.hot ? "\u276F " : "  ")) + upd.modelData.name
              elide: Text.ElideRight
              color: root.fg
              font.family: root.family
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              id: updVersions
              anchors.right: parent.right
              anchors.rightMargin: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(implicitWidth, parent.width * 0.6)
              horizontalAlignment: Text.AlignRight
              textFormat: Text.PlainText
              text: upd.modelData.from + "  \u2192  " + upd.modelData.to
              elide: Text.ElideMiddle
              color: root.accent
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              onPositionChanged: root.cursor = upd.index
            }
          }
        }

        Item {
          id: goUpdates
          visible: root.showUpdates && root.count > 0
          width: goText.implicitWidth + goIcon.implicitWidth + Style.space(34)
          height: Style.space(34)

          Rectangle {
            anchors.fill: parent
            radius: root.glass ? height / 2 : root.radius
            color: root.glow(goArea.containsMouse ? 1 : 0.85)
            border.width: 1
            border.color: root.fg
          }

          Text {
            id: goIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(13)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "\u{F06B0}"
            color: root.accentInk
            font.family: root.iconFamily
            font.pixelSize: Style.font.icon
          }

          Text {
            id: goText
            anchors.left: goIcon.right
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.tr("openUpdates")
            color: root.accentInk
            font.family: root.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          MouseArea {
            id: goArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.launch("updates")
          }
        }

        // New Apps: two drop-downs, category and day added. An open one lists its choices in place of the apps.
        Row {
          visible: root.freshView
          width: parent.width
          spacing: Style.space(8)

          Repeater {
            model: root.freshView ? ["cat", "day"] : []

            Item {
              id: drop
              required property string modelData
              readonly property bool open: root.freshMenu === modelData
              readonly property bool narrowed: modelData === "cat" ? root.freshCat !== "" : root.freshDay !== ""
              width: (parent.width - Style.space(8)) / 2
              height: Style.space(30)

              Rectangle {
                anchors.fill: parent
                radius: root.glass ? Style.space(9) : root.radius
                color: drop.open || drop.narrowed ? root.glow(0.18) : root.tint(dropArea.containsMouse ? 0.14 : 0.06)
                border.width: 1
                border.color: drop.open || drop.narrowed ? root.glow(0.6) : root.tint(0.14)
              }

              Text {
                anchors.left: parent.left
                anchors.right: dropArrow.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(6)
                textFormat: Text.PlainText
                text: drop.modelData === "cat" ? (root.freshCat === "" ? root.tr("allCats") : root.freshCatName) : (root.freshDay === "" ? root.tr("anyDay") : root.dayLabel(root.freshDay))
                elide: Text.ElideRight
                color: drop.narrowed ? root.accent : root.fg
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                id: dropArrow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: drop.open ? "\u25B4" : "\u25BE"
                color: root.fg
                opacity: 0.7
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: dropArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.freshMenu = drop.open ? "" : drop.modelData
              }
            }
          }
        }

        ListView {
          id: dropList
          visible: root.freshView && root.freshMenu !== ""
          width: parent.width
          readonly property real rowHeight: Style.space(30)
          height: Math.min(contentHeight, rowHeight * Math.max(4, 9 + Math.floor(root.stretch / rowHeight)))
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height
          model: !visible ? [] : root.freshMenu === "cat" ? [{ id: "", name: "", count: root.freshAll.length }].concat(Model.freshCats(root.freshAll))
                                                       : [{ day: "", count: Model.freshFilter(root.freshAll, root.freshCat, "").length }].concat(Model.freshDays(root.freshAll, root.freshCat))

          delegate: Item {
            id: choice
            required property var modelData
            readonly property bool cat: root.freshMenu === "cat"
            readonly property bool on: cat ? modelData.id === root.freshCat : modelData.day === root.freshDay
            width: dropList.width
            height: dropList.rowHeight

            Rectangle {
              anchors.fill: parent
              radius: root.radius
              color: choice.on ? root.glow(0.18) : root.tint(choiceArea.containsMouse ? 0.12 : 0)
            }

            Text {
              anchors.left: parent.left
              anchors.right: choiceCount.left
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(8)
              textFormat: Text.PlainText
              text: choice.cat ? (choice.modelData.id === "" ? root.tr("allCats") : choice.modelData.name) : (choice.modelData.day === "" ? root.tr("anyDay") : root.dayLabel(choice.modelData.day))
              elide: Text.ElideRight
              color: choice.on ? root.accent : root.fg
              font.family: root.family
              font.pixelSize: Style.font.body
            }

            Text {
              id: choiceCount
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.rightMargin: Style.space(10)
              textFormat: Text.PlainText
              text: Model.num(choice.modelData.count)
              color: root.fg
              opacity: 0.6
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              id: choiceArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.pickChoice(choice.cat, choice.cat ? choice.modelData.id : choice.modelData.day, choice.cat ? choice.modelData.name : "")
            }
          }
        }

        // Sort and Show: two drop-downs above a category list or search results. An open one lists its choices in
        // place of the list.
        Row {
          id: sortDrop
          visible: root.sortView && root.listed.length > 1
          width: parent.width
          spacing: Style.space(8)

          Repeater {
            model: sortDrop.visible ? (root.showChoices.length > 0 ? ["sort", "show"] : ["sort"]) : []

            Item {
              id: tool
              required property string modelData
              readonly property bool isSort: modelData === "sort"
              readonly property bool open: isSort ? root.sortOpen : root.showOpen
              readonly property bool narrowed: isSort ? root.sort !== "" : root.showOn !== ""
              width: root.showChoices.length > 0 ? (sortDrop.width - sortDrop.spacing) / 2 : sortDrop.width
              height: Style.space(30)

              Slab {
                anchors.fill: parent
                glass: root.glass
                light: root.light
                fg: root.fg
                accent: root.accent
                surface: root.surface
                radius: root.glass ? Style.space(9) : root.radius
                hot: toolArea.containsMouse
                marked: tool.open || tool.narrowed
              }

              Text {
                id: toolLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                textFormat: Text.PlainText
                text: root.tr(tool.isSort ? "sort" : "show")
                color: root.fg
                opacity: 0.6
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                anchors.left: toolLabel.right
                anchors.right: toolArrow.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(8)
                anchors.rightMargin: Style.space(6)
                textFormat: Text.PlainText
                text: tool.isSort ? root.sortName(root.sort) : root.showName(root.showOn)
                elide: Text.ElideRight
                color: tool.narrowed ? root.accent : root.fg
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                id: toolArrow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: tool.open ? "\u25B4" : "\u25BE"
                color: root.fg
                opacity: 0.7
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: toolArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleTool(tool.modelData)
              }
            }
          }
        }

        Column {
          visible: sortDrop.visible && (root.sortOpen || root.showOpen)
          width: parent.width

          Repeater {
            model: !sortDrop.visible ? [] : root.sortOpen ? Model.SORTS.map(function(s) { return { id: s, count: -1 } })
                 : root.showOpen ? [{ id: "", count: root.listed.length }].concat(root.showChoices) : []

            Item {
              id: sortChoice
              required property var modelData
              readonly property bool on: modelData.id === (root.sortOpen ? root.sort : root.showOn)
              width: parent.width
              height: Style.space(30)

              Rectangle {
                anchors.fill: parent
                radius: root.radius
                color: sortChoice.on ? root.glow(0.18) : root.tint(sortChoiceArea.containsMouse ? 0.12 : 0)
              }

              Text {
                anchors.left: parent.left
                anchors.right: sortChoiceCount.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: root.sortOpen ? root.sortName(sortChoice.modelData.id) : root.showName(sortChoice.modelData.id)
                elide: Text.ElideRight
                color: sortChoice.on ? root.accent : root.fg
                font.family: root.family
                font.pixelSize: Style.font.body
              }

              Text {
                id: sortChoiceCount
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: sortChoice.modelData.count >= 0 ? Model.num(sortChoice.modelData.count) : ""
                color: root.fg
                opacity: 0.6
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: sortChoiceArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.sortOpen) root.pickSort(sortChoice.modelData.id); else root.pickShow(sortChoice.modelData.id) }
              }
            }
          }
        }

        // Apps, themes and plugins: a click opens the entry's page here in the mini store; the heart saves it
        ListView {
          id: list
          visible: (root.listing || root.showHelp) && !root.entry && !root.showUpdates && root.shown.length > 0 && !(root.freshView && root.freshMenu !== "") && !(sortDrop.visible && (root.sortOpen || root.showOpen)) && !root.gridOn
          width: parent.width
          // Whole rows only: seven fit, the rest scroll.
          readonly property real rowHeight: Style.space(64)
          readonly property int fits: Math.max(3, 6 + Math.floor(root.stretch / (rowHeight + spacing)))   // a taller panel shows more whole rows
          height: Math.min(contentHeight, rowHeight * fits + spacing * (fits - 1))
          spacing: Style.space(2)
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height
          model: root.listing || root.showHelp ? root.shown : []
          currentIndex: root.cursor
          onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

          delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool hot: root.cursor === row.index
            readonly property bool fav: root.isFav(row.modelData)
            readonly property bool here: row.modelData.kind === "theme" ? Model.themeName(root.themes, row.modelData) !== "" : Model.isInstalled(root.installed, row.modelData) === "yes"
            width: list.width
            height: list.rowHeight

            Slab {
              anchors.fill: parent
              glass: root.glass
              light: root.light
              fg: root.fg
              accent: root.accent
              surface: root.surface
              radius: root.radius
              raised: false
              hot: row.hot
            }

            Text {
              id: rowMark
              visible: !root.glass
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "\u276F"
              color: root.accent
              opacity: row.hot ? 1 : 0
              font.family: root.iconFamily
              font.pixelSize: Style.font.body
            }

            // A theme shows its preview picture, wide; everything else its icon
            Logo {
              id: rowLogo
              entry: row.modelData
              file: root.entryFile(row.modelData)
              plate: root.entryPlate(row.modelData)
              glass: root.glass
              accent: root.accent
              family: root.family
              corner: root.radius
              visible: !rowTile.visible
              width: row.modelData.kind === "theme" && file !== "" ? Style.space(84) : Style.space(50)
              height: Style.space(50)
              anchors.left: parent.left
              anchors.leftMargin: root.glass ? Style.space(8) : Style.space(24)
              anchors.verticalCenter: parent.verticalCenter
            }
            // an app with a logo: the same logo tile as everywhere else
            LogoTile {
              id: rowTile
              visible: root.bigFile(row.modelData) !== ""
              anchors.fill: rowLogo
              store: root
              e: row.modelData
              side: Style.space(50)
            }

            Column {
              id: rowText
              anchors.left: rowLogo.right
              anchors.right: rowHeart.left
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(2)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(3)

              Item {
                width: parent.width
                height: rowName.implicitHeight

                Text {
                  id: rowName
                  anchors.left: parent.left
                  anchors.right: rowTag.left
                  anchors.rightMargin: Style.space(8)
                  textFormat: Text.PlainText
                  text: row.modelData.name
                  elide: Text.ElideRight
                  color: root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                Text {
                  id: rowTag
                  readonly property string label: root.freshView ? root.dayLabel(row.modelData.added) : root.sortView && root.sort === "new" ? root.dayLabel(row.modelData.when) : root.query === "" && !root.showHelp ? "" : (row.modelData.kind === "theme" ? root.tr("themes") : row.modelData.kind === "plugin" ? root.tr("plugins") : row.modelData.tag)
                  anchors.right: parent.right
                  anchors.baseline: rowName.baseline
                  textFormat: Text.PlainText
                  text: label !== "" ? label : row.here ? "\u2713 " + root.tr("installed") : ""
                  color: label === "" ? root.accent : root.fg
                  opacity: label === "" ? 0.95 : 0.6
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                }
              }

              Text {
                visible: text !== ""
                width: parent.width
                textFormat: Text.PlainText
                text: row.modelData.summary
                elide: Text.ElideRight
                color: root.fg
                opacity: 0.7
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: root.cursor = row.index
              onClicked: root.activate(row.index)
            }

            // The heart: saved or not. Its own click, over the row's.
            Item {
              id: rowHeart
              anchors.right: parent.right
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(32)
              height: Style.space(32)

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: row.fav ? "\u{F02D1}" : "\u{F02D5}"
                color: row.fav ? root.accent : root.fg
                opacity: row.fav ? 1 : rowHeartArea.containsMouse ? 0.95 : row.hot ? 0.5 : 0.22
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              MouseArea {
                id: rowHeartArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: root.cursor = row.index
                onClicked: root.toggleFav(row.modelData)
              }
            }
          }
        }

        // An entry's page: what it is (it scrolls when long), then what you can do with it (always in view)
        // "See all": a category of apps or the themes as large cards you move through sideways, like My themes:
        // the wheel, a drag, the arrows or Left / Right; the card in the middle is the one you open.
        Carousel {
          id: seeReel
          visible: root.gridOn && !root.entry && !root.showUpdates && !(root.freshView && root.freshMenu !== "") && !(sortDrop.visible && (root.sortOpen || root.showOpen))
          width: parent.width
          store: root
          cards: visible ? root.seeCards : []
          at: visible ? root.cursor : 0
          onMoved: function(index) { if (visible) root.cursor = index }
          onPicked: function(key, id) { root.activate(parseInt(key, 10)) }
        }

        Item {
          id: pageCard
          visible: root.entry !== null
          width: parent.width
          height: pageFlick.height + pageActions.height + Style.space(40)

          Slab {
            anchors.fill: parent
            glass: root.glass
            light: root.light
            fg: root.fg
            accent: root.accent
            surface: root.surface
            radius: root.radius
          }

          Flickable {
            id: pageFlick
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(14)
            height: Math.min(page.implicitHeight, Math.max(Style.space(240), Style.space(430) + root.stretch))
            contentWidth: width
            contentHeight: page.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            function turn(direction) { contentY = Math.max(0, Math.min(contentHeight - height, contentY + direction * height * 0.8)) }

            Column {
              id: page
              width: pageFlick.width
              spacing: Style.space(10)

              Item {
                width: parent.width
                height: Math.max(pageLogo.height, pageHead.implicitHeight)

                Logo {
                  id: pageLogo
                  entry: root.entry
                  file: root.entryFile(root.entry)
                  plate: root.entryPlate(root.entry)
                  glass: root.glass
                  accent: root.accent
                  family: root.family
                  corner: root.radius
                  visible: !pageTile.visible
                  width: Style.space(96)
                  height: Style.space(96)
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                }
                LogoTile {
                  id: pageTile
                  visible: root.bigFile(root.entry) !== ""
                  anchors.fill: pageLogo
                  store: root
                  e: root.entry
                  side: Style.space(96)
                }

                Column {
                  id: pageHead
                  anchors.left: pageLogo.right
                  anchors.leftMargin: Style.space(12)
                  anchors.right: pageHeart.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: root.entry ? (root.glass ? "" : "# ") + root.entry.name : ""
                    elide: Text.ElideRight
                    color: root.fg
                    font.family: root.family
                    font.pixelSize: Math.round(Style.font.heading * 1.15)
                    font.bold: true
                  }

                  // Category · by <developer> · licence · version. The developer's name is a link to everything by them.
                  Flow {
                    id: factsFlow
                    readonly property var parts: root.entry ? root.factsParts(root.entry) : ({ pre: "", by: "", post: "" })
                    width: parent.width
                    spacing: 0

                    Text {
                      visible: text !== ""
                      textFormat: Text.PlainText
                      text: factsFlow.parts.pre === "" ? "" : factsFlow.parts.pre + (factsFlow.parts.by !== "" || factsFlow.parts.post !== "" ? "  \u00b7  " : "")
                      color: root.accent
                      font.family: root.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    Text {
                      id: byText
                      visible: text !== ""
                      width: Math.min(implicitWidth, factsFlow.width)
                      elide: Text.ElideRight
                      textFormat: Text.PlainText
                      text: factsFlow.parts.by
                      color: byArea.containsMouse ? root.fg : root.accent
                      font.family: root.family
                      font.pixelSize: Style.font.bodySmall
                      font.underline: true

                      MouseArea {
                        id: byArea
                        anchors.fill: parent
                        anchors.margins: -Style.space(3)
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.entry) root.openDeveloper(root.entry.by)
                      }
                    }

                    Text {
                      visible: factsFlow.parts.post !== ""
                      textFormat: Text.PlainText
                      text: (factsFlow.parts.pre !== "" || factsFlow.parts.by !== "" ? "  \u00b7  " : "") + factsFlow.parts.post
                      color: root.accent
                      font.family: root.family
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }

                // Save it (the heart)
                Item {
                  id: pageHeart
                  readonly property bool on: root.isFav(root.entry)
                  anchors.right: parent.right
                  anchors.top: parent.top
                  width: Style.space(34)
                  height: Style.space(34)

                  Slab {
                    anchors.fill: parent
                    glass: root.glass
                    light: root.light
                    fg: root.fg
                    accent: root.accent
                    surface: root.surface
                    radius: root.glass ? height / 2 : root.radius
                    hot: pageHeartArea.containsMouse
                    marked: pageHeart.on
                  }

                  Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                    textFormat: Text.PlainText
                    text: pageHeart.on ? "\u{F02D1}" : "\u{F02D5}"
                    color: pageHeart.on ? root.accent : root.fg
                    font.family: root.iconFamily
                    font.pixelSize: Style.font.icon
                  }

                  MouseArea {
                    id: pageHeartArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleFav(root.entry)
                  }
                }
              }

              // An app's screenshot, from the copies shipped with this plugin
              Loader {
                id: pageShot
                readonly property string file: Model.shotFile(root.shots, root.entry)
                active: file !== ""
                visible: active
                width: parent.width
                // The picture's own shape once it is read; a usual window shape until then
                height: active && item ? item.wanted : 0
                sourceComponent: Component {
                  Image {
                    readonly property int wanted: status === Image.Ready && implicitWidth > 0 ? Math.round(pageShot.width * implicitHeight / implicitWidth) : Math.round(pageShot.width * 0.56)
                    source: Qt.resolvedUrl(pageShot.file)
                    sourceSize.width: 440
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                  }
                }
              }

              // A theme's preview picture, from the copies shipped with this plugin
              Loader {
                id: pagePreview
                readonly property string file: Model.previewFile(root.previews, root.entry)
                active: file !== ""
                visible: active
                width: parent.width
                height: active ? Math.round(width * 248 / 440) : 0
                sourceComponent: Component {
                  Image {
                    source: Qt.resolvedUrl(pagePreview.file)
                    sourceSize.width: 440
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    smooth: true
                    asynchronous: true
                  }
                }
              }

              // A theme's own colours
              Row {
                visible: root.entry !== null && root.entry.colors.length > 0
                spacing: Style.space(5)

                Repeater {
                  model: root.entry ? root.entry.colors : []

                  Rectangle {
                    required property string modelData
                    width: Style.space(18)
                    height: Style.space(18)
                    radius: root.glass ? width / 2 : root.radius
                    color: modelData
                    border.width: 1
                    border.color: root.tint(0.25)
                  }
                }
              }

              Text {
                visible: text !== ""
                width: parent.width
                textFormat: Text.PlainText
                text: root.entry ? (root.entry.about !== "" ? root.entry.about : root.entry.summary) : ""
                wrapMode: Text.WordWrap
                maximumLineCount: 12
                elide: Text.ElideRight
                lineHeight: 1.15
                color: root.fg
                opacity: 0.85
                font.family: root.family
                font.pixelSize: Style.font.body
              }

              // Information: source, package, size, last update
              Column {
                id: infoBlock
                readonly property var rows: root.info(root.entry)
                visible: rows.length > 0
                width: parent.width
                spacing: Style.space(3)

                Repeater {
                  model: infoBlock.rows

                  Item {
                    id: infoRow
                    required property var modelData
                    width: infoBlock.width
                    height: infoValue.implicitHeight

                    Text {
                      id: infoKey
                      width: Style.space(96)
                      textFormat: Text.PlainText
                      text: infoRow.modelData[0]
                      elide: Text.ElideRight
                      color: root.fg
                      opacity: 0.55
                      font.family: root.family
                      font.pixelSize: Style.font.bodySmall
                    }

                    Text {
                      id: infoValue
                      anchors.left: infoKey.right
                      anchors.right: parent.right
                      textFormat: Text.PlainText
                      text: infoRow.modelData[1]
                      wrapMode: Text.WordWrap
                      color: root.fg
                      font.family: root.family
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }
              }

              // Where it comes from, in one sentence, and what that is not
              Item {
                id: trustBlock
                readonly property string line: root.trust(root.entry)
                visible: line !== ""
                width: parent.width
                height: visible ? trustText.implicitHeight + Style.space(16) : 0

                Rectangle {
                  anchors.fill: parent
                  radius: root.radius
                  color: root.tint(0.05)
                  border.width: 1
                  border.color: root.tint(0.1)
                }

                Text {
                  id: trustText
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: Style.space(10)
                  textFormat: Text.PlainText
                  text: trustBlock.line + " " + root.tr("safeNote")
                  wrapMode: Text.WordWrap
                  lineHeight: 1.1
                  color: root.fg
                  opacity: 0.8
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                }
              }

              Item {
                width: parent.width
                height: appNote.implicitHeight

                Text {
                  id: appMark
                  readonly property bool good: root.onComputer === "yes" || root.appInstalled
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: good ? "\u{F05E0}" : "\u{F059F}"
                  color: good ? root.accent : root.fg
                  opacity: good ? 1 : 0.6
                  font.family: root.iconFamily
                  font.pixelSize: Style.font.icon
                }

                Text {
                  id: appNote
                  anchors.left: appMark.right
                  anchors.leftMargin: Style.space(8)
                  anchors.right: parent.right
                  textFormat: Text.PlainText
                  text: (root.onComputer === "yes" ? root.tr("onComputer") + "  \u00B7  " : "") + (root.appInstalled ? root.tr("appInstalled") : root.tr("appMissing"))
                  elide: Text.ElideRight
                  color: root.fg
                  opacity: appMark.good ? 1 : 0.7
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                }
              }

              // More like this: a few entries of the same kind, one click away
              Column {
                id: likeBlock
                visible: root.entry !== null && root.similar.length > 0
                width: parent.width
                spacing: Style.space(6)

                Text {
                  textFormat: Text.PlainText
                  text: root.tr("moreLike")
                  color: root.fg
                  opacity: 0.55
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }

                Row {
                  spacing: Style.space(6)

                  Repeater {
                    model: likeBlock.visible ? root.similar : []

                    Item {
                      id: like
                      required property var modelData
                      width: (likeBlock.width - Style.space(6) * 4) / 5
                      height: Style.space(74)

                      Slab {
                        anchors.fill: parent
                        glass: root.glass
                        light: root.light
                        fg: root.fg
                        accent: root.accent
                        surface: root.surface
                        radius: root.radius
                        raised: false
                        hot: likeArea.containsMouse
                      }

                      Logo {
                        id: likeLogo
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: Style.space(8)
                        width: Style.space(36)
                        height: Style.space(36)
                        entry: like.modelData
                        file: root.entryFile(like.modelData)
                        plate: root.entryPlate(like.modelData)
                        glass: root.glass
                        accent: root.accent
                        family: root.family
                        corner: root.radius
                      }

                      Text {
                        anchors.top: likeLogo.bottom
                        anchors.topMargin: Style.space(6)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Style.space(3)
                        anchors.rightMargin: Style.space(3)
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: like.modelData.name
                        elide: Text.ElideRight
                        color: root.fg
                        font.family: root.family
                        font.pixelSize: Style.font.bodySmall
                      }

                      MouseArea {
                        id: likeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openEntry(like.modelData)
                      }
                    }
                  }
                }
              }
            }
          }

          // How far down the page you are
          Rectangle {
            visible: pageFlick.interactive
            anchors.right: parent.right
            anchors.rightMargin: Style.space(5)
            y: pageFlick.y + pageFlick.visibleArea.yPosition * pageFlick.height
            width: Style.space(3)
            height: Math.max(Style.space(18), pageFlick.visibleArea.heightRatio * pageFlick.height)
            radius: root.glass ? width / 2 : 0
            color: root.tint(0.3)
          }

          Rectangle {
            visible: pageFlick.interactive
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: pageFlick.bottom
            anchors.leftMargin: Style.space(14)
            anchors.rightMargin: Style.space(14)
            height: 1
            color: root.tint(0.12)
          }

          Flow {
            id: pageActions
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Style.space(14)
            spacing: Style.space(8)

            Repeater {
              model: root.actions

              Item {
                id: act
                required property string modelData
                required property int index
                readonly property bool hot: root.action === act.index || actArea.containsMouse
                readonly property bool primary: act.index === 0
                readonly property bool done: act.modelData === "apply" && root.themeCurrent
                width: actText.implicitWidth + actIcon.implicitWidth + Style.space(34)
                height: Style.space(34)

                Slab {
                  anchors.fill: parent
                  glass: root.glass
                  light: root.light
                  fg: root.fg
                  accent: root.accent
                  surface: root.surface
                  radius: root.glass ? height / 2 : root.radius
                  filled: act.primary && !act.done
                  marked: act.done
                  hot: act.hot
                }

                Text {
                  id: actIcon
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(13)
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                  textFormat: Text.PlainText
                  text: act.modelData === "apply" ? (act.done ? "\u{F012C}" : "\u{F0379}") : act.modelData === "wear" ? (root.wearing ? "\u{F012C}" : "\u{F03D8}") : act.modelData === "install" ? "\u{F01DA}" : act.modelData === "update" ? "\u{F06B0}" : act.modelData === "remove" ? "\u{F0A7A}" : act.modelData === "openApp" ? "\u{F04DC}" : "\u{F03CC}"
                  color: act.done ? root.accent : act.primary ? root.accentInk : root.fg
                  font.family: root.iconFamily
                  font.pixelSize: Style.font.icon
                }

                Text {
                  id: actText
                  anchors.left: actIcon.right
                  anchors.leftMargin: Style.space(8)
                  anchors.verticalCenter: actIcon.verticalCenter
                  textFormat: Text.PlainText
                  text: act.modelData === "apply" ? root.tr(act.done ? "applied" : "applyTheme") : act.modelData === "wear" ? root.tr(root.wearing ? "wearing" : root.glass ? "wearTerminal" : "wear") : root.tr(act.modelData)
                  color: act.done ? root.accent : act.primary ? root.accentInk : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                  font.bold: act.primary
                }

                MouseArea {
                  id: actArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.run(act.modelData)
                }
              }
            }
          }
        }

        Loader {
          id: mineLoader
          visible: root.showMine
          width: parent.width
          height: item ? item.implicitHeight : 0
          active: root.showMine
          sourceComponent: Component { MyThemes { store: root } }
        }

        // The small menu behind a right click on the bar button
        Column {
          visible: root.showMenu && !root.menuAsk
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: root.showMenu ? root.menuRows : []

            Item {
              id: menuRow
              required property string modelData
              required property int index
              readonly property bool hot: root.cursor === menuRow.index || menuRowArea.containsMouse
              readonly property bool last: menuRow.modelData === "turnOff"
              width: parent.width
              height: Style.space(38)

              Slab {
                anchors.fill: parent
                glass: root.glass
                light: root.light
                fg: root.fg
                accent: root.accent
                surface: root.surface
                radius: root.radius
                hot: menuRow.hot
              }

              Text {
                id: menuRowIcon
                anchors.left: parent.left
                anchors.leftMargin: Style.space(13)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                textFormat: Text.PlainText
                text: menuRow.modelData === "open" ? "\u{F04DC}" : menuRow.modelData === "menuMini" ? "\u{F0349}" : "\u{F0425}"
                color: menuRow.last ? root.fg : root.accent
                opacity: menuRow.last ? 0.7 : 1
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              Text {
                anchors.left: menuRowIcon.right
                anchors.leftMargin: Style.space(10)
                anchors.right: parent.right
                anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: menuRowIcon.verticalCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.tr(menuRow.modelData === "open" ? (root.appInstalled ? "openApp" : "open") : menuRow.modelData)
                color: root.fg
                font.family: root.family
                font.pixelSize: Style.font.body
              }

              MouseArea {
                id: menuRowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: root.cursor = menuRow.index
                onClicked: root.menuRun(menuRow.modelData)
              }
            }
          }

          Text {
            width: parent.width
            topPadding: Style.space(4)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: "Omarchy Store  \u00b7  " + root.tr("version").arg(Model.VERSION)
            color: root.fg
            opacity: 0.55
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        // "Turn it off?": Cancel is where the keyboard starts; nothing happens without the second click
        Column {
          visible: root.showMenu && root.menuAsk
          width: parent.width
          spacing: Style.space(10)

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.tr("turnOffAsk")
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.body
          }

          Item {
            width: parent.width
            height: turnOnLine.implicitHeight + Style.space(14)

            Rectangle {
              anchors.fill: parent
              radius: Style.space(4)
              color: root.tint(0.08)
              border.width: 1
              border.color: root.tint(0.14)
            }

            Text {
              id: turnOnLine
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.margins: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              wrapMode: Text.WrapAnywhere
              textFormat: Text.PlainText
              text: "omarchy plugin enable " + Model.PLUGIN_ID
              color: root.fg
              font.family: root.iconFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          Row {
            spacing: Style.space(8)

            Repeater {
              model: root.showMenu && root.menuAsk ? ["cancel", "turnOffYes"] : []

              Item {
                id: answer
                required property string modelData
                required property int index
                readonly property bool hot: root.menuChoice === answer.index || answerArea.containsMouse
                width: answerText.implicitWidth + Style.space(30)
                height: Style.space(34)

                Slab {
                  anchors.fill: parent
                  glass: root.glass
                  light: root.light
                  fg: root.fg
                  accent: root.accent
                  surface: root.surface
                  radius: root.glass ? height / 2 : root.radius
                  filled: answer.index === 0
                  hot: answer.hot
                }

                Text {
                  id: answerText
                  anchors.centerIn: parent
                  anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                  textFormat: Text.PlainText
                  text: root.tr(answer.modelData)
                  color: answer.index === 0 ? root.accentInk : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.body
                  font.bold: answer.index === 0
                }

                MouseArea {
                  id: answerArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onPositionChanged: root.menuChoice = answer.index
                  onClicked: root.menuAnswer(answer.index === 1)
                }
              }
            }
          }
        }

        // Shortcuts into the full store app
        Rectangle {
          visible: !root.showMenu
          width: parent.width
          height: 1
          color: root.tint(0.12)
        }

        Item {
          visible: !root.showMenu
          width: parent.width
          height: openButton.implicitHeight

          Button {
            id: openButton
            anchors.left: parent.left
            iconText: "\u{F04DC}"
            text: root.tr("open")
            foreground: root.fg
            accent: root.accent
            fontFamily: root.family
            onClicked: root.launch("store")
          }

          Row {
            anchors.right: parent.right
            spacing: Style.space(4)

            Button {
              iconText: "\u{F06B0}"
              text: root.tr("updates")
              foreground: root.fg
              accent: root.accent
              fontFamily: root.family
              onClicked: root.openUpdates()
            }

            Button {
              iconText: "\u{F003B}"
              text: root.tr("installed")
              foreground: root.fg
              accent: root.accent
              fontFamily: root.family
              onClicked: root.launch("installed")
            }
          }
        }

        // Under "Installed": one slim line: "Check for update" and the version that is running. The check reads a
        // version number only; the plugin never updates itself and never fetches code.
        Item {
          visible: !root.showMenu
          width: parent.width
          height: Math.max(versionLine.implicitHeight, miniSwitch.height)

          // Mini, right on the front: a small switch under "Open Omarchy Store" (the same choice as Settings, View).
          Row {
            id: miniSwitch
            anchors.left: parent.left
            anchors.leftMargin: grip.atLeft ? Style.space(22) : Style.space(2)   // clear of the grip
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(16)
            spacing: Style.space(6)

            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(28)
              height: Style.space(14)
              radius: height / 2
              color: root.mini ? root.glow(0.45) : root.tint(miniSwitchArea.containsMouse ? 0.2 : 0.12)
              border.width: 1
              border.color: root.mini ? root.glow(0.8) : root.tint(0.22)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(10)
                height: width
                radius: width / 2
                x: root.mini ? parent.width - width - Style.space(2) : Style.space(2)
                color: root.mini ? root.accent : root.fg
                opacity: root.mini ? 1 : 0.7
                Behavior on x { NumberAnimation { duration: 120 } }
              }
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.tr("viewMini")
              color: root.mini ? root.accent : root.fg
              opacity: root.mini || miniSwitchArea.containsMouse ? 1 : 0.7
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }
          }
          MouseArea {
            id: miniSwitchArea
            anchors.fill: miniSwitch
            anchors.margins: -Style.space(5)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.hostWidget) root.hostWidget.save("mini", root.mini ? "" : "on")
          }

          Row {
            id: versionLine
            anchors.right: parent.right
            anchors.rightMargin: grip.atLeft ? Style.space(10) : Style.space(22)   // clear of the grip
            spacing: Style.space(6)

            Text {
              id: checkLink
              readonly property bool live: root.checkState === "" || root.checkState === "failed"
              textFormat: Text.PlainText
              text: root.checkState === "running" ? root.tr("checking") : root.checkState === "same" ? root.tr("upToDate")
                : root.checkState === "newer" ? root.tr("newVersion").arg(root.newVersion) : root.checkState === "failed" ? root.tr("checkFailed") : root.tr("checkUpdate")
              color: root.checkState === "" || root.checkState === "newer" ? root.accent : root.fg
              opacity: root.checkState === "same" || root.checkState === "running" ? 0.5 : (checkArea.containsMouse ? 1 : 0.9)
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
              font.underline: live && checkArea.containsMouse

              MouseArea {
                id: checkArea
                anchors.fill: parent
                anchors.margins: -Style.space(4)
                enabled: checkLink.live
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.checkUpdate()
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "\u00b7"
              color: root.fg
              opacity: 0.5
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              textFormat: Text.PlainText
              text: root.tr("version").arg(Model.VERSION)
              color: root.fg
              opacity: 0.6
              font.family: root.family
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }

      // The grip: drag it and the panel follows, wider or taller, while you drag. Twice = back to the usual size.
      // It sits in the corner away from the bar. Big enough for a finger.
      Item {
        id: grip
        readonly property bool below: !root.bar || root.bar.position !== "bottom"
        // on the side where the panel has room to grow: away from a bar at the right, away from the nearer screen edge
        readonly property bool atLeft: panel.barPos === "right" || (panel.barPos !== "left" && panel.anchorScreenPos.x + panel.anchorW / 2 > panel.screenW / 2)
        visible: !root.showMenu
        width: Style.space(24)
        height: width
        x: atLeft ? -panel.padding + Style.space(3) : parent.width - width + panel.padding - Style.space(3)
        y: below ? parent.height - height + panel.padding - Style.space(3) : -panel.padding + Style.space(3)
        rotation: below ? (atLeft ? 90 : 0) : (atLeft ? 180 : -90)

        Repeater {
          model: 3

          Rectangle {
            required property int index
            readonly property real reach: Style.space(8) + index * Style.space(6)
            x: grip.width - Style.space(6) - reach / 2 - width / 2 + Style.space(1)
            y: grip.height - Style.space(6) - reach / 2 - height / 2 + Style.space(1)
            width: reach * 1.42
            height: Math.max(2, Style.space(2))
            radius: height / 2
            rotation: -45
            color: gripArea.pressed || gripArea.containsMouse ? root.accent : root.fg
            opacity: gripArea.pressed || gripArea.containsMouse ? 1 : 0.5
          }
        }

        MouseArea {
          id: gripArea
          anchors.fill: parent
          anchors.margins: -Style.space(6)
          hoverEnabled: true
          preventStealing: true
          cursorShape: grip.below !== grip.atLeft ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
          property real offX: 0
          property real startY: 0
          property real startH: 0
          function spot(mouse) { return gripArea.mapToItem(null, mouse.x, mouse.y) }
          onPressed: function(mouse) {
            var g = spot(mouse)
            // Discover: start from the height it shows right now (whole shelves), read before the drag begins, so
            // nothing jumps on the first move
            var dsc = root.discoverOn ? discoverLoader.item : null, shown = dsc ? dsc.pageNow : 0
            root.sizeStart()
            offX = (grip.atLeft ? panel.cardOrigin.x : panel.cardOrigin.x + panel.contentWidth) - g.x
            startY = g.y
            startH = dsc ? Math.min(0, shown - root.fullPageH) : root.stretch
            if (dsc) root.liveH = Math.round(startH / root.unit)
          }
          onPositionChanged: function(mouse) {
            if (!pressed || !root.sizing) return
            var g = spot(mouse), edge = g.x + offX, c = panel.anchorScreenPos.x + panel.anchorW / 2, far = panel.screenW
            var w = panel.barPos === "left" ? edge - panel.cardOrigin.x : panel.barPos === "right" ? panel.cardOrigin.x + panel.contentWidth - edge
              : grip.atLeft ? Model.widthForRight(far - edge, far - c, panel.margin) : Model.widthForRight(edge, c, panel.margin)
            var h = startH + (grip.below ? 1 : -1) * (g.y - startY)
            root.sizeTo(Math.min(w, panel.availableCardWidth), root.discoverOn ? Math.min(0, h) : h)
          }
          onReleased: root.sizeEnd()
          onCanceled: root.sizeEnd()
          onDoubleClicked: root.sizeReset()
        }
      }
    }
  }
}
