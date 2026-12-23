import QtQuick
import qs.Commons

// The small pill on a card ("GET", "View"). It only marks the card as something to open: the click belongs to the card.
Item {
  id: pill

  property var store: null
  property string word: ""
  property bool filled: false      // the accent colour: the main pill of a big card
  property bool onColor: false     // on a coloured card: a white pill with dark text
  width: Math.max(Style.space(58), pillText.implicitWidth + Style.space(26))
  height: Style.space(28)

  Rectangle {
    anchors.fill: parent
    radius: pill.store && pill.store.glass ? height / 2 : Style.space(3)
    color: pill.filled ? pill.store.accent : pill.onColor ? Qt.rgba(1, 1, 1, 0.94) : "transparent"
    border.width: pill.filled || pill.onColor ? 0 : Math.max(1, Math.round(Style.space(1.5)))
    border.color: pill.store ? pill.store.accent : "#ffffff"
  }
  Text {
    id: pillText
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: pill.word
    color: pill.filled ? pill.store.accentInk : pill.onColor ? "#14161c" : pill.store.accent
    font.family: pill.store ? pill.store.family : ""
    font.pixelSize: Style.font.bodySmall
    font.bold: true
  }
}
