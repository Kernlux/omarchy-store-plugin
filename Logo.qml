import QtQuick
import qs.Commons

// The picture of one entry: its own icon or preview from the copies shipped with this plugin, or, when the store has
// none, its first letter on a tile (a theme wears its own two main colours).
Item {
  id: logo

  property var entry: null
  property string file: ""         // a file inside this plugin, from Model.iconFile / Model.previewFile; "" = the letter
  property string plate: ""        // "light" or "dark": a plain plate behind an icon that would vanish on this look
  property bool glass: true
  property color accent: "#4cc2ff"
  property string family: "sans-serif"
  property real corner: Style.space(3)

  readonly property bool themed: entry !== null && entry !== undefined && Array.isArray(entry.colors) && entry.colors.length > 1
  readonly property string letter: {
    var s = entry && typeof entry.name === "string" ? entry.name.trim() : ""
    return s === "" ? "?" : String.fromCodePoint(s.codePointAt(0)).toUpperCase()
  }

  Rectangle {
    visible: logo.file === ""
    anchors.fill: parent
    radius: logo.glass ? Math.min(width, height) * 0.25 : logo.corner
    color: logo.themed ? logo.entry.colors[0] : Qt.rgba(logo.accent.r, logo.accent.g, logo.accent.b, 0.16)
    border.width: 1
    border.color: logo.themed ? logo.entry.colors[1] : Qt.rgba(logo.accent.r, logo.accent.g, logo.accent.b, 0.35)
  }

  Text {
    visible: logo.file === ""
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: logo.letter
    color: logo.themed ? logo.entry.colors[1] : logo.accent
    font.family: logo.family
    font.pixelSize: Math.round(Math.min(logo.width, logo.height) * 0.5)
    font.bold: true
  }

  Rectangle {
    visible: logo.file !== "" && logo.plate !== ""
    anchors.fill: parent
    radius: logo.glass ? Math.min(width, height) * 0.25 : logo.corner
    color: logo.plate === "light" ? "#e9edf3" : "#262b36"
  }

  Loader {
    anchors.fill: parent
    anchors.margins: logo.plate !== "" ? Math.round(Math.min(logo.width, logo.height) * 0.09) : 0
    active: logo.file !== ""
    sourceComponent: Component {
      Image {
        source: Qt.resolvedUrl(logo.file)
        sourceSize.height: Math.max(64, Math.round(logo.height * 2))
        fillMode: Image.PreserveAspectCrop
        clip: true
        smooth: true
        mipmap: true
        asynchronous: true
      }
    }
  }
}
