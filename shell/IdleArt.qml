import QtQuick

Rectangle {
  id: root

  property var games: []
  property int index: 0
  readonly property var game: games[index] || null
  // Moves around so that nothing stays in the same place of an OLED screen.
  property int corner: Math.floor(Math.random() * 4)
  readonly property bool onRight: corner === 1 || corner === 2
  readonly property bool onTop: corner >= 2

  function next() {
    index = (index + 1) % Math.max(1, games.length)
    corner = (corner + 1 + Math.floor(Math.random() * 3)) % 4
  }

  color: "black"
  Component.onCompleted: games = Store.shuffled(Store.artGames)

  FadeImage {
    anchors.fill: parent
    source: root.game ? "file://" + root.game.hero : ""
    fadeTime: 1200

    // Always a little larger than the screen, so that moving never shows an edge.
    scale: 1.03
    SequentialAnimation on scale {
      running: Theme.animated
      loops: Animation.Infinite
      NumberAnimation { from: 1.03; to: 1.13; duration: 36000; easing.type: Easing.InOutSine }
      NumberAnimation { from: 1.13; to: 1.03; duration: 36000; easing.type: Easing.InOutSine }
    }
    transform: Translate { x: root.width * root.drift }
  }
  property real drift: 0
  SequentialAnimation on drift {
    running: Theme.animated
    loops: Animation.Infinite
    NumberAnimation { to: 0.012; duration: 13000; easing.type: Easing.InOutSine }
    NumberAnimation { to: -0.012; duration: 26000; easing.type: Easing.InOutSine }
    NumberAnimation { to: 0; duration: 13000; easing.type: Easing.InOutSine }
  }

  Timer { interval: 12000; running: true; repeat: true; onTriggered: change.start() }
  SequentialAnimation {
    id: change
    NumberAnimation { target: info; property: "opacity"; to: 0; duration: Theme.duration(300); easing.type: Easing.OutCubic }
    ScriptAction { script: root.next() }
    PauseAnimation { duration: Theme.duration(700) }
    NumberAnimation { target: info; property: "opacity"; to: 1; duration: Theme.duration(500); easing.type: Easing.OutCubic }
  }

  Column {
    id: info
    readonly property real margin: Theme.px(48)
    x: root.onRight ? root.width - width - margin : margin
    y: root.onTop ? margin : root.height - height - margin
    width: Theme.px(320)
    spacing: Theme.px(16)
    // Without a graphics card, as in bin/look, effects draw nothing.
    layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
    layer.effect: LogoShadow {}

    Image {
      id: logo
      visible: status === Image.Ready
      width: parent.width
      height: Theme.px(140)
      source: root.game && root.game.logo ? "file://" + root.game.logo : ""
      sourceSize: Qt.size(width, height)
      asynchronous: true
      fillMode: Image.PreserveAspectFit
      horizontalAlignment: root.onRight ? Image.AlignRight : Image.AlignLeft
      verticalAlignment: root.onTop ? Image.AlignTop : Image.AlignBottom
    }
    Label {
      visible: logo.source.toString() === "" || logo.status === Image.Error
      width: parent.width
      text: root.game ? root.game.title : ""
      size: 28
      font.bold: true
      color: "white"
      wrapMode: Text.Wrap
      maximumLineCount: 3
      elide: Text.ElideRight
      horizontalAlignment: root.onRight ? Text.AlignRight : Text.AlignLeft
    }
    Label {
      width: parent.width
      text: Clock.text
      size: 24
      font.bold: true
      color: "white"
      horizontalAlignment: root.onRight ? Text.AlignRight : Text.AlignLeft
    }
  }
}
