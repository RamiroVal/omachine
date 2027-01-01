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
    implicitWidth: Theme.px(osd.detail === "" ? 480 : 660)
    implicitHeight: Theme.px(osd.detail === "" ? 60 : 80)
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "omachine-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    onScreenChanged: if (screen) Theme.fit(screen.width, screen.height)
    Component.onCompleted: if (screen) Theme.fit(screen.width, screen.height)

    Osd { id: osd; anchors.centerIn: parent }
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omachine/config.json"
    blockLoading: true
    printErrors: false
    Component.onCompleted: {
      const stored = I18n.parse(text())
      I18n.chosen = stored.language || ""
      Theme.size = Theme.sizeFrom(stored)
    }
  }
  FileView {
    id: state
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omachine-osd.json"
    blockLoading: true
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        const state = JSON.parse(text())
        // Without fading, as a screenshot is waiting for it to be gone.
        if (state.hidden) { osd.visible = false; cleared.start(); return }
        osd.visible = true
        cleared.stop()
        osd.show(state)
      } catch (error) { return }
      rest.restart()
    }
  }
  Timer { id: rest; interval: osd.detail === "" ? 1300 : 4000; running: true; onTriggered: { osd.shown = false; gone.start() } }
  Timer { id: cleared; interval: 50; onTriggered: Qt.quit() }
  Timer { id: gone; interval: 160; onTriggered: if (osd.shown) stop(); else Qt.quit() }
}
