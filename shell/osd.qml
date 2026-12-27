import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
  PanelWindow {
    id: window
    anchors.bottom: true
    margins.bottom: Theme.px(40)
    // Reserves nothing, but is still pushed above the tools bar.
    exclusiveZone: 0
    implicitWidth: Theme.px(480)
    implicitHeight: Theme.px(60)
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "omalauncher-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    onScreenChanged: rescale()
    Component.onCompleted: rescale()
    function rescale() { if (screen) Theme.unit = Math.min(screen.height / 720, screen.width / 1100) }

    Osd { id: osd; anchors.centerIn: parent }
  }

  FileView {
    id: state
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omalauncher-osd.json"
    blockLoading: true
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { osd.show(JSON.parse(text())) } catch (error) { return }
      rest.restart()
    }
  }
  Timer { id: rest; interval: 1300; running: true; onTriggered: { osd.shown = false; gone.start() } }
  Timer { id: gone; interval: 160; onTriggered: if (osd.shown) stop(); else Qt.quit() }
}
