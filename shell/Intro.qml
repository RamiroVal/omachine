import QtQuick

Item {
  id: root

  signal finished()
  property bool leaving: false

  function leave() {
    if (leaving) return
    leaving = true
    gone.start()
  }

  Tiles { id: tiles; anchors.fill: parent; shown: !root.leaving }
  PixelLogo {
    id: logo
    anchors.centerIn: parent
    area: Qt.size(root.width, root.height)
    opacity: root.leaving ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
  }
  Component.onCompleted: logo.gather()

  Timer { id: assembled; interval: 1450; running: true }
  readonly property bool done: !assembled.running && Store.ready
  onDoneChanged: if (done) leave()
  Timer { id: gone; interval: tiles.time + 20; onTriggered: root.finished() }
}
