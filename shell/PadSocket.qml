import QtQuick
import Quickshell
import Quickshell.Io

Scope {
  id: root

  signal pressed(string action)

  Socket {
    id: socket
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omachine-pad.sock"
    connected: true
    onConnectedChanged: if (!connected) Gamepad.disconnect()
    parser: SplitParser {
      onRead: function(line) {
        if (line.startsWith("do ")) root.pressed(line.slice(3))
        else Gamepad.read(line)
      }
    }
  }
  Timer {
    interval: 2000
    repeat: true
    running: !socket.connected
    onTriggered: socket.connected = true
  }
}
