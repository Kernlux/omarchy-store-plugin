import QtQuick
import qs.Commons

// An app's real logo, whole, on one kind of tile everywhere in the mini store: the same plate, the same rounded
// shape, the same margin. A logo that is a full square of its own is shown edge to edge instead of nested in a plate;
// a white or pale logo gets the dark plate. Anything without a logo of its own falls back to Logo (preview or letter).
Item {
  id: tile

  property var store: null         // the panel: colours, the look, and where the pictures are
  property var e: null
  property real side: Style.space(56)
  readonly property string file: store && e ? store.bigFile(e) : ""
  readonly property bool full: file !== "" && store.fullLogo(e)
  readonly property bool pale: file !== "" && e !== null && store.tones["l:" + e.id] === true
  readonly property real corner: store && store.glass ? Math.round(side * 0.225) : Style.space(3)
  width: side
  height: side

  Rectangle {
    visible: tile.file !== "" && !tile.full
    anchors.fill: parent
    radius: tile.corner
    color: tile.pale ? "#232733" : "#f1f2f6"
    border.width: 1
    border.color: tile.pale ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
  }
  Image {
    visible: tile.file !== ""
    anchors.fill: parent
    anchors.margins: tile.full ? 0 : Math.round(tile.side * 0.15)
    source: tile.file !== "" ? Qt.resolvedUrl(tile.file) : ""
    sourceSize.width: 192
    sourceSize.height: 192
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    smooth: true
    mipmap: true
  }
  // a logo that is its own dark square still shows its edge on a dark panel
  Rectangle {
    visible: tile.full && tile.store !== null && !tile.store.light
    anchors.fill: parent
    radius: Math.round(tile.side * 0.225)
    color: "transparent"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.16)
  }
  Loader {
    anchors.fill: parent
    active: tile.file === "" && tile.e !== null && tile.store !== null
    sourceComponent: Component {
      Logo {
        entry: tile.e
        file: tile.store.entryFile(tile.e)
        plate: tile.store.entryPlate(tile.e)
        glass: tile.store.glass
        accent: tile.store.accent
        family: tile.store.family
        corner: tile.corner
      }
    }
  }
}
