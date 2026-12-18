import QtQuick
import Quickshell
import Quickshell.Io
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
  property var icons: ({})                  // ids of the app icons shipped with this plugin
  property var previews: ({})               // ids of the theme previews shipped with this plugin
  property bool showHelp: false             // the Store Helper is open
  property string helpQuery: ""
  readonly property var help: showHelp ? Model.helperAnswer(helpQuery, catalog ? catalog.items : []) : null

  readonly property int count: hostWidget ? hostWidget.count : 0
  readonly property var updates: hostWidget ? hostWidget.updates : []
  readonly property bool front: !listing && !entry && !showUpdates && !showSettings && !showHelp
  readonly property var sections: catalog ? (group === "plugins" ? catalog.pluginSections : catalog.sections) : []
  readonly property string language: hostWidget ? hostWidget.language : "en"
  readonly property string translationFile: Model.translationFile(language)
  onTranslationFileChanged: { translations = null; assemble() }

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
  readonly property var listed: showHelp ? (help ? help.items : []) : query !== "" ? Model.search(catalog ? catalog.items : [], query, sortView && sort !== "" ? 400 : 60) : sectionList
  readonly property var shown: sortView && sort !== "" ? Model.sortItems(listed, sort) : listed
  // The store app's own catalog when the app is installed and has one; otherwise the copy shipped with this plugin.
  readonly property string appCatalogPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/omarchy-store/catalog.json"
  readonly property string shippedCatalogPath: Qt.resolvedUrl("assets/catalog.json").toString().replace(/^file:\/\//, "")
  property bool useShipped: false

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

  function reset() { section = ""; sectionTitle = ""; sectionList = []; freshAll = []; freshCat = ""; freshDay = ""; freshCatName = ""; freshMenu = ""; sortOpen = false; cursor = 0 }

  onOpenedChanged: {
    filterInput.text = ""
    query = ""
    entry = null
    showUpdates = false
    showSettings = false
    reset()
    group = ""
    if (!opened) { catalog = null; baseCatalog = null; pluginList = null; translations = null; catalogState = "loading"; useShipped = false; appInstalled = false; icons = ({}); previews = ({}); api = Model.parseApi(""); apiFromHome = false; base = Model.parseBase(""); removeOk = ""; installed = Model.parseInstalled("") }
  }
  onQueryChanged: { cursor = 0; entry = null; sortOpen = false; if (query !== "") { showUpdates = false; showSettings = false } }

  function applyCatalog(text) {
    var r = Model.parseCatalog(text)
    if (!r.valid && !useShipped) { Qt.callLater(function() { root.useShipped = root.opened }); return }   // no app catalog: load the shipped copy
    baseCatalog = r.valid ? r : null
    catalogState = r.valid ? "ready" : "missing"
    assemble()
  }

  function assemble() { catalog = Model.assemble(baseCatalog, pluginList, translations) }

  function sectionName(s) {
    return s.id === "featured" ? root.tr("featured") : s.id === "new" ? root.tr("newApps") : s.id === "themes" ? root.tr("themes") : s.id === "plugins" ? root.tr("plugins") : s.name
  }

  function openSection(index) {
    var s = sections[index]
    if (!s) return
    if (s.id === "plugins") { group = "plugins"; cursor = 0; return }
    sectionList = Model.sectionItems(catalog, s.id)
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
    if (showSettings) { if (dx < 0) back(); return }
    if (showHelp && !entry) { if (shown.length > 0) cursor = Math.max(0, Math.min(shown.length - 1, cursor + dy)); return }
    if (showUpdates) {
      if (dx < 0) { back(); return }
      if (updates.length > 0) cursor = Math.max(0, Math.min(updates.length - 1, cursor + dy))
    } else if (entry) {
      action = Math.max(0, Math.min(actions.length - 1, action + dx + dy))
    } else if (listing) {
      if (dx < 0 && query === "") { back(); return }
      if (shown.length > 0) cursor = Math.max(0, Math.min(shown.length - 1, cursor + dy))
    } else if (sections.length > 0) {
      cursor = Math.max(0, Math.min(sections.length - 1, cursor + dx + dy * 2))
    }
  }

  function activate(index) {
    if (showSettings) return
    if (showHelp && !entry) { if (shown[index]) { cursor = index; action = 0; entry = shown[index] } return }
    if (showUpdates) { launch("updates"); return }
    if (entry) { run(actions[action]); return }
    if (!listing) { openSection(index); return }
    if (shown[index]) { cursor = index; action = 0; entry = shown[index] }
  }

  // The front page, from anywhere: a click on the Omarchy Store wordmark.
  function goHome() { showHelp = false; helpQuery = ""; filterInput.text = ""; entry = null; showUpdates = false; showSettings = false; group = ""; reset() }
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
  readonly property string onComputer: handsOff ? Model.isInstalled(installed, entry) : ""
  readonly property var actions: (entry && Model.wearOf(entry) !== "" ? ["wear"] : []).concat(handOffs.filter(function(a) { return a !== "remove" }))
    .concat(appInstalled ? ["openApp", "openWeb"] : ["openWeb"]).concat(handOffs.indexOf("remove") !== -1 ? ["remove"] : [])   // Remove comes last and is never the highlighted button
  readonly property bool wearing: entry !== null && worn !== null && !glass && entry.kind === "theme" && worn.id === entry.id

  function run(name) {
    if (name === "wear") { if (hostWidget && entry) { hostWidget.save("wear", Model.wearOf(entry)); hostWidget.setLook("terminal") } }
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
    else if (showSettings) showSettings = false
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

  function facts(e) {
    var out = [e.kind === "theme" ? root.tr("themes") : e.kind === "plugin" ? root.tr("plugins") + ": " + e.tag : e.tag]
    if (e.by !== "") out.push(root.tr("by").arg(e.by))
    if (e.license !== "") out.push(e.license)
    if (e.version !== "") out.push(e.version)
    if (e.kind === "plugin") out.push(e.verified ? root.tr("verified") : root.tr("unverified"))
    return out.filter(function(s) { return s !== "" }).join("  ·  ")
  }


  Loader {
    active: root.opened && !root.useShipped
    sourceComponent: Component {
      BoundedFile {
        path: root.appCatalogPath
        kind: "catalog"
        onLoaded: function(text) { root.applyCatalog(text) }
        onFailed: root.applyCatalog("")
      }
    }
  }

  Loader {
    active: root.opened && root.useShipped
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
    active: root.opened
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/icons/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: root.icons = Model.parseIconIndex(text())
      }
    }
  }

  Loader {
    active: root.opened
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/previews/index.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: root.previews = Model.parseIconIndex(text())
      }
    }
  }

  Loader {
    active: root.opened
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl("assets/plugins.json").toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.pluginList = Model.parsePlugins(text()); root.assemble() }
      }
    }
  }

  // The store's translations of category names and app texts, for the shell's language (English needs none)
  Loader {
    active: root.opened && root.translationFile !== ""
    sourceComponent: Component {
      FileView {
        path: Qt.resolvedUrl(root.translationFile).toString().replace(/^file:\/\//, "")
        printErrors: false
        onLoaded: { root.translations = Model.parseTranslations(text()); root.assemble() }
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
        onExited: function(exitCode) { root.appInstalled = exitCode === 0 }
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

  // Which packages are on this computer: asked once per opening, and only when there is a button to decide on.
  Loader {
    active: root.opened && root.handsOff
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
    contentWidth: panel.fittedContentWidth(Style.space(464))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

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
        else if (event.key === Qt.Key_PageDown) { root.move(0, 5); event.accepted = true }
        else if (event.key === Qt.Key_PageUp) { root.move(0, -5); event.accepted = true }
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
        width: parent.width
        spacing: Style.space(10)

        // Header: the official Omarchy Store wordmark, and the look switch
        Item {
          width: parent.width
          height: Style.space(26)

          // Dark looks: the official lockup. Light looks: the official icon and light-background wordmark on a glass pill.
          Image {
            id: wordmark
            visible: !root.light
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(24)
            width: Math.round(height * 480 / 71)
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
                height: Style.space(10)
                width: Math.round(height * 1002 / 80)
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
          width: parent.width
          height: Style.space(34)

          Rectangle {
            anchors.fill: parent
            radius: root.glass ? height / 2 : root.radius
            color: root.tint(0.07)
            border.width: 1
            border.color: root.tint(0.14)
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
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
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

        // Inside a category or an entry's page: where you are, and the way back
        Item {
          visible: root.showHelp || root.showSettings || root.showUpdates || root.entry !== null || ((root.section !== "" || root.group !== "") && root.query === "")
          width: parent.width
          height: backButton.implicitHeight

          Button {
            id: backButton
            anchors.left: parent.left
            iconText: "\u{F004D}"
            text: root.showHelp ? (root.glass ? root.tr("helper") : "~/store/helper")
                : root.showSettings ? (root.glass ? root.tr("settings") : "~/store/settings")
                : root.showUpdates ? (root.glass ? root.tr("updates") : "~/store/updates")
                : root.glass ? (root.query !== "" ? root.tr("searchTitle") : root.section !== "" ? root.sectionTitle : root.tr("plugins"))
                             : (root.query !== "" ? "~/store" : root.section !== "" ? "~/store/" + root.section.replace("plugin:", "plugins/") : "~/store/plugins")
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
            text: Model.num(root.showUpdates ? root.count : root.section !== "" ? root.sectionList.length : root.catalog ? root.catalog.pluginCount : 0)
            color: root.fg
            opacity: 0.55
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        // Front page: the store's categories
        Grid {
          id: grid
          visible: root.front && root.sections.length > 0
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
              height: Style.space(38)

              // Terminal: a keycap, with its lower lip
              Rectangle {
                visible: !root.glass
                anchors.fill: parent
                anchors.topMargin: Style.space(2)
                radius: root.radius
                color: root.tint(0.2)
              }

              Rectangle {
                anchors.fill: parent
                anchors.bottomMargin: root.glass ? 0 : Style.space(2)
                radius: root.radius
                color: root.glass ? root.tint(tile.hot ? 0.16 : 0.07) : Qt.tint(root.surface, root.tint(tile.hot ? 0.2 : 0.08))
                border.width: 1
                border.color: tile.hot ? root.glow(0.6) : root.tint(0.13)
              }

              Text {
                id: tileIcon
                anchors.left: parent.left
                anchors.leftMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                textFormat: Text.PlainText
                text: Model.glyph(tile.modelData.id)
                color: root.accent
                font.family: root.iconFamily
                font.pixelSize: Style.font.icon
              }

              Text {
                anchors.left: tileIcon.right
                anchors.leftMargin: Style.space(8)
                anchors.right: tileCount.left
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: tileIcon.verticalCenter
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
                anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: tileIcon.verticalCenter
                textFormat: Text.PlainText
                text: Model.num(tile.modelData.count)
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

        // Notes: no catalog, or nothing found
        Text {
          visible: root.catalogState === "missing" || (root.catalogState === "ready" && root.query !== "" && root.shown.length === 0)
          width: parent.width
          textFormat: Text.PlainText
          text: root.catalogState === "missing" ? root.tr("noCatalog") : root.tr("noResults")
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
          height: Math.min(contentHeight, rowHeight * 10)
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
          height: Math.min(contentHeight, rowHeight * 9)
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

        // Sort: one drop-down above a category list or search results. Open, it lists its choices in place of the list.
        Item {
          id: sortDrop
          visible: root.sortView && root.listed.length > 1
          width: parent.width
          height: Style.space(30)

          Rectangle {
            anchors.fill: parent
            radius: root.glass ? Style.space(9) : root.radius
            color: root.sortOpen || root.sort !== "" ? root.glow(0.18) : root.tint(sortArea.containsMouse ? 0.14 : 0.06)
            border.width: 1
            border.color: root.sortOpen || root.sort !== "" ? root.glow(0.6) : root.tint(0.14)
          }

          Text {
            id: sortLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(10)
            textFormat: Text.PlainText
            text: root.tr("sort")
            color: root.fg
            opacity: 0.6
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            anchors.left: sortLabel.right
            anchors.right: sortArrow.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(6)
            textFormat: Text.PlainText
            text: root.sortName(root.sort)
            elide: Text.ElideRight
            color: root.sort !== "" ? root.accent : root.fg
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            id: sortArrow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: Style.space(10)
            textFormat: Text.PlainText
            text: root.sortOpen ? "\u25B4" : "\u25BE"
            color: root.fg
            opacity: 0.7
            font.family: root.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: sortArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.sortOpen = !root.sortOpen
          }
        }

        Column {
          visible: sortDrop.visible && root.sortOpen
          width: parent.width

          Repeater {
            model: sortDrop.visible && root.sortOpen ? Model.SORTS : []

            Item {
              id: sortChoice
              required property string modelData
              readonly property bool on: modelData === root.sort
              width: parent.width
              height: Style.space(30)

              Rectangle {
                anchors.fill: parent
                radius: root.radius
                color: sortChoice.on ? root.glow(0.18) : root.tint(sortChoiceArea.containsMouse ? 0.12 : 0)
              }

              Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: root.sortName(sortChoice.modelData)
                elide: Text.ElideRight
                color: sortChoice.on ? root.accent : root.fg
                font.family: root.family
                font.pixelSize: Style.font.body
              }

              MouseArea {
                id: sortChoiceArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.pickSort(sortChoice.modelData)
              }
            }
          }
        }

        // Apps and themes: a click opens the entry's page, here in the mini store
        ListView {
          id: list
          visible: (root.listing || root.showHelp) && !root.entry && !root.showUpdates && root.shown.length > 0 && !(root.freshView && root.freshMenu !== "") && !(sortDrop.visible && root.sortOpen)
          width: parent.width
          // Whole rows only: seven fit, the rest scroll.
          property real rowHeight: Style.space(44)
          height: Math.min(contentHeight, rowHeight * 7 + spacing * 6)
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
            width: list.width
            height: Math.max(rowText.implicitHeight, Style.space(30)) + Style.space(12)
            onHeightChanged: if (index === 0) list.rowHeight = height

            Rectangle {
              anchors.fill: parent
              radius: root.radius
              color: row.hot ? root.tint(0.12) : "transparent"
              border.width: row.hot && !root.glass ? 1 : 0
              border.color: root.glow(0.5)
            }

            Text {
              id: rowMark
              visible: !root.glass
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              anchors.top: rowText.top
              textFormat: Text.PlainText
              text: "\u276F"
              color: root.accent
              opacity: row.hot ? 1 : 0
              font.family: root.iconFamily
              font.pixelSize: Style.font.body
            }

            Item {
              id: rowLogo
              readonly property var of: row.modelData
              readonly property string file: Model.iconFile(root.icons, of) || Model.previewFile(root.previews, of)
              readonly property bool themed: of !== null && of.colors.length > 1
              width: Style.space(30)
              height: Style.space(30)
              anchors.left: parent.left
              anchors.leftMargin: root.glass ? Style.space(8) : Style.space(24)
              anchors.verticalCenter: parent.verticalCenter

              // No icon in the store for this one: its first letter (a theme wears its own two main colours)
              Rectangle {
                visible: rowLogo.file === ""
                anchors.fill: parent
                radius: root.glass ? width * 0.25 : root.radius
                color: rowLogo.themed ? rowLogo.of.colors[0] : root.glow(0.16)
                border.width: 1
                border.color: rowLogo.themed ? rowLogo.of.colors[1] : root.glow(0.35)
              }

              Text {
                visible: rowLogo.file === ""
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: rowLogo.of ? Model.initial(rowLogo.of.name) : ""
                color: rowLogo.themed ? rowLogo.of.colors[1] : root.accent
                font.family: root.family
                font.pixelSize: Math.round(rowLogo.width * 0.5)
                font.bold: true
              }

              // The app's own icon, from the copies shipped with this plugin
              Loader {
                anchors.fill: parent
                active: rowLogo.file !== ""
                sourceComponent: Component {
                  Image {
                    source: Qt.resolvedUrl(rowLogo.file)
                    sourceSize.height: 64
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    smooth: true
                    mipmap: true
                    asynchronous: true
                  }
                }
              }
            }

            Column {
              id: rowText
              anchors.left: rowLogo.right
              anchors.right: rowGo.left
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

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
                  anchors.right: parent.right
                  anchors.baseline: rowName.baseline
                  textFormat: Text.PlainText
                  text: root.freshView ? root.dayLabel(row.modelData.added) : root.sortView && root.sort === "new" ? root.dayLabel(row.modelData.when) : root.query === "" && !root.showHelp ? "" : (row.modelData.kind === "theme" ? root.tr("themes") : row.modelData.kind === "plugin" ? root.tr("plugins") : row.modelData.tag)
                  color: root.fg
                  opacity: 0.6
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

            Text {
              id: rowGo
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "\u{F0142}"
              color: root.fg
              opacity: row.hot ? 0.8 : 0.3
              font.family: root.iconFamily
              font.pixelSize: Style.font.icon
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: root.cursor = row.index
              onClicked: root.activate(row.index)
            }
          }
        }

        // An entry's page: what it is, then where to open it
        Item {
          visible: root.entry !== null
          width: parent.width
          height: page.implicitHeight + Style.space(28)

          Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: root.tint(0.06)
            border.width: 1
            border.color: root.tint(0.13)
          }

          Column {
            id: page
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(14)
            spacing: Style.space(8)

            Item {
              width: parent.width
              height: Math.max(pageLogo.height, pageHead.implicitHeight)

              Item {
                id: pageLogo
                readonly property var of: root.entry
                readonly property string file: Model.iconFile(root.icons, of) || Model.previewFile(root.previews, of)
                readonly property bool themed: of !== null && of.colors.length > 1
                width: Style.space(48)
                height: Style.space(48)
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                // No icon in the store for this one: its first letter (a theme wears its own two main colours)
                Rectangle {
                  visible: pageLogo.file === ""
                  anchors.fill: parent
                  radius: root.glass ? width * 0.25 : root.radius
                  color: pageLogo.themed ? pageLogo.of.colors[0] : root.glow(0.16)
                  border.width: 1
                  border.color: pageLogo.themed ? pageLogo.of.colors[1] : root.glow(0.35)
                }

                Text {
                  visible: pageLogo.file === ""
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: pageLogo.of ? Model.initial(pageLogo.of.name) : ""
                  color: pageLogo.themed ? pageLogo.of.colors[1] : root.accent
                  font.family: root.family
                  font.pixelSize: Math.round(pageLogo.width * 0.5)
                  font.bold: true
                }

                // The app's own icon, from the copies shipped with this plugin
                Loader {
                  anchors.fill: parent
                  active: pageLogo.file !== ""
                  sourceComponent: Component {
                    Image {
                      source: Qt.resolvedUrl(pageLogo.file)
                      sourceSize.height: 96
                      fillMode: Image.PreserveAspectCrop
                      clip: true
                      smooth: true
                      mipmap: true
                      asynchronous: true
                    }
                  }
                }
              }

              Column {
                id: pageHead
                anchors.left: pageLogo.right
                anchors.leftMargin: Style.space(12)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(4)

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.entry ? (root.glass ? "" : "# ") + root.entry.name : ""
                  elide: Text.ElideRight
                  color: root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.heading
                  font.bold: true
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.entry ? root.facts(root.entry) : ""
                  wrapMode: Text.WordWrap
                  color: root.accent
                  font.family: root.family
                  font.pixelSize: Style.font.bodySmall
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
                border.color: root.tint(0.12)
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

            Rectangle {
              width: parent.width
              height: 1
              color: root.tint(0.12)
            }

            Item {
              width: parent.width
              height: appNote.implicitHeight

              Text {
                id: appMark
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.appInstalled ? "\u{F05E0}" : "\u{F059F}"
                color: root.appInstalled ? root.accent : root.fg
                opacity: root.appInstalled ? 1 : 0.6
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
                opacity: root.appInstalled ? 1 : 0.7
                font.family: root.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            Flow {
              width: parent.width
              spacing: Style.space(8)

              Repeater {
                model: root.actions

                Item {
                  id: act
                  required property string modelData
                  required property int index
                  readonly property bool hot: root.action === act.index || actArea.containsMouse
                  readonly property bool primary: act.index === 0
                  width: actText.implicitWidth + actIcon.implicitWidth + Style.space(34)
                  height: Style.space(34)

                  Rectangle {
                    visible: !root.glass
                    anchors.fill: parent
                    anchors.topMargin: Style.space(2)
                    radius: root.radius
                    color: root.tint(0.2)
                  }

                  Rectangle {
                    anchors.fill: parent
                    anchors.bottomMargin: root.glass ? 0 : Style.space(2)
                    radius: root.glass ? height / 2 : root.radius
                    color: act.primary ? root.glow(act.hot ? 1 : 0.85)
                                       : (root.glass ? root.tint(act.hot ? 0.18 : 0.08) : Qt.tint(root.surface, root.tint(act.hot ? 0.22 : 0.1)))
                    border.width: 1
                    border.color: act.hot ? root.fg : root.tint(0.18)
                  }

                  Text {
                    id: actIcon
                    anchors.left: parent.left
                    anchors.leftMargin: Style.space(13)
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: root.glass ? 0 : -Style.space(1)
                    textFormat: Text.PlainText
                    text: act.modelData === "wear" ? (root.wearing ? "\u{F012C}" : "\u{F03D8}") : act.modelData === "install" ? "\u{F01DA}" : act.modelData === "update" ? "\u{F06B0}" : act.modelData === "remove" ? "\u{F0A7A}" : act.modelData === "openApp" ? "\u{F04DC}" : "\u{F03CC}"
                    color: act.primary ? root.accentInk : root.fg
                    font.family: root.iconFamily
                    font.pixelSize: Style.font.icon
                  }

                  Text {
                    id: actText
                    anchors.left: actIcon.right
                    anchors.leftMargin: Style.space(8)
                    anchors.verticalCenter: actIcon.verticalCenter
                    textFormat: Text.PlainText
                    text: act.modelData === "wear" ? root.tr(root.wearing ? "wearing" : root.glass ? "wearTerminal" : "wear") : root.tr(act.modelData)
                    color: act.primary ? root.accentInk : root.fg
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
        }

        // Shortcuts into the full store app
        Rectangle {
          width: parent.width
          height: 1
          color: root.tint(0.12)
        }

        Item {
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
      }
    }
  }
}
