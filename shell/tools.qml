import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
  id: root
  PanelWindow {
    id: window
    anchors { left: true; right: true; bottom: true }
    implicitHeight: Theme.px(156)
    color: "transparent"
    WlrLayershell.namespace: "omachine-tools"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !tools.shown || confirm.opened ? WlrKeyboardFocus.None
      : tools.searching ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    onScreenChanged: if (screen) Theme.unit = Math.min(screen.height / 720, screen.width / 1100)
    Component.onCompleted: if (screen) Theme.unit = Math.min(screen.height / 720, screen.width / 1100)

    Tools { id: tools; anchors.fill: parent; dialog: confirm; keyboard: letters; Component.onCompleted: shown = true; onHidden: Qt.quit() }
  }

  PanelWindow {
    anchors { left: true; bottom: true }
    margins { left: Theme.px(20); bottom: Theme.px(12) }
    visible: letters.opacity > 0
    exclusiveZone: 0
    implicitWidth: letters.implicitWidth
    implicitHeight: letters.implicitHeight
    color: "transparent"
    WlrLayershell.namespace: "omachine-tools-keyboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    ToolsKeyboard { id: letters; anchors.fill: parent; panel: tools }
  }

  PanelWindow {
    anchors { left: true; right: true; top: true; bottom: true }
    visible: confirm.opacity > 0
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "omachine-tools-dialog"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: confirm.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MenuDialog {
      id: confirm
      anchors.fill: parent
      focus: true
      Keys.onPressed: function(event) {
        var action = ({ [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept",
          [Qt.Key_Space]: "accept", [Qt.Key_Escape]: "back" })[event.key]
        if (!action) return
        event.accepted = true
        tools.input(action)
      }
    }
  }

  // The launcher's own idle timer stops while the tools are open.
  readonly property bool unattended: quiet.isIdle && !padQuiet.running
  onUnattendedChanged: if (unattended) Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "lock"])
  IdleMonitor {
    id: quiet
    enabled: IdleLock.seconds > 0 && tools.shown
    timeout: Math.max(1, IdleLock.seconds)
  }
  Timer { id: padQuiet; interval: Math.max(1, IdleLock.seconds) * 1000; running: true }

  property bool closing: false
  function close() {
    if (closing) return
    closing = true
    Sounds.play("back")
    Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "tools"])
  }
  // Without an answer it has to be possible to try again.
  Timer {
    interval: 1500
    running: root.closing
    onTriggered: { console.warn("the tools didn't close"); root.closing = false }
  }
  Connections { target: tools; function onCloseRequested() { root.close() } }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded") {
        console.info("Hyprland reloaded, which drops the keys")
        Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "start"])
      }
      if (event.name !== "activespecial") return
      console.info("special workspace: " + event.data)
      tools.shown = event.data.startsWith("special:scratchpad")
      root.closing = false
      if (!tools.shown) confirm.opened = false
    }
  }

  Socket {
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omachine-pad.sock"
    connected: true
    parser: SplitParser { 
      onRead: function(line) {
        if (line.startsWith("do ")) { padQuiet.restart(); tools.input(line.slice(3)) }
        else Gamepad.read(line)
      }
    }
  }
}
