import QtQuick

Item {
  id: root

  property string text: ""
  property real size: 18
  property real maximumWidth: 0
  property bool active: false
  readonly property real overflow: Math.max(0, label.implicitWidth - width)
  readonly property bool scrolling: active && visible && overflow > 0 && Theme.animated

  implicitWidth: Math.min(Math.ceil(label.implicitWidth), maximumWidth)
  implicitHeight: label.implicitHeight
  clip: true

  onOverflowChanged: if (scroll.running) scroll.restart()
  onTextChanged: if (scroll.running) scroll.restart()

  Label {
    id: label
    text: root.text
    size: root.size
    width: x < 0 ? implicitWidth : root.width
    elide: x < 0 ? Text.ElideNone : Text.ElideRight
  }

  SequentialAnimation {
    id: scroll
    running: root.scrolling
    loops: Animation.Infinite
    onStopped: label.x = 0
    PropertyAction { target: label; property: "x"; value: 0 }
    PauseAnimation { duration: 600 }
    NumberAnimation { target: label; property: "x"; to: -root.overflow; duration: root.overflow / Theme.unit * 25 }
    PauseAnimation { duration: 1200 }
    NumberAnimation { target: label; property: "x"; to: 0; duration: Theme.duration(300); easing.type: Easing.OutCubic }
    PauseAnimation { duration: 900 }
  }
}
