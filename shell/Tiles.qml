import QtQuick

Item {
  id: root

  property bool shown: false
  readonly property int time: 350

  readonly property int tile: Theme.px(60)
  readonly property int columns: Math.ceil(width / tile)
  Repeater {
    model: root.columns * Math.ceil(root.height / root.tile)
    Rectangle {
      id: block
      required property int index
      x: (index % root.columns) * root.tile
      y: Math.floor(index / root.columns) * root.tile
      width: root.tile
      height: root.tile
      color: Theme.background
      Component.onCompleted: opacity = root.shown ? 1 : 0
      Connections { target: root; function onShownChanged() { turn.restart() } }
      SequentialAnimation {
        id: turn
        PauseAnimation { duration: Math.random() * (root.time - 130) }
        NumberAnimation { target: block; property: "opacity"; to: root.shown ? 1 : 0; duration: 130 }
      }
    }
  }
}
