import QtQuick

Item {
  id: root

  required property var game
  property bool selected: false
  property real growth: 1.1
  signal pressed()
  signal optionsPressed()

  z: selected ? 2 : scale > 1 ? 1 : 0
  scale: selected ? growth : 1
  Behavior on scale { NumberAnimation { duration: Theme.duration(200); easing.type: Easing.OutCubic } }

  Rectangle {
    anchors.fill: parent
    color: Theme.raised

    Placeholder {
      anchors.fill: parent
      visible: art.status !== Image.Ready
      game: root.game
      titled: true
    }
    Image {
      id: art
      anchors.fill: parent
      asynchronous: true
      fillMode: Image.PreserveAspectCrop
      source: root.game.cover ? "file://" + root.game.cover : ""
      sourceSize.width: Math.round(root.width * root.growth)
      mipmap: true
    }
  }
  Rectangle {
    anchors { fill: parent; margins: -Theme.px(2) }
    opacity: root.selected ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.duration(200); easing.type: Easing.OutCubic } }
    visible: opacity > 0
    color: "transparent"
    radius: Theme.rounding
    border.width: Theme.px(2)
    border.color: Theme.accent
  }
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: mouse => mouse.button === Qt.RightButton ? root.optionsPressed() : root.pressed()
  }
}
