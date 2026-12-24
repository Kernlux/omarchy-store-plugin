import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Omarchy Store bar button. Left click opens the mini store (Panel.qml); right click (or a long press on a touch
// screen) opens a small menu: the full store app, the mini store, and "Turn this plugin off".
// No timers and nothing in the background. It counts pending updates from package lists already on this computer: once when it
// loads, when the mini store opens, and when pacman's log changes (something was installed or updated).
BarWidget {
  id: root
  moduleName: "kernlux.omarchy-store"

  // A plain property so `omarchy agent look plugin --set count=7` can show each state.
  property int count: 0
  property var updates: []   // [{ name, from, to }], shown in the mini store

  // The shell reaches the mini store through these (omarchy-shell shell summon / hide, and switching between panels).
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function toggle() { if (panelLoader.item) panelLoader.item.toggle() }
  function openMenu() { if (panelLoader.item) panelLoader.item.openMenu() }
  // Turn this plugin off with Omarchy's own command, after the second click. Nothing is deleted and no setting is
  // written here; `omarchy plugin enable kernlux.omarchy-store` brings the button back.
  function turnOff() { Commons.Util.execArgv(["omarchy-plugin-disable", Model.PLUGIN_ID]) }
  // After an update, on a click: Omarchy's own restart of the shell, so the bar runs the new files.
  function restartShell() { Commons.Util.execArgv(["omarchy-restart-shell"]) }
  // "Update now": a visible terminal with one fixed line (Model.updateScript); it waits for Enter before it does anything
  function updatePlugin() { Commons.Util.execArgv([Model.UPDATE_TERMINAL, Model.updateScript()]) }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function injectPanel() {
    if (!panelLoader.item) return
    panelLoader.item.bar = root.bar
    panelLoader.item.anchorItem = button
    panelLoader.item.hostWidget = root
  }

  function launch(view) {
    var command = Model.command(view)
    if (command !== "" && root.bar) root.bar.run(command)
  }

  // The store page of one catalog entry, in the browser. One argument to xdg-open; no shell reads it.
  function openPage(kind, id) {
    var url = Model.pageUrl(kind, id)
    if (url !== "") Commons.Util.execArgv(["xdg-open", url])
  }

  // The same page inside the Omarchy Store app (see Model.openInAppScript). The page is passed as arguments.
  function openInApp(kind, id) {
    var path = Model.pagePath(kind, id), url = Model.pageUrl(kind, id)
    if (path !== "" && url !== "") Commons.Util.execArgv(["bash", "-c", Model.openInAppScript(), "omarchy-store", path, url])
  }

  // What the widget remembers: the look (Glass or Terminal), Glass's shade, the theme Terminal wears, the
  // language, the sort order, and the saved and recently viewed entries. A choice applies at once; the shell then saves it with the bar layout. Every value is checked.
  property var local: ({})
  readonly property var prefs: Object.assign({}, settings || {}, local)
  readonly property string look: Model.look(prefs.look)
  readonly property string shade: Model.glassMode(prefs.glass)
  readonly property string wear: Model.wearPref(prefs.wear)
  readonly property string sort: Model.sortMode(prefs.sort)
  readonly property string favs: Model.favsPref(prefs.favs)
  readonly property string recent: Model.recentPref(prefs.recent)
  readonly property string lang: Model.lang(prefs.lang)
  readonly property string mview: Model.viewPref(prefs.mview) || ""
  readonly property string size: Model.sizePref(prefs.size) || ""
  readonly property string mini: Model.miniPref(prefs.mini) || ""   // "on" = the mini view without big pictures
  readonly property string layout: Model.layoutPref(prefs.layout) || ""   // "" = not chosen yet: Colour cards, and the picker shows

  function save(key, value) {
    var checked = key === "look" ? Model.look(value) : key === "glass" ? Model.glassMode(value) : key === "wear" ? Model.wearPref(value) : key === "lang" ? Model.lang(value) : key === "sort" ? Model.sortMode(value) : key === "favs" ? Model.favsPref(value) : key === "recent" ? Model.recentPref(value) : key === "mview" ? Model.viewPref(value) : key === "size" ? Model.sizePref(value) : key === "layout" ? Model.layoutPref(value) : key === "mini" ? Model.miniPref(value) : null
    if (checked === null) return
    var next = Object.assign({}, local)
    next[key] = checked
    local = next
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.updateEntryInline !== "function") return
    var entry = JSON.parse(JSON.stringify(settings || {}))
    delete entry.theme   // a key older versions saved
    for (var k in next) { if (next[k] === "") delete entry[k]; else entry[k] = next[k] }
    root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function setLook(name) { save("look", name) }
  function setLang(code) { save("lang", code) }
  function setSort(mode) { save("sort", mode) }

  // Install, update or remove: handed to the Omarchy Store desktop app (see Model.handOffScript). Nothing is
  // installed, updated or removed by this widget.
  function handOff(action, id) {
    var what = Model.handOff(action), url = Model.pageUrl("app", id)
    if (what !== "" && url !== "") Commons.Util.execArgv(["bash", "-c", Model.handOffScript(), "omarchy-store", id, url, what])
  }

  // A theme that is already on this computer, put on the desktop with Omarchy's own command. The name is a checked
  // folder name and is passed as one argument.
  function applyTheme(name) {
    var theme = Model.themeArg(name)
    if (theme !== "") Commons.Util.execArgv(["omarchy-theme-set", theme])
  }

  // My themes: a theme on this computer, and the picture it starts with, put on the desktop with Omarchy's own
  // commands (omarchy-theme-set, omarchy-theme-bg-set). Folder and file names are checked and passed as arguments.
  function useTheme(name, key) {
    var use = Model.useThemeArgs(name, key)
    if (use) Commons.Util.execArgv(["bash", "-c", Model.useThemeScript(), "omarchy-store", use.name, use.kind, use.file])
  }

  // Screensavers: turn the chosen one on and the other screensaver plugins off, with Omarchy's own switches only.
  function useSaver(args) {
    if (Array.isArray(args) && args.length > 0 && args.length <= 41) Commons.Util.execArgv(["bash", "-c", Model.saverScript(), "omarchy-store"].concat(args))
  }
  // Omarchy's own screensaver, shown now (its own command; any key ends it).
  function previewSaver() { Commons.Util.execArgv(["omarchy-launch-screensaver", "force"]) }
  // A screensaver plugin's own settings page, opened the way Omarchy opens any plugin page.
  function saverSettings(id) {
    var plugin = Model.saverId(id)
    if (plugin !== "") Commons.Util.execArgv(["omarchy-shell", "shell", "summon", plugin])
  }

  // My themes: remove a theme you installed, after the second click, with Omarchy's own omarchy-theme-remove.
  function removeTheme(name) {
    var gone = Model.myThemeArg(name)
    if (gone !== "") Commons.Util.execArgv(["bash", "-c", Model.removeThemeScript(), "omarchy-store", gone])
  }

  // One of the store's own More or Community pages, in the browser. The address comes from a fixed list.
  function openLink(id) {
    var link = Model.linkUrl(id)
    if (link !== "") Commons.Util.execArgv(["xdg-open", link])
  }

  property string systemLang: Model.systemLanguage("", Quickshell.env("LANG"))
  readonly property string language: lang !== "" ? lang : systemLang
  property var words: ({})
  property var english: ({})

  function tr(key) { return Model.word(words, key) || Model.word(english, key) || key }
  function trn(key, n) { return Model.wordFor(words, language, key, n) || Model.wordFor(english, "en", key, n) || key }

  BoundedFile {
    path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/language"
    kind: "language"
    onLoaded: function(text) { root.systemLang = Model.systemLanguage(text, Quickshell.env("LANG")) }
  }

  FileView {
    path: Qt.resolvedUrl("i18n/en.json").toString().replace(/^file:\/\//, "")
    printErrors: false
    onLoaded: root.english = Model.parseStrings(text())
  }

  FileView {
    path: Qt.resolvedUrl("i18n/" + root.language + ".json").toString().replace(/^file:\/\//, "")
    printErrors: false
    onLoaded: root.words = Model.parseStrings(text())
    onLoadFailed: root.words = ({})
  }

  function countUpdates() {
    if (!updatesProcess.running) updatesProcess.running = true
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onOpenedChanged: if (opened) countUpdates()
  Component.onCompleted: countUpdates()


  Process {
    id: updatesProcess
    command: ["bash", "-c", Model.updatesCommand()]
    stdout: StdioCollector {
      onStreamFinished: { root.updates = Model.parseUpdates(text); root.count = root.updates.length }
    }
  }

  // pacman writes a line here whenever packages change; the file itself is never read.
  FileView {
    path: "/var/log/pacman.log"
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: root.countUpdates()
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // The slot is kept by an empty item; the store icon is drawn over it below, larger than a line glyph would be.
    iconComponent: Component {
      Item {
        width: Style.space(12)
        height: Style.space(12)
      }
    }
    // No number on the bar: the count is in the tooltip and inside the mini store.
    tooltipText: root.opened ? "" : (root.count > 0 ? root.trn("pending", root.count).arg(Model.num(root.count)) : "Omarchy Store")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.openMenu()
      else root.toggle()
    }
  }

  // Touch: a long press is the right click
  TapHandler {
    acceptedDevices: PointerDevice.TouchScreen
    onLongPressed: root.openMenu()
  }

  // The official Omarchy Store icon, as shipped with the store app. Full colour needs more room than the bar's
  // line glyphs to stay readable, so it fills the icon slot.
  Image {
    readonly property real side: Math.min(Style.space(20), Style.bar.iconSlot - Style.space(6))
    // On a vertical bar the button is as wide as the bar, so the icon sits in its middle.
    readonly property bool upright: root.bar ? root.bar.vertical === true : false
    width: side
    height: side
    x: Math.round(upright ? button.x + (button.width - side) / 2 : button.x + button.width - (Style.bar.iconSlot + side) / 2)
    y: Math.round(button.y + (button.height - side) / 2)
    source: Qt.resolvedUrl("assets/icon.png")
    sourceSize: Qt.size(128, 128)
    smooth: true
    mipmap: true
  }
}
