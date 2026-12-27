import QtQuick

Rectangle {
  property var hints: []

  height: Theme.px(40)
  color: Theme.bar

  Row {
    anchors.centerIn: parent
    spacing: Theme.px(32)
    Repeater {
      model: hints
      Row {
        id: hint
        required property var modelData
        spacing: Theme.px(8)
        Repeater { model: hint.modelData[0]; KeyCap { required property string modelData; key: modelData } }
        Label { text: hint.modelData[1]; size: 15; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
      }
    }
  }
}
