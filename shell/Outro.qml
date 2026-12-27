import QtQuick

Item {
  id: root

  signal finished()
  property bool covered: false
  property bool parting: false

  Tiles { id: tiles; anchors.fill: parent }

  PixelLogo {
    id: logo
    anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -Theme.px(24) }
    area: Qt.size(root.width, root.height)
    assembled: true
    opacity: 0
  }
  Label {
    id: message
    anchors { horizontalCenter: parent.horizontalCenter; top: logo.bottom; topMargin: Theme.px(36) }
    text: I18n.t("launcher.leaving")
    size: 20
    color: Theme.text
    opacity: root.parting ? 0 : logo.opacity
    Behavior on opacity { enabled: root.parting; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
  }

  SequentialAnimation {
    id: arrival
    ScriptAction { script: tiles.shown = true }
    PauseAnimation { duration: 160 }
    NumberAnimation { target: logo; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
    ScriptAction { script: root.covered = true }
    PauseAnimation { duration: 550 }
  }
  Component.onCompleted: Qt.callLater(arrival.start)

  readonly property bool done: covered && !arrival.running && Store.desktopReady
  onDoneChanged: if (done) departure.start()
  SequentialAnimation {
    id: departure
    ScriptAction { script: { root.parting = true; logo.part() } }
    PauseAnimation { duration: 300 }
    ScriptAction { script: tiles.shown = false }
    PauseAnimation { duration: tiles.time + 20 }
    ScriptAction { script: root.finished() }
  }
}
