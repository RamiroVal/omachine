import QtQuick

Rectangle {
  id: root
  property var hints: []
  property var shown: []
  readonly property alias changing: change.running
  onHintsChanged: {
    if (shown.length === 0) shown = hints
    else if (changing || JSON.stringify(hints) !== JSON.stringify(shown)) change.restart()
  }
  SequentialAnimation {
    id: change
    NumberAnimation { target: row; property: "opacity"; to: 0; duration: Theme.duration(90); easing.type: Easing.OutCubic }
    ScriptAction { script: root.shown = root.hints }
    NumberAnimation { target: row; property: "opacity"; to: 1; duration: Theme.duration(160); easing.type: Easing.OutCubic }
  }

  height: Theme.px(40)
  color: Theme.bar

  Row {
    id: row
    anchors.centerIn: parent
    scale: Math.min(1, (parent.width - Theme.px(24)) / Math.max(1, width))
    spacing: Theme.px(32)
    visible: Gamepad.ready
    Repeater {
      model: root.shown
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
