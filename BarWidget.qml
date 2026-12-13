import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Omarchy Store bar button. Left click opens the mini store (Panel.qml), right click opens the full store app.
// No timers and no network. It counts pending updates from package lists already on this computer: once when it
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

  // Glass or Terminal: the one setting this plugin keeps, saved by the shell with the bar layout.
  property string chosenLook: ""
  readonly property string look: Model.look(chosenLook !== "" ? chosenLook : (settings ? settings.look : ""))

  function setLook(name) {
    if (Model.look(name) === look) return
    chosenLook = Model.look(name)   // switches at once; the shell then remembers it
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.updateEntryInline !== "function") return
    var entry = JSON.parse(JSON.stringify(settings || {}))
    entry.look = Model.look(name)
    root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  // The language: the shell's own, or one picked in the widget's Settings (saved like the look). The widget reads
  // its own word lists, so it works the same on every Omarchy version.
  property string chosenLang: "-"
  readonly property string lang: Model.lang(chosenLang !== "-" ? chosenLang : (settings ? settings.lang : ""))
  property string systemLang: Model.systemLanguage("", Quickshell.env("LANG"))
  readonly property string language: lang !== "" ? lang : systemLang
  property var words: ({})
  property var english: ({})

  function setLang(code) {
    var next = Model.lang(code)
    if (next === lang) return
    chosenLang = next
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.updateEntryInline !== "function") return
    var entry = JSON.parse(JSON.stringify(settings || {}))
    if (next === "") delete entry.lang; else entry.lang = next
    root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function tr(key) { return Model.word(words, key) || Model.word(english, key) || key }
  function trn(key, n) { return Model.wordFor(words, language, key, n) || Model.wordFor(english, "en", key, n) || key }

  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/language"
    printErrors: false
    onLoaded: root.systemLang = Model.systemLanguage(text(), Quickshell.env("LANG"))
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
      if (mouseButton === Qt.RightButton) root.launch("store")
      else root.toggle()
    }
  }

  // The official Omarchy Store icon, as shipped with the store app. Full colour needs more room than the bar's
  // line glyphs to stay readable, so it fills the icon slot.
  Image {
    readonly property real side: Math.min(Style.space(20), Style.bar.iconSlot - Style.space(6))
    width: side
    height: side
    x: Math.round(button.x + button.width - (Style.bar.iconSlot + side) / 2)
    y: Math.round(button.y + (button.height - side) / 2)
    source: Qt.resolvedUrl("assets/icon.png")
    sourceSize: Qt.size(128, 128)
    smooth: true
    mipmap: true
  }
}
