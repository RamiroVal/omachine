import QtQuick

Item {
  id: root
  property string name: ""
  property string icon: ""
  property int value: 0
  property bool dimmed: false
  property bool narrow: false
  property var keys: []
  signal picked(int percent)
  signal iconPressed()

  height: parent.height
  width: row.implicitWidth + Theme.px(24)

  WheelHandler { onWheel: event => root.picked(root.value + (event.angleDelta.y > 0 ? 5 : -5)) }
  Row {
    id: row
    anchors.centerIn: parent
    height: parent.height
    spacing: Theme.px(8)
    KeyCap { anchors.verticalCenter: parent.verticalCenter; visible: root.keys.length > 0; key: root.keys[0] || "" }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      width: Theme.px(22)
      horizontalAlignment: Text.AlignHCenter
      text: root.icon
      size: 18
      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.iconPressed() }
    }
    Item {
      width: Theme.px(root.narrow ? 64 : 100)
      height: parent.height
      Meter { anchors.verticalCenter: parent.verticalCenter; width: parent.width; value: root.value; dimmed: root.dimmed }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function pick(x) { root.picked(Math.round(Math.max(0, Math.min(1, x / width)) * 100)) }
        onPressed: mouse => pick(mouse.x)
        onPositionChanged: mouse => pick(mouse.x)
      }
    }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      width: Theme.px(38)
      horizontalAlignment: Text.AlignRight
      text: root.value + "%"
      size: 13
      font.bold: true
    }
    KeyCap { anchors.verticalCenter: parent.verticalCenter; visible: root.keys.length > 0; key: root.keys[1] || "" }
  }
}
