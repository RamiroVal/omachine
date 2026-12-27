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
  color: primary ? Theme.accent : Theme.background
  border.width: primary ? 0 : Theme.px(2)
  border.color: Theme.line

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Theme.px(12)
    KeyCap { key: root.key; onAccent: root.primary; anchors.verticalCenter: parent.verticalCenter }
    Label {
      id: label
      text: root.text
      font.bold: true
      color: root.primary ? Theme.accentText : Theme.strong
      anchors.verticalCenter: parent.verticalCenter
    }
  }
  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
