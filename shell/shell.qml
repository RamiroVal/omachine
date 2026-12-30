import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
  PanelWindow {
    id: window

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omachine"
    WlrLayershell.layer: Store.tools || toolsLeaving.running ? WlrLayer.Bottom : WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Store.tools ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

    Launcher {
      id: launcher
      anchors.fill: parent
      opacity: Store.ready && !Store.leaving && !outro.covered ? 1 : 0
      Behavior on opacity {
        NumberAnimation { duration: Theme.duration(Store.leaving ? 130 : 200); easing.type: Easing.OutCubic }
      }
      onIntroSkipped: if (intro.item) (intro.item as Intro).leave()
    }

    Loader {
      id: intro
      anchors.fill: parent
      active: !Store.returned
      visible: !Store.leaving && !outro.covered
      onActiveChanged: Store.introducing = active
      Component.onCompleted: Store.introducing = active
      sourceComponent: Intro { onFinished: intro.active = false }
    }
    Connections { target: Theme; function onAnimatedChanged() { intro.active = false } }

    Loader {
      id: outro
      readonly property bool covered: item !== null && (item as Outro).covered
      anchors.fill: parent
      active: Store.exiting && Theme.animated
      opacity: Store.leaving ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: Theme.duration(130); easing.type: Easing.OutCubic } }
      sourceComponent: Outro { onFinished: Qt.quit() }
    }
  }

  Timer {
    interval: 400
    running: Store.ready
    onTriggered: Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "start"])
  }

  // Qt only hides a cursor that was already there once it moves.
  Timer {
    interval: 250
    running: Store.ready
    onTriggered: Quickshell.execDetached(["hyprctl", "eval",
      "local at = hl.get_cursor_pos(); if at then hl.dispatch(hl.dsp.cursor.move({ x = at.x + 1, y = at.y })) end"])
  }

  Socket {
    id: pads
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omachine-pad.sock"
    connected: true
    onConnectedChanged: if (!connected) Gamepad.disconnect()
    parser: SplitParser {
      onRead: function(line) {
        if (line.startsWith("do ")) launcher.input(line.slice(3))
        else Gamepad.read(line)
      }
    }
  }
  Timer {
    interval: 2000
    repeat: true
    running: !pads.connected
    onTriggered: pads.connected = true
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded" && !Store.exiting && !Store.leaving) {
        console.info("Hyprland reloaded, which drops the keys")
        Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "start"])
      }
      if (event.name !== "activespecial") return
      var open = event.data.startsWith("special:scratchpad")
      if (Store.tools && !open) toolsLeaving.restart()
      Store.tools = open
    }
  }
  // Raising the launcher right away would cover the tools while they slide out.
  Timer { id: toolsLeaving; interval: 320 }

  // Steam's own windows are notices shown while it prepares the game.
  Connections {
    target: Hyprland
    enabled: Store.launching !== null
    function onRawEvent(event) {
      var data = event.data.split(",")
      if (event.name === "openwindow" ? data[2] !== "steam" && data[1] !== "special:scratchpad"
          : event.name === "movewindow" && data[1] === "omachine") gameShown.start()
    }
  }
  Timer { id: gameShown; interval: 700; onTriggered: if (Store.launching) Store.quit() }

  IpcHandler {
    target: "launcher"
    function status(text: string): void { Store.launchStatus = text }
    function hide(): void { if (Store.launching) Store.quit() }
    function back(id: string, problem: string): void { Store.cameBack(id, problem) }
    function close(): void { Store.leave() }
    function locked(on: bool): void { Store.locked = on }
    function lockFailed(): void { Store.locked = false; Store.lockFailed() }
    function input(action: string): void { launcher.input(action) }
  }
}
