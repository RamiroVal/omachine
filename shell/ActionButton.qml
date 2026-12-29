import QtQuick

Rectangle {
  id: root

  property string key: ""
  property string text: ""
  property bool primary: false
  signal clicked()

  opacity: enabled ? 1 : 0.45

  implicitWidth: row.implicitWidth + Theme.px(40)
  implicitHeight: Theme.px(48)
  radius: Theme.rounding
  color: mouse.pressed ? Qt.alpha(ink, 0.22) : primary ? Theme.chosenFill : mouse.containsMouse ? Theme.cursorFill : Theme.controlFill
  border.width: Theme.hairline
  border.color: primary ? Theme.accent : Theme.controlLine
  readonly property color ink: primary ? Theme.accent : Theme.strong

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Theme.px(12)
    KeyCap { key: root.key; anchors.verticalCenter: parent.verticalCenter }
    Label {
      id: label
      text: root.text
      color: root.ink
      anchors.verticalCenter: parent.verticalCenter
    }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
