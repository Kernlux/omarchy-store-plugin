import QtQuick
import qs.Commons
import "Model.js" as Model

// A shelf you move through sideways: every entry of its list is reachable right here with the wheel, the arrows, a
// drag or a swipe and the arrow keys; "See all" opens the full list. As many cards show as the panel's width holds, a
// strip of the next one marks that it goes on, and only the cards on screen (and their neighbours) exist, however
// long the list is.
// Left alone, a shelf takes turns like the collections of the Omarchy theme marketplace: every few seconds the cards
// fade out and the next group fades in, on a loop. It waits while the pointer is over the shelf, it runs only while
// the mini store is open and this shelf is shown, and it ends for good once the person moves the shelf themselves.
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
  property int order: 0             // staggers the turns, so the shelves do not all change in the same moment
  property bool turns: true
  property bool stopped: false      // the person moved this shelf: it stays where they put it
  property real clock: 0            // 0..1 through the current turn
  readonly property bool turning: turns && slides_on && !stopped && visible && store !== null && store.opened && store.discoverOn
  onTurningChanged: arm()
  function arm() { fade.stop(); reel.opacity = 1; if (turning) { turnClock.restart(); turnClock.paused = over.hovered } else { turnClock.stop(); clock = 0 } }
  function mine() { if (!stopped) stopped = true }
  NumberAnimation { id: turnClock; target: shelf; property: "clock"; from: 0; to: 1; duration: 8000 + (shelf.order % 4) * 1300; onFinished: if (shelf.turning) fade.start() }
  SequentialAnimation {
    id: fade
    NumberAnimation { target: reel; property: "opacity"; to: 0; duration: 320; easing.type: Easing.InQuad }
    ScriptAction { script: reel.jump(reel.first >= reel.last ? 0 : reel.first + shelf.fit.n) }
    NumberAnimation { target: reel; property: "opacity"; to: 1; duration: 460; easing.type: Easing.OutQuad }
    ScriptAction { script: if (shelf.turning) { turnClock.restart(); turnClock.paused = over.hovered } }
  }
  HoverHandler { id: over; onHoveredChanged: if (turnClock.running) turnClock.paused = hovered }
  Connections { target: shelf.store; function onOpenedChanged() { if (shelf.store.opened) { shelf.stopped = false; reel.jump(0); shelf.arm() } } }

  readonly property string shape: kind === "app" ? store.layout : kind
  readonly property int count: kind === "hero" ? heroes.length : list.length
  readonly property int per: shape === "rows" ? Math.max(1, Math.min(rows, count)) : 1
  readonly property int slides: Math.ceil(count / per)
  readonly property real gap: shape === "rows" ? Style.space(24) : shape === "tiles" ? Style.space(12) : Style.space(10)
  readonly property real least: shape === "rows" ? Style.space(340) : shape === "tiles" ? Style.space(86) : shape === "cards" ? Style.space(170) : shape === "theme" ? Style.space(140) : Style.space(370)
  // how much of the next card shows at the edge: enough to see what it is (in rows, its whole logo)
  readonly property real peek: shape === "rows" ? Style.space(64) : shape === "tiles" ? Style.space(38) : Style.space(44)
  readonly property var fit: Model.shelfFit(width, least, gap, peek, slides)
  readonly property real rowH: Style.space(68)
  readonly property real cardH: shape === "rows" ? rowH * per : shape === "tiles" ? Style.space(122) : shape === "cards" ? Style.space(146) : shape === "theme" ? Math.round(fit.w * 0.6) + Style.space(40) : Style.space(144)
  readonly property bool slides_on: slides > fit.n
  function entry(i) { return kind === "hero" ? (heroes[i] ? heroes[i].e : null) : (list[i] || null) }
  function slide(direction) { mine(); reel.go(reel.first + direction * fit.n) }
  function nudge(direction) { mine(); reel.go(reel.first + direction) }
  function step(d) { mine(); at = Math.max(0, Math.min(count - 1, at + d)); reel.show(Math.floor(at / per)) }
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
          readonly property bool can: modelData < 0 ? reel.first > 0 : reel.first < reel.last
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

    // The strip of cards. It always rests with a card exactly at the left edge (position = card number x card
    // width), so the shelves line up under each other; only the cards on screen exist, and they are reused as the
    // strip moves.
    Item {
      id: reel
      anchors.fill: parent
      clip: true
      readonly property real pitch: shelf.fit.w + shelf.gap
      readonly property int last: Math.max(0, shelf.slides - shelf.fit.n)
      readonly property real farthest: last * pitch
      readonly property int cells: Math.min(shelf.slides, shelf.fit.n + 2)
      readonly property int base: pitch > 0 ? Math.floor(pos / pitch) : 0
      property int first: 0     // the card at the left edge
      property real pos: 0      // where the strip is, in pixels
      function go(i) { first = Math.max(0, Math.min(last, i)); glide.stop(); glide.from = pos; glide.to = first * pitch; glide.start() }
      function jump(i) { glide.stop(); first = Math.max(0, Math.min(last, i)); pos = first * pitch }
      function show(i) { if (i < first) go(i); else if (i >= first + shelf.fit.n) go(i - shelf.fit.n + 1) }
      onPitchChanged: jump(first)
      onLastChanged: jump(first)
      NumberAnimation { id: glide; target: reel; property: "pos"; duration: 240; easing.type: Easing.OutCubic }

      // a drag or a swipe moves the strip with the finger and lets go on a whole card
      DragHandler {
        target: null
        yAxis.enabled: false
        enabled: shelf.slides_on
        property real from: 0
        onActiveChanged: { if (active) { shelf.mine(); glide.stop(); from = reel.pos } else reel.go(Math.round(reel.pos / Math.max(1, reel.pitch))) }
        onActiveTranslationChanged: if (active) reel.pos = Math.max(0, Math.min(reel.farthest, from - activeTranslation.x))
      }

      Repeater {
        model: reel.cells
        Item {
          id: cell
          required property int index
          readonly property int slot: reel.cells > 0 ? reel.base + (((index - reel.base) % reel.cells) + reel.cells) % reel.cells : index
          x: slot * reel.pitch - reel.pos
          visible: slot < shelf.slides
          width: shelf.fit.w
          height: shelf.cardH

          Repeater {
            model: shelf.per
            Card {
              required property int index
              readonly property int n: cell.slot * shelf.per + index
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
    }

      // the card at the edge fades out: it is the next one, not a cut-off one
      Rectangle {
        visible: shelf.slides_on && reel.first < reel.last
        anchors.right: parent.right
        width: shelf.peek
        height: parent.height
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: Qt.rgba(shelf.store.surface.r, shelf.store.surface.g, shelf.store.surface.b, 0) }
          GradientStop { position: 1; color: Qt.rgba(shelf.store.surface.r, shelf.store.surface.g, shelf.store.surface.b, 0.9) }
        }
      }

      // The wheel over a shelf moves that shelf: one notch (or one sideways swipe) is one card. A shelf that shows
      // everything it has leaves the wheel to the page.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        property real sum: 0
        onWheel: function(wheel) {
          if (!shelf.slides_on) { wheel.accepted = false; return }
          sum += Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y) ? wheel.angleDelta.x : wheel.angleDelta.y
          if (sum <= -120) { sum = 0; shelf.nudge(1) } else if (sum >= 120) { sum = 0; shelf.nudge(-1) }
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
    // the turn running: when the line is full, the next group fades in
    Rectangle { visible: shelf.turning && shelf.clock > 0; height: parent.height; radius: height / 2; width: parent.width * shelf.clock; color: shelf.store.accent; opacity: 0.28 }
    Rectangle {
      height: parent.height
      radius: height / 2
      color: shelf.store.tint(0.35)
      width: Math.max(Style.space(24), parent.width * Math.min(1, shelf.fit.n / Math.max(1, shelf.slides)))
      x: reel.farthest > 0 ? (parent.width - width) * Math.max(0, Math.min(1, reel.pos / reel.farthest)) : 0
    }
  }
}
