import QtQuick

Rectangle {
  id: root
  property int value: 0
  property bool dimmed: false
  height: Theme.px(6)
  color: Qt.alpha(Theme.text, 0.35)
  Rectangle {
    height: parent.height
    width: parent.width * root.value / 100
    color: root.dimmed ? Theme.text : Theme.accent
    Behavior on width { NumberAnimation { duration: Theme.duration(140); easing.type: Easing.OutCubic } }
  }
}
