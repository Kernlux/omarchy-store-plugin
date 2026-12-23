import QtQuick
import qs.Commons
import "Model.js" as Model

// The front page of the mini store. Discover opens first and follows the store's own Discover page: the featured
// cards, trending, the essentials, new apps, themes, what you looked at last. "Apps" is one shelf per category.
// Every shelf is moved through sideways (Shelf); app shelves are drawn in the layout the person chose.
Column {
  id: d

  property var store: null
  property string tab: "discover"          // discover or apps; the other tabs open pages the panel already has
  property var current: null               // the shelf the keyboard is on
  readonly property var page: store ? store.discover : null
  readonly property var cats: tab === "apps" && store && store.catalog ? store.catalog.sections.filter(function(s) { return s.count > 0 && ["featured", "new", "themes", "plugins"].indexOf(s.id) === -1 }) : []
  readonly property bool choosing: store !== null && store.hostWidget !== null && store.hostWidget.layout === ""
  readonly property var tabs: ["discover", "apps", "themes", "plugins", "myThemes", "saved"]
  spacing: Style.space(12)

  function setTab(id) {
    if (id === "discover" || id === "apps") { tab = id; current = null; flick.contentY = 0 }
    else if (id === "themes") store.openThemes()
    else if (id === "plugins") store.openPlugins()
    else if (id === "myThemes") store.openMine()
    else if (id === "saved") store.openShelf("saved")
  }
  function shelves() {
    var all = tab === "apps" ? [] : [heroShelf, trendShelf, firstShelf, freshShelf, themeShelf, recentShelf], out = [], i
    if (tab === "apps") for (i = 0; i < catShelves.count; i++) all.push(catShelves.itemAt(i))
    for (i = 0; i < all.length; i++) if (all[i] && all[i].visible) out.push(all[i])
    return out
  }
  function move(dx, dy) {
    var s = shelves(), i = s.indexOf(current)
    if (s.length === 0) return
    if (i === -1) { current = s[0]; flick.reveal(current); return }
    if (dy !== 0) { current = s[Math.max(0, Math.min(s.length - 1, i + dy))]; flick.reveal(current) }
    else if (dx !== 0) current.step(dx)
  }
  function activate() { if (current) current.pick(); else move(0, 1) }
  function sectionIndex(id) { var s = store.sections; for (var i = 0; i < s.length; i++) if (s[i].id === id) return i; return -1 }

  // The tabs: Discover first
  Item {
    width: parent.width
    height: Style.space(32)

    Rectangle { anchors.fill: parent; radius: d.store.glass ? height / 2 : Style.space(3); color: d.store.tint(0.07) }
    Row {
      anchors.fill: parent
      anchors.margins: Style.space(3)

      Repeater {
        model: d.tabs
        Item {
          id: tabItem
          required property string modelData
          readonly property bool on: d.tab === modelData
          width: (d.width - Style.space(6)) / d.tabs.length
          height: parent.height

          Rectangle { visible: tabItem.on || tabArea.containsMouse; anchors.fill: parent; radius: d.store.glass ? height / 2 : Style.space(2); color: tabItem.on ? d.store.accent : d.store.tint(0.10) }
          Text {
            anchors.centerIn: parent
            width: parent.width - Style.space(6)
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: d.store.tr(tabItem.modelData)
            elide: Text.ElideRight
            color: tabItem.on ? d.store.accentInk : d.store.fg
            opacity: tabItem.on ? 1 : 0.8
            font.family: d.store.family
            font.pixelSize: Style.font.bodySmall
            font.bold: tabItem.on
          }
          MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: d.setTab(tabItem.modelData) }
        }
      }
    }
  }

  // First opening: choose how apps are shown. The pictures are this plugin's own three layouts.
  Loader {
    width: parent.width
    active: d.choosing
    visible: active
    sourceComponent: Component {
      Item {
        height: chooser.implicitHeight + Style.space(24)
        Rectangle { anchors.fill: parent; radius: d.store.radius; color: d.store.tint(0.06); border.width: 1; border.color: d.store.glow(0.45) }
        Column {
          id: chooser
          x: Style.space(12)
          y: Style.space(12)
          width: parent.width - Style.space(24)
          spacing: Style.space(8)

          Text { width: parent.width; textFormat: Text.PlainText; text: d.store.tr("pickLayout"); wrapMode: Text.WordWrap; color: d.store.fg; font.family: d.store.family; font.pixelSize: Style.font.body; font.bold: true }
          Row {
            id: choices
            width: parent.width
            spacing: Style.space(8)
            Repeater {
              model: Model.LAYOUTS
              Item {
                id: choice
                required property string modelData
                readonly property bool on: d.store.layout === modelData
                width: (choices.width - 2 * choices.spacing) / 3
                height: choicePic.height + Style.space(30)

                Rectangle { anchors.fill: parent; radius: Style.space(6); color: d.store.tint(choiceArea.containsMouse ? 0.14 : 0.06); border.width: choice.on ? 2 : 1; border.color: choice.on ? d.store.accent : d.store.tint(0.16) }
                Image {
                  id: choicePic
                  x: Style.space(4)
                  y: Style.space(4)
                  width: parent.width - Style.space(8)
                  height: Math.round(width * 0.7)
                  source: Qt.resolvedUrl(Model.layoutPicture(choice.modelData))
                  sourceSize.width: 400
                  fillMode: Image.PreserveAspectCrop
                  verticalAlignment: Image.AlignTop
                  asynchronous: true
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Style.space(6); textFormat: Text.PlainText; text: d.store.layoutName(choice.modelData); color: choice.on ? d.store.accent : d.store.fg; font.family: d.store.family; font.pixelSize: Style.font.bodySmall; font.bold: true }
                MouseArea { id: choiceArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: d.store.setLayout(choice.modelData) }
              }
            }
          }
          Text { width: parent.width; textFormat: Text.PlainText; text: d.store.tr("pickLayoutNote"); wrapMode: Text.WordWrap; color: d.store.fg; opacity: 0.65; font.family: d.store.family; font.pixelSize: Style.font.bodySmall }
        }
      }
    }
  }

  Item {
    width: parent.width
    height: flick.height

    // more below: the page fades out instead of ending in half a row
    Rectangle {
      z: 2
      visible: flick.contentY < flick.contentHeight - flick.height - 1
      anchors.bottom: parent.bottom
      width: parent.width
      height: Style.space(34)
      gradient: Gradient {
        GradientStop { position: 0; color: Qt.rgba(d.store.surface.r, d.store.surface.g, d.store.surface.b, 0) }
        GradientStop { position: 1; color: Qt.rgba(d.store.surface.r, d.store.surface.g, d.store.surface.b, 0.92) }
      }
    }

    Flickable {
      id: flick
      width: parent.width
      height: Math.min(body.implicitHeight, Math.max(Style.space(240), Style.space(540) + d.store.stretch))
      contentWidth: width
      contentHeight: body.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height
      function wheel(dy) { contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY - dy * 0.7)) }
      function reveal(item) { if (!item) return; if (item.y < contentY) contentY = item.y; else if (item.y + item.height > contentY + height) contentY = Math.max(0, Math.min(contentHeight - height, item.y + item.height - height)) }

      Column {
        id: body
        width: flick.width
        spacing: Style.space(16)

        Shelf {
          id: heroShelf
          visible: d.tab === "discover" && count > 0
          store: d.store
          kind: "hero"
          title: d.store.tr("featured")
          heroes: d.page ? d.page.heroes : []
          hot: d.current === heroShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openList(d.store.tr("featured"), heroes.map(function(h) { return h.e }))
          onPicked: function(e) { d.store.openEntry(e) }
          onWheeled: function(dy) { flick.wheel(dy) }
        }
        Shelf {
          id: trendShelf
          visible: d.tab === "discover" && count > 0
          store: d.store
          title: d.page ? d.page.trending.title : ""
          list: d.page ? d.page.trending.list : []
          hot: d.current === trendShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openList(title, list)
          onPicked: function(e) { d.store.openEntry(e) }
          onWheeled: function(dy) { flick.wheel(dy) }
        }
        Shelf {
          id: firstShelf
          visible: d.tab === "discover" && count > 0
          store: d.store
          rows: 2
          title: d.page ? d.page.essentials.title : ""
          list: d.page ? d.page.essentials.list : []
          hot: d.current === firstShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openList(title, list)
          onPicked: function(e) { d.store.openEntry(e) }
          onWheeled: function(dy) { flick.wheel(dy) }
        }
        Shelf {
          id: freshShelf
          visible: d.tab === "discover" && count > 0
          store: d.store
          rows: 2
          title: d.store.tr("newApps")
          list: d.page ? d.page.fresh : []
          hot: d.current === freshShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openSection(d.sectionIndex("new"))
          onPicked: function(e) { d.store.openEntry(e) }
          onWheeled: function(dy) { flick.wheel(dy) }
        }
        Shelf {
          id: themeShelf
          visible: d.tab === "discover" && count > 0
          store: d.store
          kind: "theme"
          title: d.store.tr("themes")
          list: d.page ? d.page.themes : []
          week: d.page ? d.page.week : ""
          hot: d.current === themeShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openThemes()
          onPicked: function(e) { d.store.openEntry(e) }
          onWheeled: function(dy) { flick.wheel(dy) }
        }
        Shelf {
          id: recentShelf
          visible: d.tab === "discover" && count > 0
          store: d.store
          rows: 2
          title: d.store.tr("recent")
          list: d.store.recentItems
          hot: d.current === recentShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openShelf("recent")
          onPicked: function(e) { d.store.openEntry(e) }
          onWheeled: function(dy) { flick.wheel(dy) }
        }

        // Apps: one shelf per category, the whole category reachable sideways, logos first
        Repeater {
          id: catShelves
          model: d.cats
          Shelf {
            id: catShelf
            required property var modelData
            store: d.store
            rows: 2
            tagged: false
            title: d.store.sectionName(modelData)
            list: Model.logosLead(Model.sectionItems(d.store.catalog, modelData.id), d.store.icons)
            hot: d.current === catShelf
            moreWord: d.store.tr("seeAll") + " " + modelData.count
            onSeeAll: d.store.openSection(d.sectionIndex(modelData.id))
            onPicked: function(e) { d.store.openEntry(e) }
            onWheeled: function(dy) { flick.wheel(dy) }
          }
        }
      }
    }
  }
}
