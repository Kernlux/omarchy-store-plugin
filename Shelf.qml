import QtQuick
import qs.Commons
import "Model.js" as Model

// A shelf you move through sideways: every entry of its list is reachable right here with the arrows, a drag or a
// swipe, a sideways wheel (or Shift + wheel) and the arrow keys; "See all" still opens the full list. As many cards
// show as the panel's width holds, a strip of the next one marks that it goes on, and only the cards on screen (and
// their neighbours) exist, however long the list is.
Column {
  id: shelf

  property var store: null
  property string title: ""
  property var list: []
  property var heroes: []           // kind "hero": [{ e, label, headline }]
  property string kind: "app"       // app (drawn in the chosen layout), theme, hero
  property string week: ""          // the id of the theme of the week
  property bool tagged: true
  property bool hot: false          // the keyboard is on this shelf
  property int at: 0                // the entry under the keyboard
  property int rows: 3              // layout "rows": entries per column
  property string moreWord: ""
  signal seeAll()
  signal picked(var e)
  signal wheeled(real dy)           // an up/down wheel over the shelf belongs to the page

  readonly property string shape: kind === "app" ? store.layout : kind
  readonly property int count: kind === "hero" ? heroes.length : list.length
  readonly property int per: shape === "rows" ? Math.max(1, Math.min(rows, count)) : 1
  readonly property int slides: Math.ceil(count / per)
  readonly property real gap: shape === "rows" ? Style.space(24) : shape === "tiles" ? Style.space(12) : Style.space(10)
  readonly property real least: shape === "rows" ? Style.space(340) : shape === "tiles" ? Style.space(88) : shape === "cards" ? Style.space(196) : shape === "theme" ? Style.space(140) : Style.space(370)
  // how much of the next card shows at the edge: enough to see what it is (in rows, its whole logo)
  readonly property real peek: shape === "rows" ? Style.space(64) : shape === "tiles" ? Style.space(38) : Style.space(44)
  readonly property var fit: Model.shelfFit(width, least, gap, peek, slides)
  readonly property real rowH: Style.space(68)
  readonly property real cardH: shape === "rows" ? rowH * per : shape === "tiles" ? Style.space(122) : shape === "cards" ? Style.space(146) : shape === "theme" ? Math.round(fit.w * 0.6) + Style.space(40) : Style.space(144)
  readonly property bool slides_on: slides > fit.n
  function entry(i) { return kind === "hero" ? (heroes[i] ? heroes[i].e : null) : (list[i] || null) }
  function slide(direction) { reel.go(reel.first + direction * fit.n) }
  function step(d) { at = Math.max(0, Math.min(count - 1, at + d)); reel.show(Math.floor(at / per)) }
  function pick() { var e = entry(at); if (e) shelf.picked(e) }

  width: parent ? parent.width : 0
  visible: count > 0
  spacing: Style.space(8)

  Item {
    width: parent.width
    height: Style.space(24)

    Text {
      anchors.left: parent.left
      anchors.right: tools.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: shelf.title
      elide: Text.ElideRight
      color: shelf.store.fg
      font.family: shelf.store.family
      font.pixelSize: Style.font.title
      font.bold: true
    }
    Row {
      id: tools
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)

      Text {
        visible: shelf.moreWord !== ""
        anchors.verticalCenter: parent.verticalCenter
        rightPadding: Style.space(4)
        textFormat: Text.PlainText
        text: shelf.moreWord + "  \u203A"
        color: shelf.store.accent
        font.family: shelf.store.family
        font.pixelSize: Style.font.bodySmall
        MouseArea { anchors.fill: parent; anchors.margins: -Style.space(5); cursorShape: Qt.PointingHandCursor; onClicked: shelf.seeAll() }
      }
      Repeater {
        model: shelf.slides_on ? [-1, 1] : []
        Item {
          id: arrow
          required property int modelData
          readonly property bool can: modelData < 0 ? reel.contentX > 1 : reel.contentX < reel.farthest - 1
          width: Style.space(26)
          height: Style.space(24)
          opacity: can ? 1 : 0.3
          Rectangle { anchors.fill: parent; radius: shelf.store.glass ? height / 2 : Style.space(3); color: shelf.store.tint(arrowArea.containsMouse && arrow.can ? 0.2 : 0.09) }
          Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: arrow.modelData < 0 ? "\u2039" : "\u203A"; color: shelf.store.fg; font.family: shelf.store.family; font.pixelSize: Style.font.title; font.bold: true }
          MouseArea { id: arrowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: shelf.slide(arrow.modelData) }
        }
      }
    }
  }

  Item {
    width: parent.width
    height: shelf.cardH

    ListView {
      id: reel
      anchors.fill: parent
      orientation: ListView.Horizontal
      spacing: shelf.gap
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      snapMode: ListView.SnapToItem
      interactive: shelf.slides_on
      cacheBuffer: Math.max(0, Math.round(shelf.fit.w))
      model: shelf.slides
      readonly property real pitch: shelf.fit.w + shelf.gap
      readonly property real farthest: Math.max(0, shelf.slides * pitch - shelf.gap - width)
      readonly property int first: pitch > 0 ? Math.round(contentX / pitch) : 0
      function go(i) { glide.stop(); glide.from = contentX; glide.to = Math.max(0, Math.min(farthest, Math.max(0, i) * pitch)); glide.start() }
      function show(i) { if (i < first) go(i); else if (i >= first + shelf.fit.n) go(i - shelf.fit.n + 1) }
      NumberAnimation { id: glide; target: reel; property: "contentX"; duration: 220; easing.type: Easing.OutCubic }

      delegate: Item {
        id: cell
        required property int index
        width: shelf.fit.w
        height: shelf.cardH

        Repeater {
          model: shelf.per
          Card {
            required property int index
            readonly property int n: cell.index * shelf.per + index
            y: index * shelf.rowH
            width: cell.width
            height: shelf.shape === "rows" ? shelf.rowH : cell.height
            visible: e !== null
            store: shelf.store
            mode: shelf.shape
            e: shelf.entry(n)
            hot: shelf.hot && shelf.at === n
            tagged: shelf.tagged
            label: shelf.kind === "hero" && shelf.heroes[n] ? shelf.heroes[n].label : ""
            headline: shelf.kind === "hero" && shelf.heroes[n] ? shelf.heroes[n].headline : ""
            week: shelf.kind === "theme" && e !== null && e.id === shelf.week
            onPicked: shelf.picked(e)
          }
        }
      }
    }

      // the card at the edge fades out: it is the next one, not a cut-off one
      Rectangle {
        visible: shelf.slides_on && reel.contentX < reel.farthest - 1
        anchors.right: parent.right
        width: shelf.peek
        height: parent.height
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: Qt.rgba(shelf.store.surface.r, shelf.store.surface.g, shelf.store.surface.b, 0) }
          GradientStop { position: 1; color: Qt.rgba(shelf.store.surface.r, shelf.store.surface.g, shelf.store.surface.b, 0.9) }
        }
      }

      // The wheel: sideways (or with Shift) moves the shelf, up and down belongs to the page.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: function(wheel) {
          var side = wheel.angleDelta.x !== 0 ? wheel.angleDelta.x : (wheel.modifiers & Qt.ShiftModifier) ? wheel.angleDelta.y : 0
          if (side !== 0 && shelf.slides_on) shelf.slide(side < 0 ? 1 : -1)
          else shelf.wheeled(wheel.angleDelta.y)
          wheel.accepted = true
        }
      }
  }

  // where you are in the list
  Item {
    visible: shelf.slides_on
    width: parent.width
    height: Style.space(3)
    Rectangle { anchors.fill: parent; radius: height / 2; color: shelf.store.tint(0.08) }
    Rectangle {
      height: parent.height
      radius: height / 2
      color: shelf.store.tint(0.35)
      width: Math.max(Style.space(24), parent.width * Math.min(1, shelf.fit.n / Math.max(1, shelf.slides)))
      x: reel.farthest > 0 ? (parent.width - width) * Math.max(0, Math.min(1, reel.contentX / reel.farthest)) : 0
    }
  }
}
