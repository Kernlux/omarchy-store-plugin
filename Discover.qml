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
  readonly property real pageNow: flick.height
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
  // The page's height: as many whole shelves as the room holds, so nothing ends in half a card.
  function whole(room, all) {
    if (all <= room) return all
    var s = shelves(), best = 0
    for (var i = 0; i < s.length; i++) { var b = s[i].y + s[i].height; if (b <= room && b > best) best = b }
    return best > 0 ? best : room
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

  Item {
    width: parent.width
    height: flick.height

    // Along the right edge the wheel moves the page up and down (over a shelf it moves that shelf sideways); the
    // slim bar there shows where you are and can be dragged.
    Item {
      z: 3
      visible: flick.tall
      anchors.right: parent.right
      width: Style.space(12)
      height: parent.height
      Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: Style.space(8); height: parent.height; radius: width / 2; color: d.store.tint(0.12) }
      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Style.space(8)
        radius: width / 2
        color: d.store.accent
        opacity: edgeArea.containsMouse || edgeArea.pressed ? 1 : 0.75
        height: Math.max(Style.space(28), parent.height * flick.height / Math.max(1, flick.contentHeight))
        y: (parent.height - height) * Math.max(0, Math.min(1, flick.contentY / Math.max(1, flick.contentHeight - flick.height)))
      }
      MouseArea {
        id: edgeArea
        anchors.fill: parent
        anchors.leftMargin: -Style.space(8)
        hoverEnabled: true
        function to(my) { pageGlide.stop(); flick.contentY = Math.max(0, Math.min(1, my / Math.max(1, height))) * Math.max(0, flick.contentHeight - flick.height) }
        onPressed: function(mouse) { to(mouse.y) }
        onPositionChanged: function(mouse) { if (pressed) to(mouse.y) }
        onWheel: function(wheel) { flick.wheel(wheel.angleDelta.y); wheel.accepted = true }
      }
    }

    Flickable {
      id: flick
      width: parent.width
      // whole shelves at rest; while the grip is dragged it follows the hand
      height: d.store.sizing ? Math.min(body.implicitHeight, d.store.pageH) : d.whole(d.store.pageH, body.implicitHeight)
      onHeightChanged: Qt.callLater(d.store.remeasure)
      readonly property bool tall: contentHeight > height + 1
      contentWidth: width
      contentHeight: body.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height
      // One notch is one shelf, so a shelf is never left half in view. The page glides there, and a notch that
      // arrives while it glides is dropped, so a fast wheel cannot throw the page to the end.
      property real sum: 0
      NumberAnimation { id: pageGlide; target: flick; property: "contentY"; duration: 260; easing.type: Easing.OutCubic }
      function wheel(dy) {
        if (pageGlide.running) { sum = 0; return }
        sum += dy
        if (Math.abs(sum) < 120) return
        var down = sum < 0, s = d.shelves(), i, to = contentY
        sum = 0
        if (down) { for (i = 0; i < s.length; i++) if (s[i].y > contentY + 1) { to = s[i].y; break } }
        else { for (i = s.length - 1; i >= 0; i--) if (s[i].y < contentY - 1) { to = s[i].y; break } }
        to = Math.max(0, Math.min(Math.max(0, contentHeight - height), to))
        if (Math.abs(to - contentY) < 1) return
        pageGlide.from = contentY; pageGlide.to = to; pageGlide.start()
      }
      function reveal(item) { if (!item) return; if (item.y < contentY) contentY = item.y; else if (item.y + item.height > contentY + height) contentY = Math.max(0, Math.min(contentHeight - height, item.y + item.height - height)) }

      // Every wheel turn on the page that a shelf did not take for itself comes here: the page never moves by
      // loose pixels.
      MouseArea {
        z: -1
        width: flick.width
        height: Math.max(flick.height, body.implicitHeight)
        acceptedButtons: Qt.NoButton
        onWheel: function(wheel) { flick.wheel(wheel.angleDelta.y); wheel.accepted = true }
      }

      Column {
        id: body
        width: flick.width - (flick.tall ? Style.space(22) : 0)
        spacing: Style.space(16)

        Shelf {
          id: heroShelf
          order: 0
          visible: d.tab === "discover" && count > 0
          store: d.store
          kind: "hero"
          title: d.store.tr("featured")
          heroes: d.page ? d.page.heroes : []
          hot: d.current === heroShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openList(d.store.tr("featured"), heroes.map(function(h) { return h.e }))
          onPicked: function(e) { d.store.openEntry(e) }
        }
        Shelf {
          id: trendShelf
          order: 1
          visible: d.tab === "discover" && count > 0
          store: d.store
          title: d.page ? d.page.trending.title : ""
          list: d.page ? d.page.trending.list : []
          hot: d.current === trendShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openList(title, list)
          onPicked: function(e) { d.store.openEntry(e) }
        }
        Shelf {
          id: firstShelf
          order: 2
          visible: d.tab === "discover" && count > 0
          store: d.store
          rows: 2
          title: d.page ? d.page.essentials.title : ""
          list: d.page ? d.page.essentials.list : []
          hot: d.current === firstShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openList(title, list)
          onPicked: function(e) { d.store.openEntry(e) }
        }
        Shelf {
          id: freshShelf
          order: 3
          visible: d.tab === "discover" && count > 0
          store: d.store
          rows: 2
          title: d.store.tr("newApps")
          list: d.page ? d.page.fresh : []
          hot: d.current === freshShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openSection(d.sectionIndex("new"))
          onPicked: function(e) { d.store.openEntry(e) }
        }
        Shelf {
          id: themeShelf
          order: 4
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
        }
        Shelf {
          id: recentShelf
          order: 5
          visible: d.tab === "discover" && count > 0
          store: d.store
          rows: 2
          title: d.store.tr("recent")
          list: d.store.recentItems
          hot: d.current === recentShelf
          moreWord: d.store.tr("seeAll")
          onSeeAll: d.store.openShelf("recent")
          onPicked: function(e) { d.store.openEntry(e) }
        }

        // Apps: one shelf per category, the whole category reachable sideways, logos first
        Repeater {
          id: catShelves
          model: d.cats
          Shelf {
            id: catShelf
            required property var modelData
            required property int index
            order: index
            store: d.store
            rows: 2
            tagged: false
            title: d.store.sectionName(modelData)
            list: Model.logosLead(Model.sectionItems(d.store.catalog, modelData.id), d.store.icons)
            hot: d.current === catShelf
            moreWord: d.store.tr("seeAll") + " " + modelData.count
            onSeeAll: d.store.openSection(d.sectionIndex(modelData.id))
            onPicked: function(e) { d.store.openEntry(e) }
          }
        }
      }
    }
  }
}
