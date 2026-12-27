import QtQuick

Item {
  id: root
  property string name: ""
  property string icon: ""
  property string text: ""
  property real textWidth: Theme.px(130)
  property color iconColor: Theme.strong
  signal pressed()

  height: parent.height
  width: row.implicitWidth + Theme.px(24)

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Theme.px(10)
    Label { anchors.verticalCenter: parent.verticalCenter; text: root.icon; size: 18; color: root.iconColor }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.text !== ""
      width: Math.min(implicitWidth, root.textWidth)
      elide: Text.ElideRight
      text: root.text
      size: 13
    }
  }
  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.pressed() }
}
