pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  property bool enabled: false
  property string pending: ""

  function play(name) {
    if (!enabled) return
    if (player.running) player.write(name + "\n")
    else pending = name
  }

  Process {
    id: player
    running: root.enabled
    stdinEnabled: true
    command: [Quickshell.shellPath("bin/omalauncher-sound")]
    onStarted: {
      if (root.pending !== "") write(root.pending + "\n")
      root.pending = ""
    }
  }
}
