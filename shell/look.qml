import QtQuick
import Quickshell

ShellRoot {
  FloatingWindow {
    readonly property var size: (Quickshell.env("LOOK_SIZE") || "3440x1440").split("x")
    implicitWidth: Number(size[0])
    implicitHeight: Number(size[1])

    Component.onCompleted: {
      Gamepad.chosen = Quickshell.env("LOOK_PAD") || ""
      Store.downloadArt = false
      Store.updates = false
      Sounds.enabled = false
    }

    Launcher { id: launcher; width: parent.width; height: parent.height }

    Timer {
      interval: 900
      running: Store.ready
      onTriggered: {
        if (Quickshell.env("LOOK_LANGUAGE")) I18n.chosen = Quickshell.env("LOOK_LANGUAGE")
        var actions = (Quickshell.env("LOOK_INPUT") || "").split(" ").filter(a => a !== "")
        for (let i = 0; i < actions.length; i++) {
          if (actions[i] === "launching") Store.launching = launcher.view.game
          else if (actions[i] === "update") { Store.updates = true; Store.updateShown = Store.today(); Store.readUpdate(Quickshell.env("LOOK_UPDATE") || '{"version":"9.9.9","current":"1.0.0","installable":true,"notes":""}'); launcher.openUpdate() }
          else if (actions[i] === "art") { Store.idleArt = true; launcher.rest() }
          else launcher.input(actions[i])
        }
        shot.start()
      }
    }
    Timer {
      id: shot
      interval: 900
      onTriggered: launcher.grabToImage(result => { result.saveToFile(Quickshell.env("LOOK_OUT")); Qt.quit() })
    }
  }
}
