import QtQuick
import qs.Commons
import "Model.js" as Model

// A row of large cards you move through sideways: one card in the middle, the next and the one before peeking in at
// the edges. Swipe or drag, turn the mouse wheel, press Left / Right, or use the two arrows. Only the card in the
// middle can be chosen; a tap on a card at the side brings it to the middle. Nothing here runs anything: a choice is
// passed to the page that owns the cards. Every piece of text is plain text.
Item {
  id: reel

  property var store: null          // the panel: colours and words
  // { key, title, sub, pic, art, entry, marked, markWord, buttons: [{ id, word, primary, done }] }
  property var cards: []
  property int at: 0                // the card in the middle
  signal moved(int index)
  signal picked(string key, string id)       // id "main" for a tap on the picture or the first button

  // a wider panel shows more of the neighbours; a taller one makes the card itself bigger
  readonly property real cardWidth: Math.round(Math.min(width * 0.72, Math.max(Style.space(230), Style.space(334) + (store ? store.stretch : 0))))
  readonly property real pictureSide: cardWidth - Style.space(12)
  readonly property real pictureHeight: Math.round(pictureSide * 0.92)
  readonly property real cardHeight: pictureHeight + Style.space(104)
  readonly property int count: cards ? cards.length : 0

  implicitHeight: cardHeight + Style.space(26)
  height: implicitHeight

  function step(by) { var to = Math.max(0, Math.min(reel.count - 1, strip.currentIndex + by)); if (to !== strip.currentIndex) strip.currentIndex = to }
  onAtChanged: if (strip.currentIndex !== at && at >= 0 && at < count) strip.currentIndex = at

  ListView {
    id: strip
    width: parent.width
    height: reel.cardHeight
    orientation: ListView.Horizontal
    spacing: Style.space(10)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    snapMode: ListView.SnapOneItem
    highlightRangeMode: ListView.StrictlyEnforceRange
    preferredHighlightBegin: (width - reel.cardWidth) / 2
    preferredHighlightEnd: (width + reel.cardWidth) / 2
    highlightMoveDuration: 220
    model: reel.count
    Component.onCompleted: if (reel.at > 0 && reel.at < reel.count) currentIndex = reel.at
    onCurrentIndexChanged: if (currentIndex !== reel.at && currentIndex >= 0) reel.moved(currentIndex)

    // one notch of the wheel, or one sideways swipe on a touchpad, is one card
    WheelHandler {
      property real sum: 0
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(event) {
        var d = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y
        sum += d
        if (sum <= -120) { sum = 0; reel.step(1) } else if (sum >= 120) { sum = 0; reel.step(-1) }
      }
    }

    delegate: Item {
      id: card
      required property int index
      readonly property var info: reel.cards[card.index] || null
      readonly property bool mid: ListView.isCurrentItem
      readonly property bool tile: info !== null && info.tile === true && info.entry !== null && info.entry !== undefined
      width: reel.cardWidth
      height: reel.cardHeight
      opacity: card.mid ? 1 : 0.55
      scale: card.mid ? 1 : 0.94
      Behavior on opacity { NumberAnimation { duration: 160 } }
      Behavior on scale { NumberAnimation { duration: 160 } }

      Slab {
        anchors.fill: parent
        glass: reel.store.glass
        light: reel.store.light
        fg: reel.store.fg
        accent: reel.store.accent
        surface: reel.store.surface
        radius: reel.store.radius
        hot: card.mid
        marked: card.info !== null && card.info.marked
      }

      Item {
        id: picture
        x: Style.space(6)
        y: Style.space(6)
        width: reel.pictureSide
        height: reel.pictureHeight
        clip: true

        Rectangle {
          anchors.fill: parent
          radius: Style.space(4)
          color: reel.store.tint(0.07)
        }

        // an app: its own colour behind its real logo (the logo stays in front of a screenshot, too)
        Rectangle {
          visible: card.tile
          anchors.fill: parent
          radius: Style.space(4)
          gradient: Gradient { GradientStop { position: 0; color: card.tile ? reel.store.cardA(card.info.entry) : "transparent" } GradientStop { position: 1; color: card.tile ? reel.store.cardB(card.info.entry) : "transparent" } }
        }

        Logo {
          visible: card.info !== null && card.info.pic === "" && card.info.art === "" && !card.tile
          anchors.fill: parent
          entry: card.info ? card.info.entry : null
          glass: false
          accent: reel.store.accent
          family: reel.store.family
        }

        Wall {
          anchors.fill: parent
          path: card.info ? card.info.pic : ""
          wide: Math.ceil(reel.cardWidth * 1.5 / 256) * 256      // in steps, so a picture is not loaded again for every pixel while the panel is dragged
        }

        LogoTile {
          visible: card.tile
          z: 2
          store: reel.store
          e: card.tile ? card.info.entry : null
          side: card.info !== null && card.info.pic !== "" ? Style.space(60) : Math.round(Math.min(Style.space(128), reel.pictureSide * 0.42))
          x: card.info !== null && card.info.pic !== "" ? Style.space(10) : Math.round((parent.width - width) / 2)
          y: card.info !== null && card.info.pic !== "" ? parent.height - height - Style.space(10) : Math.round((parent.height - height) / 2)
        }

        // a screensaver made of text: the text itself, small
        Text {
          visible: card.info !== null && card.info.art !== ""
          anchors.fill: parent
          anchors.margins: Style.space(10)
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: card.info ? card.info.art : ""
          color: reel.store.accent
          font.family: "monospace"
          font.pixelSize: Style.space(12)
          minimumPixelSize: 2
          fontSizeMode: Text.Fit
          lineHeight: 1.0
        }

        Rectangle {
          visible: card.info !== null && card.info.marked
          x: Style.space(8)
          y: Style.space(8)
          width: markText.implicitWidth + Style.space(14)
          height: Style.space(22)
          radius: reel.store.glass ? height / 2 : Style.space(2)
          color: reel.store.accent

          Text {
            id: markText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u2713 " + (card.info ? card.info.markWord : "")
            color: reel.store.accentInk
            font.family: reel.store.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (!card.mid) { strip.currentIndex = card.index; return }
            if (card.info) reel.picked(card.info.key, "main")
          }
        }
      }

      Text {
        id: title
        x: Style.space(12)
        y: picture.y + picture.height + Style.space(8)
        width: parent.width - Style.space(24)
        textFormat: Text.PlainText
        text: card.info ? card.info.title : ""
        elide: Text.ElideRight
        color: reel.store.fg
        font.family: reel.store.family
        font.pixelSize: Style.font.title
        font.bold: true
      }

      Text {
        id: sub
        x: title.x
        y: title.y + title.height + Style.space(1)
        width: title.width
        textFormat: Text.PlainText
        text: card.info ? card.info.sub : ""
        elide: Text.ElideRight
        color: reel.store.fg
        opacity: 0.7
        font.family: reel.store.family
        font.pixelSize: Style.font.bodySmall
      }

      Row {
        x: title.x
        y: sub.y + sub.height + Style.space(8)
        spacing: Style.space(8)

        Repeater {
          model: card.info ? card.info.buttons : []

          Item {
            id: pill
            required property var modelData
            readonly property bool primary: pill.modelData.primary === true
            readonly property bool done: pill.modelData.done === true
            width: pillText.implicitWidth + Style.space(26)
            height: Style.space(30)

            Slab {
              anchors.fill: parent
              glass: reel.store.glass
              light: reel.store.light
              fg: reel.store.fg
              accent: reel.store.accent
              surface: reel.store.surface
              radius: reel.store.glass ? height / 2 : reel.store.radius
              filled: pill.primary && !pill.done
              marked: pill.done
              hot: pillArea.containsMouse
            }

            Text {
              id: pillText
              anchors.centerIn: parent
              anchors.verticalCenterOffset: reel.store.glass ? 0 : -Style.space(1)
              textFormat: Text.PlainText
              text: (pill.done ? "\u2713 " : "") + reel.store.tr(pill.modelData.word)
              color: pill.done ? reel.store.accent : pill.primary ? reel.store.accentInk : reel.store.fg
              font.family: reel.store.family
              font.pixelSize: Style.font.bodySmall
              font.bold: pill.primary
            }

            MouseArea {
              id: pillArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (!card.mid) { strip.currentIndex = card.index; return }
                if (card.info && !pill.done) reel.picked(card.info.key, pill.modelData.id)
              }
            }
          }
        }
      }
    }
  }

  // the two arrows, over the cards at the sides
  Repeater {
    model: [-1, 1]

    Item {
      id: arrow
      required property int modelData
      visible: arrow.modelData < 0 ? strip.currentIndex > 0 : strip.currentIndex < reel.count - 1
      x: arrow.modelData < 0 ? Style.space(2) : reel.width - width - Style.space(2)
      y: Math.round(reel.pictureHeight / 2) - height / 2 + Style.space(6)
      width: Style.space(28)
      height: width

      Rectangle {
        anchors.fill: parent
        radius: reel.store.glass ? width / 2 : Style.space(3)
        color: arrowArea.containsMouse ? reel.store.accent : Qt.rgba(0, 0, 0, 0.62)
        border.width: 1
        border.color: reel.store.glow(0.7)
      }

      Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -Style.space(1)
        textFormat: Text.PlainText
        text: arrow.modelData < 0 ? "\u2039" : "\u203A"
        color: arrowArea.containsMouse ? reel.store.accentInk : "#ffffff"
        font.pixelSize: Style.font.title * 1.4
        font.bold: true
      }

      MouseArea {
        id: arrowArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: reel.step(arrow.modelData)
      }
    }
  }

  // 3 / 24
  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    y: reel.cardHeight + Style.space(6)
    textFormat: Text.PlainText
    text: reel.count > 0 ? Model.num(strip.currentIndex + 1) + " / " + Model.num(reel.count) : ""
    color: reel.store ? reel.store.fg : "#ffffff"
    opacity: 0.7
    font.family: reel.store ? reel.store.family : "sans-serif"
    font.pixelSize: Style.font.bodySmall
  }
}
