import QtQuick
import qs.Commons
import "Model.js" as Model

// My themes: every theme on this computer as a picture card, and inside a theme all of its pictures, to choose the
// one it starts with. Putting a theme or a picture on the desktop, and removing a theme you installed, are handed
// to Omarchy's own commands by the panel; nothing here runs anything. Every piece of text is plain text.
Item {
  id: mine

  property var store: null                    // the panel: colours, words and the functions behind the buttons
  readonly property var list: store ? store.mineList : []
  readonly property var open: store ? store.mineOpen : null
  readonly property var picked: open ? Model.wallOf(open, store.minePick) : null
  readonly property real gap: Style.space(8)
  readonly property real cardWidth: Math.floor((width - gap - Style.space(8)) / 2)
  readonly property real pictureHeight: Math.round((cardWidth - Style.space(10)) * 9 / 16)
  readonly property real cardHeight: pictureHeight + Style.space(56)

  readonly property bool onSavers: store !== null && store.mineTab === "savers"
  readonly property bool asCards: store !== null && store.mineCards
  // the themes as cards to move through
  readonly property var themeCards: {
    var out = []
    if (!store || onSavers || !asCards) return out
    for (var i = 0; i < list.length; i++) {
      var t = list[i]
      out.push({ key: t.name, title: t.title, sub: store.tr(t.kind === "s" ? "mineBuiltIn" : "mineYours") + "  \u00B7  " + store.trn("minePictures", t.walls.length).arg(Model.num(t.walls.length)),
                 pic: t.hero ? t.hero.path : "", art: "", entry: t.entry || { name: t.title }, marked: t.current, markWord: store.tr("applied"),
                 buttons: t.current ? [{ id: "pick", word: "minePick", primary: true }] : [{ id: "main", word: "mineApply", primary: true }, { id: "pick", word: "minePick" }] })
    }
    return out
  }
  // the screensavers on this computer
  readonly property var saverCards: {
    var out = []
    if (!store || !onSavers) return out
    var l = store.saverList
    for (var i = 0; i < l.length; i++) {
      var s = l[i], b = s.on ? [] : [{ id: "main", word: "saverUse", primary: true }]
      if (s.own) b.push({ id: "preview", word: "saverPreview" })
      if (s.panel) b.push({ id: "settings", word: "settings" })
      out.push({ key: s.id, title: s.own ? store.tr("saverOmarchy") : s.name, sub: store.tr(s.own ? "saverBuiltIn" : "saverPlugin"), pic: s.path, art: s.art, entry: { name: s.own ? "Omarchy" : s.name },
                 marked: s.on, markWord: store.tr("saverOn"), buttons: b })
    }
    return out
  }

  implicitHeight: open ? page.implicitHeight : front.implicitHeight
  height: implicitHeight

  function turn(rows) { cards.contentY = Math.max(0, Math.min(Math.max(0, cards.contentHeight - cards.height), cards.contentY + rows * (cardHeight + gap))) }
  function reveal(index) { if (cards.visible) cards.positionViewAtIndex(Math.floor(index / 2), ListView.Contain) }

  // ---- Screen 1: Themes | Screensavers, as cards to move through or as the list ----
  Column {
    id: front
    visible: mine.open === null
    width: parent.width
    spacing: mine.gap

  Item {
    id: head
    width: parent.width
    height: Style.space(32)

    Row {
      spacing: Style.space(6)

      Repeater {
        model: [{ id: "themes", word: "themes" }, { id: "savers", word: "screensavers" }]

        Item {
          id: tab
          required property var modelData
          readonly property bool on: mine.store.mineTab === tab.modelData.id
          width: tabText.implicitWidth + Style.space(26)
          height: head.height

          Slab {
            anchors.fill: parent
            glass: mine.store.glass
            light: mine.store.light
            fg: mine.store.fg
            accent: mine.store.accent
            surface: mine.store.surface
            radius: mine.store.glass ? height / 2 : mine.store.radius
            filled: tab.on
            hot: tabArea.containsMouse
          }

          Text {
            id: tabText
            anchors.centerIn: parent
            anchors.verticalCenterOffset: mine.store.glass ? 0 : -Style.space(1)
            textFormat: Text.PlainText
            text: mine.store.tr(tab.modelData.word)
            color: tab.on ? mine.store.accentInk : mine.store.fg
            font.family: mine.store.family
            font.pixelSize: Style.font.body
            font.bold: tab.on
          }

          MouseArea {
            id: tabArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mine.store.setMineTab(tab.modelData.id)
          }
        }
      }
    }

    // Cards | List, for the themes
    Row {
      visible: !mine.onSavers
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(4)

      Repeater {
        model: [{ id: "cards", word: "viewCards" }, { id: "list", word: "viewList" }]

        Item {
          id: mode
          required property var modelData
          readonly property bool on: (mode.modelData.id === "cards") === mine.asCards
          width: modeText.implicitWidth + Style.space(18)
          height: Style.space(26)

          Rectangle {
            anchors.fill: parent
            radius: mine.store.glass ? height / 2 : Style.space(2)
            color: mode.on ? mine.store.glow(0.22) : modeArea.containsMouse ? mine.store.tint(0.1) : "transparent"
            border.width: 1
            border.color: mode.on ? mine.store.accent : mine.store.tint(0.25)
          }

          Text {
            id: modeText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: mine.store.tr(mode.modelData.word)
            color: mode.on ? mine.store.accent : mine.store.fg
            font.family: mine.store.family
            font.pixelSize: Style.font.bodySmall
            font.bold: mode.on
          }

          MouseArea {
            id: modeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mine.store.setMineView(mode.modelData.id)
          }
        }
      }
    }
  }

  // the themes, sideways: a tap on the card in the middle, or Enter, puts it on the desktop
  Carousel {
    id: themeReel
    visible: !mine.onSavers && mine.asCards && mine.themeCards.length > 0
    width: parent.width
    store: mine.store
    cards: mine.themeCards
    at: visible && mine.store ? mine.store.cursor : 0
    onMoved: function(index) { if (visible) mine.store.cursor = index }
    onPicked: function(key, id) {
      var t = Model.myTheme(mine.list, key)
      if (!t) return
      if (id === "pick" || t.current) mine.store.openMineTheme(key)
      else mine.store.mineApply(key, "")
    }
  }

  // the screensavers, the same way
  Carousel {
    id: saverReel
    visible: mine.onSavers && mine.saverCards.length > 0
    width: parent.width
    store: mine.store
    cards: mine.saverCards
    at: visible && mine.store ? mine.store.cursor : 0
    onMoved: function(index) { if (visible) mine.store.cursor = index }
    onPicked: function(key, id) {
      if (id === "preview") mine.store.saverPreview()
      else if (id === "settings") mine.store.saverSettings(key)
      else mine.store.saverUse(key)
    }
  }

  Text {
    visible: mine.onSavers
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    topPadding: mine.saverCards.length > 0 ? 0 : Style.space(18)
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: !mine.store.savers.known ? "\u2026" : mine.saverCards.length > 0 ? mine.store.tr("saverHint") : mine.store.tr("saverEmpty")
    color: mine.store.fg
    opacity: 0.7
    font.family: mine.store.family
    font.pixelSize: mine.saverCards.length > 0 ? Style.font.bodySmall : Style.font.body
  }

  // "Find screensavers in the store"
  Item {
    visible: mine.onSavers && mine.store.savers.known
    anchors.horizontalCenter: parent.horizontalCenter
    width: findText.implicitWidth + Style.space(30)
    height: Style.space(32)

    Slab {
      anchors.fill: parent
      glass: mine.store.glass
      light: mine.store.light
      fg: mine.store.fg
      accent: mine.store.accent
      surface: mine.store.surface
      radius: mine.store.glass ? height / 2 : mine.store.radius
      filled: mine.saverCards.length === 0
      hot: findArea.containsMouse
    }

    Text {
      id: findText
      anchors.centerIn: parent
      anchors.verticalCenterOffset: mine.store.glass ? 0 : -Style.space(1)
      textFormat: Text.PlainText
      text: mine.store.tr("saverFind")
      color: mine.saverCards.length === 0 ? mine.store.accentInk : mine.store.fg
      font.family: mine.store.family
      font.pixelSize: Style.font.bodySmall
      font.bold: mine.saverCards.length === 0
    }

    MouseArea {
      id: findArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: mine.store.findSavers()
    }
  }

  Text {
    id: empty
    visible: !mine.onSavers && mine.list.length === 0
    width: parent.width
    topPadding: Style.space(18)
    bottomPadding: Style.space(18)
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    text: mine.store && mine.store.mine.known ? mine.store.tr("mineEmpty") : "\u2026"
    color: mine.store ? mine.store.fg : "#ffffff"
    opacity: 0.6
    font.family: mine.store ? mine.store.family : "sans-serif"
    font.pixelSize: Style.font.body
  }

  // the themes as the list: a card for every theme on this computer, two in a row
  ListView {
    id: cards
    visible: !mine.onSavers && !mine.asCards && mine.list.length > 0
    width: parent.width
    height: Math.min(contentHeight, Math.max(mine.cardHeight, (mine.cardHeight + mine.gap) * 3 - mine.gap + mine.store.stretch))
    clip: true
    spacing: mine.gap
    boundsBehavior: Flickable.StopAtBounds
    model: visible ? Math.ceil(mine.list.length / 2) : 0

    // how far down the list is
    Rectangle {
      parent: cards
      visible: cards.contentHeight > cards.height
      anchors.right: parent.right
      width: Style.space(4)
      radius: width / 2
      y: cards.height * cards.contentY / cards.contentHeight
      height: Math.max(Style.space(28), cards.height * cards.height / cards.contentHeight)
      color: mine.store.glow(0.85)
      z: 2
    }

    delegate: Row {
      id: pair
      required property int index
      spacing: mine.gap

      Repeater {
        model: [pair.index * 2, pair.index * 2 + 1]

        Item {
          id: card
          required property int modelData
          readonly property var theme: mine.list[card.modelData] || null
          readonly property bool hot: cardArea.containsMouse || applyArea.containsMouse || (mine.store.cursor === card.modelData)
          visible: card.theme !== null
          width: mine.cardWidth
          height: mine.cardHeight

          Slab {
            anchors.fill: parent
            glass: mine.store.glass
            light: mine.store.light
            fg: mine.store.fg
            accent: mine.store.accent
            surface: mine.store.surface
            radius: mine.store.radius
            hot: card.hot
            marked: card.theme !== null && card.theme.current
          }

          Item {
            id: picture
            x: Style.space(5)
            y: Style.space(5)
            width: parent.width - Style.space(10)
            height: mine.pictureHeight

            Logo {
              visible: card.theme !== null && card.theme.hero === null
              anchors.fill: parent
              entry: card.theme ? (card.theme.entry || { name: card.theme.title }) : null
              glass: false
              accent: mine.store.accent
              family: mine.store.family
            }

            Wall {
              anchors.fill: parent
              path: card.theme && card.theme.hero ? card.theme.hero.path : ""
              wide: Math.round(mine.cardWidth * 1.5)
            }

            // "On your desktop now" on the theme in use
            Rectangle {
              visible: card.theme !== null && card.theme.current
              x: Style.space(6)
              y: Style.space(6)
              width: nowText.implicitWidth + Style.space(14)
              height: Style.space(20)
              radius: mine.store.glass ? height / 2 : Style.space(2)
              color: mine.store.accent

              Text {
                id: nowText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "\u2713 " + mine.store.tr("applied")
                color: mine.store.accentInk
                font.family: mine.store.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }
            }
          }

          Text {
            id: cardName
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.right: applyPill.visible ? applyPill.left : parent.right
            anchors.rightMargin: Style.space(8)
            y: picture.y + picture.height + Style.space(8)
            textFormat: Text.PlainText
            text: card.theme ? card.theme.title : ""
            elide: Text.ElideRight
            color: mine.store.fg
            font.family: mine.store.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          Text {
            anchors.left: cardName.left
            anchors.right: cardName.right
            anchors.top: cardName.bottom
            anchors.topMargin: Style.space(1)
            textFormat: Text.PlainText
            text: card.theme ? mine.store.trn("minePictures", card.theme.walls.length).arg(Model.num(card.theme.walls.length)) : ""
            elide: Text.ElideRight
            color: mine.store.fg
            opacity: 0.7
            font.family: mine.store.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: cardArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: mine.store.cursor = card.modelData
            onClicked: mine.store.openMineTheme(card.theme.name)
          }

          // Apply, without opening the theme
          Item {
            id: applyPill
            visible: card.theme !== null && !card.theme.current
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8)
            y: picture.y + picture.height + Style.space(11)
            width: applyText.implicitWidth + Style.space(22)
            height: Style.space(26)

            Slab {
              anchors.fill: parent
              glass: mine.store.glass
              light: mine.store.light
              fg: mine.store.fg
              accent: mine.store.accent
              surface: mine.store.surface
              radius: mine.store.glass ? height / 2 : mine.store.radius
              filled: applyArea.containsMouse
              marked: !applyArea.containsMouse
              hot: applyArea.containsMouse
            }

            Text {
              id: applyText
              anchors.centerIn: parent
              anchors.verticalCenterOffset: mine.store.glass ? 0 : -Style.space(1)
              textFormat: Text.PlainText
              text: mine.store.tr("mineApply")
              color: applyArea.containsMouse ? mine.store.accentInk : mine.store.accent
              font.family: mine.store.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }

            MouseArea {
              id: applyArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: mine.store.mineApply(card.theme.name, "")
            }
          }
        }
      }
    }
  }

  }

  // ---- Screen 2: one theme, its pictures, and the one it starts with ----
  Column {
    id: page
    visible: mine.open !== null
    width: parent.width
    spacing: mine.gap

    // the chosen picture, large
    Item {
      width: parent.width
      height: Math.round(width * 0.5)

      Slab {
        anchors.fill: parent
        glass: mine.store.glass
        light: mine.store.light
        fg: mine.store.fg
        accent: mine.store.accent
        surface: mine.store.surface
        radius: mine.store.radius
      }

      Logo {
        visible: mine.picked === null || !mine.picked.thumb
        anchors.fill: parent
        anchors.margins: Style.space(5)
        entry: mine.open ? (mine.open.entry || { name: mine.open.title }) : null
        glass: false
        accent: mine.store.accent
        family: mine.store.family
      }

      Wall {
        anchors.fill: parent
        anchors.margins: Style.space(5)
        path: mine.picked && mine.picked.thumb ? mine.picked.path : ""
        wide: Math.round(mine.width * 1.5)
      }

      Rectangle {
        visible: mine.picked !== null && mine.open !== null && mine.picked.key === mine.open.start
        x: Style.space(11)
        y: Style.space(11)
        width: stateText.implicitWidth + Style.space(14)
        height: Style.space(20)
        radius: mine.store.glass ? height / 2 : Style.space(2)
        color: mine.store.accent

        Text {
          id: stateText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "\u2713 " + mine.store.tr(mine.open && mine.open.current ? "mineShowing" : "mineStarts")
          color: mine.store.accentInk
          font.family: mine.store.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }

      Rectangle {
        visible: mine.picked !== null
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Style.space(11)
        width: Math.min(parent.width - Style.space(22), pickedText.implicitWidth + Style.space(14))
        height: Style.space(20)
        radius: mine.store.glass ? height / 2 : Style.space(2)
        color: Qt.rgba(0, 0, 0, 0.62)

        Text {
          id: pickedText
          anchors.fill: parent
          anchors.leftMargin: Style.space(7)
          anchors.rightMargin: Style.space(7)
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: mine.picked ? (mine.picked.video ? mine.store.tr("mineVideo") + ": " : "") + Model.wallLabel(mine.picked.file) : ""
          elide: Text.ElideRight
          color: "#ffffff"
          font.family: mine.store.family
          font.pixelSize: Style.font.bodySmall
        }
      }
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: mine.open ? mine.store.tr(mine.open.kind === "s" ? "mineBuiltIn" : "mineYours") + "  \u00B7  " + mine.store.trn("minePictures", mine.open.walls.length).arg(Model.num(mine.open.walls.length)) : ""
      elide: Text.ElideRight
      color: mine.store.fg
      opacity: 0.75
      font.family: mine.store.family
      font.pixelSize: Style.font.bodySmall
    }

    Text {
      visible: mine.open !== null && mine.open.walls.length === 0
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: mine.store.tr("mineNoPictures")
      color: mine.store.fg
      opacity: 0.75
      font.family: mine.store.family
      font.pixelSize: Style.font.body
    }

    // every picture of the theme; a click chooses it
    Flickable {
      id: thumbs
      readonly property real side: Math.floor((width - Style.space(18)) / 4)
      readonly property real tall: Math.round(side * 9 / 16)
      visible: mine.open !== null && mine.open.walls.length > 0
      width: parent.width
      height: Math.min(contentHeight, Math.max(tall, (tall + Style.space(6)) * 3 - Style.space(6) + mine.store.stretch))
      contentHeight: thumbGrid.height
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      Grid {
        id: thumbGrid
        width: parent.width
        columns: 4
        spacing: Style.space(6)

        Repeater {
          model: mine.open ? mine.open.walls : []

          Item {
            id: thumb
            required property var modelData
            required property int index
            readonly property bool on: mine.store.minePick === thumb.modelData.key
            width: thumbs.side
            height: thumbs.tall

            Rectangle {
              anchors.fill: parent
              radius: Style.space(3)
              color: mine.store.tint(0.08)
            }

            Wall {
              anchors.fill: parent
              anchors.margins: Style.space(2)
              path: thumb.modelData.thumb ? thumb.modelData.path : ""
              wide: Math.round(thumbs.side * 1.5)
            }

            Text {
              visible: !thumb.modelData.thumb
              anchors.fill: parent
              anchors.margins: Style.space(4)
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              wrapMode: Text.WrapAnywhere
              maximumLineCount: 2
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: (thumb.modelData.video ? "\u25B6 " : "") + Model.wallLabel(thumb.modelData.file)
              color: mine.store.fg
              font.family: mine.store.family
              font.pixelSize: Style.font.bodySmall
            }

            Rectangle {
              anchors.fill: parent
              radius: Style.space(3)
              color: "transparent"
              border.width: thumb.on || thumbArea.containsMouse ? 2 : 0
              border.color: thumb.on ? mine.store.accent : mine.store.glow(0.6)
            }

            // the picture showing now, or the one this theme starts with
            Rectangle {
              visible: mine.open !== null && thumb.modelData.key === mine.open.start
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.space(4)
              width: Style.space(16)
              height: width
              radius: width / 2
              color: mine.store.accent

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "\u2713"
                color: mine.store.accentInk
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }
            }

            MouseArea {
              id: thumbArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: mine.store.pickWall(thumb.modelData.key)
            }
          }
        }
      }
    }

    // what can be done with it
    Flow {
      visible: mine.open !== null && !mine.store.mineAsk
      width: parent.width
      spacing: mine.gap

      Repeater {
        model: mine.store ? mine.store.mineActions : []

        Item {
          id: act
          required property var modelData
          required property int index
          readonly property bool hot: actArea.containsMouse
          readonly property bool primary: act.index === 0 && !act.modelData.done
          width: actText.implicitWidth + Style.space(30)
          height: Style.space(34)

          Slab {
            anchors.fill: parent
            glass: mine.store.glass
            light: mine.store.light
            fg: mine.store.fg
            accent: mine.store.accent
            surface: mine.store.surface
            radius: mine.store.glass ? height / 2 : mine.store.radius
            filled: act.primary
            marked: act.modelData.done
            hot: act.hot
          }

          Text {
            id: actText
            anchors.centerIn: parent
            anchors.verticalCenterOffset: mine.store.glass ? 0 : -Style.space(1)
            textFormat: Text.PlainText
            text: (act.modelData.done ? "\u2713 " : "") + mine.store.tr(act.modelData.word)
            color: act.modelData.done ? mine.store.accent : act.primary ? mine.store.accentInk : mine.store.fg
            font.family: mine.store.family
            font.pixelSize: Style.font.body
            font.bold: act.primary
          }

          MouseArea {
            id: actArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mine.store.mineRun(act.modelData.id)
          }
        }
      }
    }

    // "Remove this theme?": Cancel comes first, and nothing is removed without the second click
    Column {
      visible: mine.open !== null && mine.store.mineAsk
      width: parent.width
      spacing: mine.gap

      Text {
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: mine.open ? mine.store.tr("mineRemoveAsk").arg(mine.open.title) : ""
        color: mine.store.fg
        font.family: mine.store.family
        font.pixelSize: Style.font.body
      }

      Row {
        spacing: mine.gap

        Repeater {
          model: ["cancel", "mineRemoveYes"]

          Item {
            id: answer
            required property string modelData
            required property int index
            width: answerText.implicitWidth + Style.space(30)
            height: Style.space(34)

            Slab {
              anchors.fill: parent
              glass: mine.store.glass
              light: mine.store.light
              fg: mine.store.fg
              accent: mine.store.accent
              surface: mine.store.surface
              radius: mine.store.glass ? height / 2 : mine.store.radius
              filled: answer.index === 0
              hot: answerArea.containsMouse
            }

            Text {
              id: answerText
              anchors.centerIn: parent
              anchors.verticalCenterOffset: mine.store.glass ? 0 : -Style.space(1)
              textFormat: Text.PlainText
              text: mine.store.tr(answer.modelData)
              color: answer.index === 0 ? mine.store.accentInk : mine.store.fg
              font.family: mine.store.family
              font.pixelSize: Style.font.body
              font.bold: answer.index === 0
            }

            MouseArea {
              id: answerArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: mine.store.mineAnswer(answer.index === 1)
            }
          }
        }
      }
    }

    Text {
      visible: mine.open !== null && mine.open.walls.length > 0 && !mine.store.mineAsk
      width: parent.width
      wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: mine.store.tr("mineHint")
      color: mine.store.fg
      opacity: 0.7
      font.family: mine.store.family
      font.pixelSize: Style.font.bodySmall
    }
  }
}
