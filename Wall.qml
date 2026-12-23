import QtQuick
import "Model.js" as Model

// One picture of a theme that is on this computer, drawn small. The file is one that the "My themes" listing
// named inside a theme's backgrounds folder; it is decoded at thumbnail size, off the main thread, only while shown.
Item {
  id: wall

  property string path: ""         // from Model.myThemeList: a picture file in a theme folder on this computer
  property int wide: 320           // the width it is decoded at

  Loader {
    anchors.fill: parent
    active: wall.path !== "" && wall.visible
    sourceComponent: Component {
      Image {
        source: Model.fileUrl(wall.path)
        sourceSize.width: wall.wide
        fillMode: Image.PreserveAspectCrop
        clip: true
        smooth: true
        asynchronous: true
      }
    }
  }
}
