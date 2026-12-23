import QtQuick
import qs.Commons

// A raised surface under a tile, a row, a card or a button of the mini store.
// Glass: a soft slab with light on its upper half and a shadow below. Terminal: a keycap with its lower lip.
Item {
  id: slab

  property bool glass: true
  property bool light: false       // a light look: shadows and highlights are fainter
  property bool hot: false         // under the pointer or the keyboard cursor
  property bool raised: true       // false = nothing is drawn until it is hot (list rows)
  property bool filled: false      // filled with the accent colour (the main button)
  property bool marked: false      // tinted with the accent colour (a choice that is on)
  property color fg: "#ffffff"
  property color accent: "#4cc2ff"
  property color surface: "#141127"
  property real radius: Style.space(12)

  function ink(alpha) { return Qt.rgba(fg.r, fg.g, fg.b, alpha) }
  function glow(alpha) { return Qt.rgba(accent.r, accent.g, accent.b, alpha) }

  // Terminal: the keycap's lip
  Rectangle {
    visible: !slab.glass && slab.raised
    anchors.fill: parent
    anchors.topMargin: Style.space(2)
    radius: slab.radius
    color: slab.ink(0.2)
  }

  // Glass: the shadow the slab throws
  Rectangle {
    visible: slab.glass && slab.raised
    anchors.fill: parent
    anchors.topMargin: Style.space(3)
    anchors.bottomMargin: -Style.space(3)
    anchors.leftMargin: Style.space(1)
    anchors.rightMargin: Style.space(1)
    radius: slab.radius
    color: Qt.rgba(0, 0, 0, slab.light ? 0.07 : 0.38)
  }

  Rectangle {
    id: face
    visible: slab.raised || slab.hot || slab.marked || slab.filled
    anchors.fill: parent
    anchors.bottomMargin: slab.glass || !slab.raised ? 0 : Style.space(2)
    radius: slab.radius
    color: slab.glass ? "transparent"
         : slab.filled ? slab.glow(slab.hot ? 1 : 0.85)
         : slab.marked ? Qt.tint(slab.surface, slab.glow(0.22))
         : Qt.tint(slab.surface, slab.ink(slab.hot ? 0.2 : 0.08))
    border.width: 1
    border.color: slab.hot ? (slab.filled ? slab.fg : slab.glow(0.7)) : slab.marked ? slab.glow(0.6) : slab.ink(slab.glass ? (slab.light ? 0.13 : 0.1) : 0.14)
    gradient: slab.glass ? shade : null
  }

  Gradient {
    id: shade
    GradientStop {
      position: 0
      color: slab.filled ? Qt.lighter(slab.accent, slab.hot ? 1.22 : 1.12) : slab.marked ? slab.glow(slab.light ? 0.16 : 0.32)
           : slab.light ? Qt.rgba(1, 1, 1, slab.hot ? 0.6 : 0.95) : slab.ink(slab.hot ? 0.24 : 0.16)
    }
    GradientStop {
      position: 1
      color: slab.filled ? Qt.darker(slab.accent, slab.hot ? 1.02 : 1.14) : slab.marked ? slab.glow(slab.light ? 0.1 : 0.14)
           : slab.light ? slab.ink(slab.hot ? 0.09 : 0.035) : slab.ink(slab.hot ? 0.1 : 0.04)
    }
  }

  // Glass: light on the top edge
  Rectangle {
    visible: slab.glass && !slab.light && face.visible && slab.height > Style.space(16)
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: 1
    anchors.leftMargin: slab.radius * 0.7
    anchors.rightMargin: slab.radius * 0.7
    height: 1
    color: Qt.rgba(1, 1, 1, slab.filled ? 0.5 : 0.26)
  }
}
