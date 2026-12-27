import QtQuick

Rectangle {
  id: root

  property var game: null
  property bool titled: false
  property real footer: 0

  color: Theme.raised
  clip: true

  Label {
    anchors.centerIn: parent
    anchors.verticalCenterOffset: root.titled ? -root.height * 0.08 : 0
    text: root.game ? root.game.sortTitle.charAt(0).toUpperCase() : ""
    font.pixelSize: Math.max(1, Math.round(root.height * (root.titled ? 0.42 : 0.6)))
    font.bold: true
    color: Theme.accent
    opacity: root.titled ? 1 : 0.35
  }
  Label {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(8); bottomMargin: Theme.px(8) + root.footer }
    visible: root.titled
    text: root.game ? root.game.title : ""
    size: 12
    font.bold: true
    wrapMode: Text.Wrap
    maximumLineCount: 2
    elide: Text.ElideRight
    horizontalAlignment: Text.AlignHCenter
  }
}
