import QtQuick
import qs.Commons

// One entry on a shelf or in a grid, logo first. Five shapes:
//   rows  = logo, name, one line, pill          tiles = the logo with its name under it
//   cards = a card in the logo's own colour     theme = the theme's own picture with its name
//   hero  = the big card: the logo large, the store's label and headline
// A click anywhere on it opens the entry's page; nothing here runs anything.
Item {
  id: card

  property var store: null
  property var e: null
  property string mode: "rows"
  property bool hot: false          // under the keyboard cursor
  property bool tagged: true        // show the category (not inside a category: it would repeat on every card)
  property int rank: 0
  property string label: ""         // hero: the store's own label and headline
  property string headline: ""
  property bool week: false         // theme: the store's theme of the week
  signal picked()

  readonly property bool lit: hot || cardArea.containsMouse
  readonly property color ink: store && (store.light || mode !== "cards" && mode !== "hero") ? store.fg : "#ffffff"
  readonly property string word: e && e.kind === "app" ? store.tr("get") : store ? store.tr("view") : ""

  Loader {
    anchors.fill: parent
    active: card.e !== null && card.store !== null
    sourceComponent: card.mode === "hero" ? heroShape : card.mode === "theme" ? themeShape : card.mode === "tiles" ? tileShape : card.mode === "cards" ? colorShape : rowShape
  }
  MouseArea {
    id: cardArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: card.picked()
  }

  Component {
    id: rowShape
    Item {
      Rectangle { anchors.fill: parent; radius: card.store.radius; color: card.store.tint(card.lit ? 0.08 : 0); border.width: card.hot ? 1 : 0; border.color: card.store.glow(0.7) }
      Text { id: rankText; visible: card.rank > 0; width: visible ? Style.space(24) : 0; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; text: card.rank; color: card.store.fg; opacity: 0.6; font.family: card.store.family; font.pixelSize: Style.font.title; font.bold: true }
      LogoTile { id: rowTile; x: rankText.width + Style.space(4); anchors.verticalCenter: parent.verticalCenter; store: card.store; e: card.e; side: Style.space(56) }
      GetPill { id: rowPill; anchors.right: parent.right; anchors.rightMargin: Style.space(4); anchors.verticalCenter: parent.verticalCenter; store: card.store; word: card.word }
      Column {
        x: rowTile.x + rowTile.width + Style.space(12)
        width: rowPill.x - x - Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)
        Text { width: parent.width; textFormat: Text.PlainText; text: card.e.name; elide: Text.ElideRight; color: card.store.fg; font.family: card.store.family; font.pixelSize: Style.font.body; font.bold: true }
        Text { width: parent.width; textFormat: Text.PlainText; text: card.e.summary; wrapMode: Text.WordWrap; maximumLineCount: card.tagged ? 1 : 2; elide: Text.ElideRight; color: card.store.fg; opacity: 0.72; font.family: card.store.family; font.pixelSize: Style.font.bodySmall }
        Row {
          visible: card.tagged && card.e.tag !== ""
          spacing: Style.space(5)
          Rectangle { width: Style.space(7); height: width; radius: width / 2; anchors.verticalCenter: parent.verticalCenter; color: card.store.tone(card.e) }
          Text { textFormat: Text.PlainText; text: card.e.tag; color: card.store.fg; opacity: 0.6; font.family: card.store.family; font.pixelSize: Math.round(Style.font.bodySmall * 0.92) }
        }
      }
    }
  }

  Component {
    id: tileShape
    Item {
      Rectangle { anchors.fill: parent; radius: card.store.radius; color: card.store.tint(card.lit ? 0.08 : 0); border.width: card.hot ? 1 : 0; border.color: card.store.glow(0.7) }
      LogoTile { id: tTile; y: Style.space(4); anchors.horizontalCenter: parent.horizontalCenter; store: card.store; e: card.e; side: Math.min(Style.space(72), parent.width) }
      Text { id: tName; y: tTile.height + Style.space(7); width: parent.width; horizontalAlignment: Text.AlignHCenter; textFormat: Text.PlainText; text: card.e.name; elide: Text.ElideRight; color: card.store.fg; font.family: card.store.family; font.pixelSize: Style.font.bodySmall; font.bold: true }
      Text { y: tName.y + tName.height + Style.space(1); width: parent.width; horizontalAlignment: Text.AlignHCenter; textFormat: Text.PlainText; text: card.tagged || card.e.by === "" ? card.e.tag : card.e.by; elide: Text.ElideRight; color: card.store.fg; opacity: 0.62; font.family: card.store.family; font.pixelSize: Math.round(Style.font.bodySmall * 0.9) }
    }
  }

  Component {
    id: colorShape
    Item {
      Rectangle {
        anchors.fill: parent
        radius: card.store.radius
        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: card.store.cardA(card.e) } GradientStop { position: 1; color: card.store.cardB(card.e) } }
        border.width: 1
        border.color: card.hot ? card.store.accent : Qt.rgba(1, 1, 1, card.store.light ? 0.5 : card.lit ? 0.3 : 0.10)
      }
      LogoTile { id: cTile; x: Style.space(12); y: Style.space(12); store: card.store; e: card.e; side: Style.space(60) }
      GetPill { anchors.right: parent.right; anchors.rightMargin: Style.space(12); y: Style.space(12) + (cTile.height - height) / 2; store: card.store; word: card.word; onColor: true }
      Text { id: cName; x: Style.space(12); y: cTile.y + cTile.height + Style.space(9); width: parent.width - Style.space(24); textFormat: Text.PlainText; text: card.e.name; elide: Text.ElideRight; color: card.ink; font.family: card.store.family; font.pixelSize: Style.font.body; font.bold: true }
      Text { x: cName.x; y: cName.y + cName.height + Style.space(1); width: cName.width; textFormat: Text.PlainText; text: card.e.summary; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; color: card.ink; opacity: 0.86; font.family: card.store.family; font.pixelSize: Style.font.bodySmall }
    }
  }

  Component {
    id: themeShape
    Item {
      Rectangle {
        id: thPic
        width: parent.width
        height: Math.round(parent.width * 0.6)
        radius: Style.space(3)
        color: card.store.tint(0.08)
        border.width: card.lit ? 1 : 0
        border.color: card.hot ? card.store.accent : card.store.tint(0.4)
        clip: true
        Image {
          anchors.fill: parent
          anchors.margins: 1
          source: card.store.pictureOf(card.e)
          sourceSize.width: 512
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
        }
      }
      Text { id: thName; y: thPic.height + Style.space(6); width: parent.width; textFormat: Text.PlainText; text: card.e.name; elide: Text.ElideRight; color: card.store.fg; font.family: card.store.family; font.pixelSize: Style.font.bodySmall; font.bold: true }
      Text { y: thName.y + thName.height + Style.space(1); width: parent.width; textFormat: Text.PlainText; text: card.week ? card.store.tr("themeOfWeek") : card.e.by !== "" ? card.store.tr("by").arg(card.e.by) : ""; elide: Text.ElideRight; color: card.week ? card.store.accent : card.store.fg; opacity: card.week ? 1 : 0.6; font.family: card.store.family; font.pixelSize: Math.round(Style.font.bodySmall * 0.9) }
    }
  }

  Component {
    id: heroShape
    Item {
      Rectangle {
        anchors.fill: parent
        radius: card.store.radius
        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: card.store.cardA(card.e) } GradientStop { position: 1; color: card.store.cardB(card.e) } }
        border.width: 1
        border.color: card.hot ? card.store.accent : Qt.rgba(1, 1, 1, card.store.light ? 0.5 : card.lit ? 0.3 : 0.12)
      }
      LogoTile { id: hTile; x: Style.space(20); anchors.verticalCenter: parent.verticalCenter; store: card.store; e: card.e; side: Style.space(96) }
      Column {
        x: hTile.x + hTile.width + Style.space(18)
        width: parent.width - x - Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(3)
        Text { visible: text !== ""; width: parent.width; textFormat: Text.PlainText; text: card.label; elide: Text.ElideRight; color: card.ink; opacity: 0.75; font.family: card.store.family; font.pixelSize: Math.round(Style.font.bodySmall * 0.9); font.bold: true; font.letterSpacing: 0.6 }
        Text { width: parent.width; textFormat: Text.PlainText; text: card.e.name; elide: Text.ElideRight; color: card.ink; font.family: card.store.family; font.pixelSize: Math.round(Style.font.title * 1.25); font.bold: true }
        Text { width: parent.width; textFormat: Text.PlainText; text: card.headline !== "" ? card.headline : card.e.summary; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; color: card.ink; opacity: 0.85; font.family: card.store.family; font.pixelSize: Style.font.bodySmall }
        Item { width: 1; height: Style.space(4) }
        GetPill { store: card.store; word: card.word; filled: true }
      }
    }
  }
}
