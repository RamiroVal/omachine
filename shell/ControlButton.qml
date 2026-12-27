import QtQuick

Item {
  id: root
  property string name: ""
  property string icon: ""
  property string text: ""
  property real textWidth: Theme.px(130)
  property color iconColor: Theme.strong
  property bool selected: false
  signal pressed()

  height: parent.height
  width: row.implicitWidth + Theme.px(24)

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Theme.px(10)
    Label { anchors.verticalCenter: parent.verticalCenter; text: root.icon; size: 18; color: root.iconColor }
    ScrollingLabel {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.text !== ""
      maximumWidth: root.textWidth
      active: root.selected || mouse.containsMouse
      text: root.text
      size: 13
    }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pressed() }
}
