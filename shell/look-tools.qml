import QtQuick
import Quickshell

ShellRoot {
  FloatingWindow {
    readonly property var size: (Quickshell.env("LOOK_SIZE") || "3440x1440").split("x")
    implicitWidth: Number(size[0])
    implicitHeight: Number(size[1])
    Component.onCompleted: {
      Theme.unit = Math.min(size[1] / 720, size[0] / 1100)
      Gamepad.chosen = Quickshell.env("LOOK_PAD") || ""
    }

    Rectangle {
      id: scene
      anchors.fill: parent
      color: Theme.raised

      Tools {
        id: tools
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(156)
        dialog: confirm
        keyboard: letters
        shown: true
        function survey() {}
      }
      ToolsKeyboard {
        id: letters
        anchors { left: parent.left; bottom: tools.top; leftMargin: Theme.px(20); bottomMargin: Theme.px(12) }
        panel: tools
      }
      MenuDialog { id: confirm; anchors.fill: parent }
    }

    Timer {
      interval: 900
      running: true
      onTriggered: {
        Sounds.enabled = false
        if (Quickshell.env("LOOK_LANGUAGE")) I18n.chosen = Quickshell.env("LOOK_LANGUAGE")
        tools.searching = false
        tools.windows = ["open", "minimized"].map((place, i) => ({ address: "0x" + i, place: place, name: "", app: tools.slug(tools.apps[i]) }))
        var actions = (Quickshell.env("LOOK_INPUT") || "").split(" ").filter(a => a !== "")
        for (var i = 0; i < actions.length; i++) tools.input(actions[i])
        shot.start()
      }
    }
    Timer {
      id: shot
      interval: 900
      onTriggered: scene.grabToImage(result => { result.saveToFile(Quickshell.env("LOOK_OUT")); Qt.quit() })
    }
  }
}
