import QtQuick

Rectangle {
  id: root
  property var hints: []

  height: Theme.px(40)
  color: Theme.bar

  Row {
    anchors.centerIn: parent
    scale: Math.min(1, (parent.width - Theme.px(24)) / Math.max(1, width))
    spacing: Theme.px(32)
    visible: Gamepad.ready
    Repeater {
      model: root.hints
      Row {
        id: hint
        required property var modelData
        spacing: Theme.px(8)
        Repeater { model: Gamepad.caps(hint.modelData[0]); KeyCap { required property string modelData; key: modelData } }
        Label { text: hint.modelData[1]; size: 15; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
      }
    }
  }
}
