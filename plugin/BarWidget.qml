import QtQuick
import qs.Commons
import qs.Ui

// Boton de la barra para entrar y salir del modo consola. Muestra si hay un
// mando conectado (brillante) y si el modo consola esta abierto (resaltado).
BarWidget {
  id: root
  moduleName: "rami.game-mode"

  readonly property string pluginId: "rami.game-mode"

  property var service: null

  readonly property var gameModeService: root.service
    ? root.service
    : ((root.bar && root.bar.shell && typeof root.bar.shell.serviceFor === "function")
       ? root.bar.shell.serviceFor(root.pluginId) : null)

  readonly property bool connected: gameModeService ? gameModeService.connected === true : false
  readonly property string deviceName: gameModeService ? String(gameModeService.deviceName || "") : ""

  property bool opened: false

  visible: true
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar

    // nf-md-gamepad-variant (retro) — the wheel plugin already owns the
    // modern controller glyph, so this one keeps a visibly different shape.
    text: "󰊲"
    opacity: root.opened ? 1.0 : (root.connected ? 0.9 : 0.45)

    tooltipText: root.opened
      ? "Game Mode — abierto (clic para salir)"
      : (root.connected
         ? "Game Mode — " + root.deviceName + " (clic para entrar)"
         : "Game Mode — sin mando")

    onPressed: function(pressedButton) {
      if (pressedButton !== Qt.LeftButton) return
      if (!root.gameModeService) return
      root.gameModeService.toggleGameMode()
    }
  }

  // Refleja el estado real del overlay para que el icono no mienta.
  function gameModeOpened() {
    if (!root.gameModeService || !root.bar || !root.bar.shell) return false
    var shell = root.bar.shell
    if (typeof shell.isPluginOpen === "function") return shell.isPluginOpen(root.pluginId) === true
    return false
  }

  Timer {
    id: statePoller
    interval: 500
    running: root.visible
    repeat: true
    onTriggered: root.opened = root.gameModeOpened()
  }

  Component.onCompleted: root.opened = root.gameModeOpened()
}
