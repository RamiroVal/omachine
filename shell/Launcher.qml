import QtQuick
import Quickshell

FocusScope {
  id: root

  property int section: 0
  onSectionChanged: {
    if (settled) Sounds.play("section")
    if (section === 1) libraryLoader.active = true
    Store.section = section
  }
  property bool settled: false
  function settle() {
    if (settled || !Store.ready) return
    section = Store.section
    Qt.callLater(function() {
      settled = true
      if (Store.returned) Store.tell(Store.returned[2], Quickshell.env("OMALAUNCHER_PROBLEM") || "")
    })
  }
  Component.onCompleted: settle()
  Connections { target: Store; function onReadyChanged() { root.settle() } }
  readonly property var view: section === 0 ? home : library
  readonly property bool empty: Store.ready && Store.games.length === 0

  focus: true
  onWidthChanged: rescale()
  onHeightChanged: rescale()
  function rescale() { if (width > 0 && height > 0) Theme.unit = Math.min(height / 720, width / 1100) }

  signal introSkipped()

  function openTools() { Quickshell.execDetached([Quickshell.shellPath("../bin/omalauncher-console"), "tools"]) }

  function input(action) {
    var opened = menu.opened, entry = menu.index, section = root.section, game = view.game
    act(action)
    if (menu.opened !== opened) { if (action !== "accept" || menu.opened) Sounds.play(menu.opened ? "open" : "back") }
    else if (menu.index !== entry && action !== "accept") Sounds.play("move")
    else if (view.game !== game && root.section === section) Sounds.play("move")
    else if (action === "back" && (Store.leaving || Store.exiting)) Sounds.play("back")
  }

  function act(action) {
    if (action.startsWith("+")) return
    if (Store.leaving || Store.exiting || Store.locked || Store.tools) return
    mouseInUse = false
    if (idle.running) idle.restart()
    if (action === "close") { Store.leave(); return }
    if (Store.introducing) { introSkipped(); return }
    if (Store.launching) { if (action === "back") Store.quit(); return }
    if (action === "tools") { menu.opened = false; openTools(); return }
    if (menu.opened) { menu.input(action); return }
    if (action === "menu") mainMenu()
    else if (action === "prevTab" || action === "nextTab") section = 1 - section
    else if (action === "back") { if (section === 1) section = 0; else Store.leave() }
    else if (empty) return
    else if (action === "accept") Store.play(view.game)
    else if (action === "options") gameMenu(view.game)
    else view.input(action)
  }

  readonly property var keys: ({
    [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
    [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept", [Qt.Key_Space]: "accept",
    [Qt.Key_Escape]: "back", [Qt.Key_Backspace]: "back", [Qt.Key_X]: "options", [Qt.Key_M]: "menu",
    [Qt.Key_Tab]: "nextTab", [Qt.Key_Backtab]: "prevTab",
    [Qt.Key_PageUp]: "prevLetter", [Qt.Key_PageDown]: "nextLetter"
  })
  Keys.onPressed: function(event) {
    var action = keys[event.key]
    if (!action) return
    event.accepted = true
    if (!event.isAutoRepeat || ["left", "right", "up", "down"].indexOf(action) >= 0) input(action)
  }

  function gameMenu(game) {
    menu.open(game.title, function() {
      var entries = [{ label: "Jugar", run: function() { Store.play(game) } }]
      if (game.source === "steam") {
        entries.push({ label: "Propiedades y Proton, en Steam",
          run: function() { Store.openInSteam("steam://gameproperties/" + game.appId) } })
        entries.push({ label: "Ver en Steam",
          run: function() { Store.openInSteam("steam://nav/games/details/" + game.appId) } })
      }
      if (game.installPath && game.source !== "sideload")
        entries.push({ label: "Abrir carpeta", run: function() { Store.runAndQuit(["xdg-open", game.installPath]) } })
      return entries
    })
  }

  function mainMenu() {
    menu.open("Menú", function() {
      return [
        { label: "Herramientas", value: "Super + S", run: openTools },
        { label: "Tiendas", value: "›", keepOpen: true, run: storesMenu },
        { label: "Cerrar Steam y Heroic al jugar", value: Store.closeStores ? "Sí" : "No", keepOpen: true,
          run: Store.toggleCloseStores },
        { label: "Sonidos", value: Store.sounds ? "Sí" : "No", keepOpen: true, run: Store.toggleSounds },
        { label: "Descargar imágenes", value: Store.downloadArt ? "Sí" : "No", keepOpen: true, run: Store.toggleArt },
        { label: "Bloquear", run: Store.lock },
        { label: "Suspender", run: function() { Quickshell.execDetached(["systemctl", "suspend"]) } },
        { label: "Reiniciar", keepOpen: true,
          run: function() { confirm("¿Reiniciar el equipo?", "Reiniciar", ["omarchy-system", "reboot"]) } },
        { label: "Apagar", keepOpen: true,
          run: function() { confirm("¿Apagar el equipo?", "Apagar", ["omarchy-system", "shutdown"]) } },
        { label: "Salir al escritorio", run: function() { Store.leave() } }
      ]
    })
  }

  Connections { target: Store; function onTroubled(game, problem) { root.troubleMenu(game, problem) } }

  function troubleMenu(game, problem) {
    var steam = game.source === "steam"
    Sounds.play("problem")
    menu.open(problem === "failed" ? "Steam no pudo abrir " + game.title : game.title + " se cerró al abrirse", function() {
      return [
        { label: "Volver", run: function() {} },
        { label: "Reintentar", run: function() { Store.play(game) } },
        steam ? { label: "Propiedades y Proton, en Steam",
            run: function() { Store.openInSteam("steam://gameproperties/" + game.appId) } }
          : { label: "Ver el registro", run: function() { Store.runAndQuit(["xdg-open", Store.logPath]) } }
      ]
    })
  }

  function storesMenu() {
    menu.open("Tiendas", function() {
      return Object.keys(Store.storeNames).map(function(id) {
        return { label: Store.storeNames[id], value: Store.sources[id] ? "Activada" : "Desactivada",
          keepOpen: true, run: function() { Store.toggleSource(id) } }
      })
    })
  }

  function confirm(question, label, command) {
    menu.open(question, function() {
      return [
        { label: "Cancelar", run: function() {} },
        { label: label, run: function() { Quickshell.execDetached(["uwsm-app", "--"].concat(command)) } }
      ]
    })
  }

  Rectangle { anchors.fill: parent; color: Theme.background }

  property real progress: section
  Behavior on progress { enabled: root.settled; NumberAnimation { duration: Theme.duration(280); easing.type: Easing.OutCubic } }

  HomeView {
    id: home
    width: parent.width
    height: parent.height
    shift: -root.progress * Theme.px(140)
    opacity: 1 - root.progress
    visible: opacity > 0 && !root.empty
    onPlayRequested: game => Store.play(game)
    onOptionsRequested: game => root.gameMenu(game)
  }

  readonly property var library: libraryLoader.item || home
  Timer { interval: 500; running: Store.ready; onTriggered: libraryLoader.active = true }
  Loader {
    id: libraryLoader
    width: parent.width
    height: parent.height
    active: false
    asynchronous: root.section === 0
    x: (1 - root.progress) * Theme.px(140)
    opacity: root.progress
    visible: opacity > 0 && !root.empty
    sourceComponent: LibraryView {
      onPlayRequested: game => Store.play(game)
      onOptionsRequested: game => root.gameMenu(game)
    }
  }

  Column {
    anchors.centerIn: parent
    visible: root.empty
    spacing: Theme.px(12)
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "No hay juegos instalados"; size: 32; font.bold: true }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: "Instala uno en Steam o Heroic, o activa su tienda en el menú"
      color: Theme.text
    }
  }

  Header {
    width: parent.width
    current: root.section
    backgroundOpacity: 0.72 + 0.28 * root.progress
    onPicked: index => root.section = index
  }
  Hints {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    hints: menu.opened ? [[["A"], "Elegir"], [["B"], "Cerrar"]]
      : root.empty ? [[["≡"], "Menú"], [["B"], "Salir"]]
      : root.view.hints
  }
  MenuDialog { id: menu; anchors.fill: parent; anchors.bottomMargin: Theme.px(40) }

  Launching { anchors.fill: parent }

  Rectangle {
    anchors.fill: parent
    color: Theme.background
    opacity: Store.exiting ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.duration(160); easing.type: Easing.OutCubic } }
    Label { anchors.centerIn: parent; text: "Volviendo al escritorio"; size: 24; font.bold: true }
  }

  // Hyprland doesn't count the pad as activity, and Omarchy's idle lock is off.
  Timer {
    id: idle
    interval: Math.max(1, Store.lockSeconds) * 1000
    running: Store.lockSeconds > 0 && Store.launching === null && !Store.tools && !Store.locked && !Store.exiting
    onTriggered: Store.lock()
  }

  property bool mouseInUse: false
  property point mouseAt: Qt.point(-1, -1)
  HoverHandler {
    id: mouse
    onPointChanged: {
      var at = point.position
      var first = root.mouseAt.x < 0
      var moved = Math.abs(at.x - root.mouseAt.x) + Math.abs(at.y - root.mouseAt.y)
      if (first) { root.mouseAt = at; return }
      if (moved < (root.mouseInUse ? 1 : 4)) return
      root.mouseAt = at
      root.mouseInUse = true
      mouseRest.restart()
      if (idle.running) idle.restart()
    }
  }
  Timer { id: mouseRest; interval: 3000; onTriggered: root.mouseInUse = false }
  MouseArea {
    anchors.fill: parent
    z: 100
    visible: !root.mouseInUse
    acceptedButtons: Qt.NoButton
    cursorShape: Qt.BlankCursor
  }
}
