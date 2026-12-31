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
      footer: Store.severalStores ? Theme.px(28) : 0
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
    Chip {
      anchors { left: parent.left; bottom: parent.bottom; margins: Theme.px(6) }
      visible: Store.severalStores
      text: Store.storeText(root.game)
    }
    Chip {
      anchors { left: parent.left; top: parent.top; margins: Theme.px(6) }
      visible: Store.openId(root.game) !== ""
      text: I18n.t("game.open")
      ink: Theme.accent
    }
    Chip {
      anchors { left: parent.left; top: parent.top; margins: Theme.px(6) }
      visible: Store.isHidden(root.game) && Store.openId(root.game) === ""
      text: Icons.named("hidden")
      size: 17
    }
    Chip {
      anchors { right: parent.right; top: parent.top; margins: Theme.px(6) }
      visible: Store.isFavorite(root.game)
      text: Icons.named("favorite")
      size: 17
      ink: Theme.accent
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
