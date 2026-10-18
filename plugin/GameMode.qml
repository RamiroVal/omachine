import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// Modo consola de Omarchy: una biblioteca de juegos instalados a pantalla
// completa, navegable con mando al estilo Big Picture / SteamOS.
//
// Tres pantallas: la biblioteca (hero + rejilla de portadas + pestanas de
// fuente), el detalle de un juego y los ajustes. La logica de input es
// centralizada en este item: el service solo reenvia nav/btn y el overlay
// decide la semantica segun la pantalla activa.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // La shell inyecta aqui el singleton del service cuando este plugin junta
  // overlay y servicio. Solo es un fallback para un summon que le gane a la
  // inyeccion.
  property var service: null

  readonly property string pluginId: "rami.game-mode"
  property bool opened: false

  // ------------------------------------------------------------ state

  property int screen: 0            // 0 biblioteca, 1 detalle, 2 ajustes
  property int tabIndex: 0          // 0 Recientes ... 6 Ajustes
  property int focusIndex: 0
  property bool sortDesc: false

  property var detailGame: null

  property int settingsSection: 0   // 0 Pantalla, 1 Fuentes, 2 Energia, 3 Mando, 4 Acerca
  property int settingsRow: 0
  property bool settingsEntered: false

  property bool confirmOpen: false
  property int confirmAction: 0     // 0 nada, 1 bloquear, 2 suspender, 3 apagar, 4 reiniciar
  property var deviceChoices: []

  // ------------------------------------------------------------ service

  readonly property var liveService: root.service
    ? root.service
    : ((root.shell && typeof root.shell.serviceFor === "function")
       ? root.shell.serviceFor(root.pluginId) : null)

  readonly property var allGames: root.liveService && Array.isArray(root.liveService.games)
    ? root.liveService.games : []

  readonly property var recents: root.liveService && root.liveService.recents
    ? root.liveService.recents : ({})

  // ------------------------------------------------------------ appearance

  readonly property color surface: Color.menu.background
  readonly property color foreground: Color.menu.text
  readonly property color outline: Color.menu.border
  readonly property color scrim: Color.menu.scrim
  readonly property string fontFamily: Style.font.menuFamily

  readonly property color scrimFill: Qt.rgba(root.scrim.r, root.scrim.g, root.scrim.b,
                                             Math.max(root.scrim.a, 0.90))

  readonly property real viewport: Math.max(320, Math.min(panel.width, panel.height))

  readonly property int margin: Style.space(24)
  readonly property int heroWidth: Math.round(Util.clamp(viewport * 0.36, 320, 520))
  readonly property int coverWidth: Math.round(Util.clamp(viewport * 0.125, 118, 180))
  readonly property int coverHeight: Math.round(coverWidth * 1.5)
  readonly property int gridGap: Style.space(14)
  readonly property int gridColumns: Math.max(1, Math.floor(
    (panel.width - root.heroWidth - root.margin * 3) / (root.coverWidth + root.gridGap)))

  readonly property int bigTitleSize: Math.max(Style.font.heading, Math.round(viewport * 0.028))
  readonly property int titleSize: Math.max(Style.font.body, Math.round(viewport * 0.018))
  readonly property int labelSize: Math.max(Style.font.caption, Math.round(viewport * 0.014))

  // --------------------------------------------------------- helpers

  readonly property var tabLabels: ["Recientes", "Steam", "Epic", "GOG", "Sideload", "Amazon", "Ajustes"]
  readonly property var tabSources: [null, "steam", "epic", "gog", "sideload", "amazon", null]

  readonly property var windowModes: ["Ventana", "Borde", "Completa"]
  readonly property var resolutions: ["Automatica", "1920x1080", "2560x1440", "3840x2160"]
  readonly property var refreshRates: ["Automatico", "60", "120", "144"]
  readonly property var summonOptions: ["mode", "select", "start"]
  readonly property var summonLabels: ["PS / Steam", "Select / Back", "Start / Menu"]

  function coverUrl(path) {
    if (!path) return ""
    var p = String(path)
    if (p.indexOf("://") >= 0) return p
    return "file://" + p
  }

  function sourceCount(source) {
    var n = 0
    var all = root.allGames
    for (var i = 0; i < all.length; i++) if (all[i].source === source) n++
    return n
  }

  // -------------------------------------------------------- library list

  function computeVisible() {
    var all = root.allGames
    var list = []
    var i
    if (root.tabIndex === 0) {
      for (i = 0; i < all.length; i++) list.push(all[i])
    } else if (root.tabIndex === 6) {
      return []
    } else {
      var src = root.tabSources[root.tabIndex]
      for (i = 0; i < all.length; i++) if (all[i].source === src) list.push(all[i])
    }

    if (root.tabIndex === 0) {
      list.sort(function(a, b) {
        var ta = root.recents[a.id] ? root.recents[a.id] : 0
        var tb = root.recents[b.id] ? root.recents[b.id] : 0
        if (ta !== tb) return tb - ta
        return String(a.title).localeCompare(String(b.title))
      })
    } else {
      list.sort(function(a, b) { return String(a.title).localeCompare(String(b.title)) })
    }
    if (root.sortDesc) list.reverse()
    return list
  }

  property var visibleGames: root.computeVisible()

  function selectedGame() {
    return (root.focusIndex >= 0 && root.focusIndex < root.visibleGames.length)
      ? root.visibleGames[root.focusIndex] : null
  }

  // ------------------------------------------------------------- lifecycle

  function open(payloadJson) {
    root.screen = 0
    root.tabIndex = 0
    root.focusIndex = 0
    root.confirmOpen = false
    root.settingsEntered = false
    root.opened = true
    root.libraryUpdated()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    // Cerrar desde dentro no puede desarmar el mando: el grab es device-wide
    // y quedaria secuestrado aunque el overlay estuviera cerrado. Se sale por
    // el service, que suelta el grab y luego oculta el panel.
    if (root.liveService && typeof root.liveService.hideGameMode === "function") {
      root.liveService.hideGameMode()
      return
    }
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
    else root.close()
  }

  function libraryUpdated() {
    if (root.focusIndex >= root.visibleGames.length) {
      root.focusIndex = Math.max(0, root.visibleGames.length - 1)
    }
  }

  // ------------------------------------------------------------ navigation

  function moveFocus(direction) {
    if (root.confirmOpen) return
    if (root.screen === 0) {
      if (root.tabIndex === 6) return
      var n = root.visibleGames.length
      if (n === 0) return
      var cols = root.gridColumns
      if (direction === "right" && (root.focusIndex % cols) < cols - 1 && root.focusIndex + 1 < n) {
        root.focusIndex++
      } else if (direction === "left" && (root.focusIndex % cols) > 0) {
        root.focusIndex--
      } else if (direction === "down" && root.focusIndex + cols < n) {
        root.focusIndex += cols
      } else if (direction === "up" && root.focusIndex - cols >= 0) {
        root.focusIndex -= cols
      }
      return
    }
    if (root.screen === 2) {
      if (root.settingsEntered) {
        var rows = root.settingsRows().length
        if (direction === "down" && root.settingsRow < rows - 1) root.settingsRow++
        else if (direction === "up" && root.settingsRow > 0) root.settingsRow--
      } else {
        if (direction === "down" && root.settingsSection < 4) root.settingsSection++
        else if (direction === "up" && root.settingsSection > 0) root.settingsSection--
      }
    }
  }

  function changeTab(delta) {
    root.tabIndex = (root.tabIndex + delta + 7) % 7
    root.focusIndex = 0
  }

  // -------------------------------------------------------------- buttons

  function handleController(event, arg) {
    if (event === "nav") root.moveFocus(arg)
    else if (event === "btn") root.pressButton(arg)
  }

  function pressButton(name) {
    if (root.confirmOpen) {
      if (name === "south") root.runConfirm()
      else if (name === "east") root.confirmOpen = false
      return
    }
    switch (root.screen) {
    case 0: root.libraryButton(name); break
    case 1: root.detailButton(name); break
    case 2: root.settingsButton(name); break
    }
  }

  function libraryButton(name) {
    switch (name) {
    case "south":
      if (root.tabIndex === 6) root.openSettings()
      else root.launch()
      break
    case "north":
      if (root.tabIndex !== 6 && root.visibleGames.length > 0) root.openDetail()
      break
    case "west":
      break
    case "shoulder_l":
      root.changeTab(-1)
      break
    case "shoulder_r":
      root.changeTab(1)
      break
    case "trigger_l":
      break
    case "trigger_r":
      root.sortDesc = !root.sortDesc
      break
    case "start":
      root.openSettings()
      break
    case "east":
    case "select":
      root.back()
      break
    }
  }

  function detailButton(name) {
    switch (name) {
    case "south":
      root.launch()
      break
    case "east":
    case "north":
    case "select":
    case "start":
      root.back()
      break
    }
  }

  function settingsButton(name) {
    if (!root.settingsEntered) {
      switch (name) {
      case "south":
        root.settingsEntered = true
        root.settingsRow = 0
        break
      case "shoulder_l":
        root.settingsSection = (root.settingsSection + 4) % 5
        break
      case "shoulder_r":
        root.settingsSection = (root.settingsSection + 1) % 5
        break
      case "east":
      case "north":
      case "select":
      case "start":
        root.back()
        break
      }
      return
    }

    switch (name) {
    case "south": {
      var rows = root.settingsRows()
      if (root.settingsRow >= 0 && root.settingsRow < rows.length) {
        root.activateRow(rows[root.settingsRow])
      }
      break
    }
    case "east":
    case "north":
    case "select":
    case "start":
      root.settingsEntered = false
      root.settingsRow = 0
      break
    }
  }

  function back() {
    if (root.confirmOpen) {
      root.confirmOpen = false
      return
    }
    if (root.screen === 0) {
      root.dismiss()
      return
    }
    if (root.screen === 1) {
      root.screen = 0
      return
    }
    if (root.screen === 2) {
      if (root.settingsEntered) {
        root.settingsEntered = false
        root.settingsRow = 0
        return
      }
      root.screen = 0
    }
  }

  // ------------------------------------------------------------- actions

  function launch() {
    var game = root.selectedGame()
    if (!game) return
    if (root.liveService && typeof root.liveService.launchGame === "function") {
      root.liveService.launchGame(game)
    } else {
      root.dismiss()
    }
  }

  function openDetail() {
    root.detailGame = root.selectedGame()
    if (!root.detailGame) return
    root.screen = 1
  }

  function openSettings() {
    root.settingsSection = 0
    root.settingsRow = 0
    root.settingsEntered = false
    root.screen = 2
    if (root.liveService && typeof root.liveService.listDevices === "function") {
      root.liveService.listDevices(function(list) {
        root.deviceChoices = Array.isArray(list) ? list : []
      })
    }
  }

  function runConfirm() {
    var cmd = ""
    switch (root.confirmAction) {
    case 1: cmd = "loginctl lock-session"; break
    case 2: cmd = "systemctl suspend"; break
    case 3: cmd = "systemctl poweroff"; break
    case 4: cmd = "systemctl reboot"; break
    }
    root.confirmOpen = false
    if (cmd !== "") Quickshell.execDetached(["bash", "-lc", cmd])
    root.dismiss()
  }

  // ------------------------------------------------------------- settings

  function displayValue(key, options) {
    var idx = root.liveService && root.liveService.display ? root.liveService.display[key] : 0
    if (typeof idx !== "number" || idx < 0 || idx >= options.length) idx = 0
    return String(options[idx])
  }

  function sourceEnabled(id) {
    return root.liveService && root.liveService.sources ? root.liveService.sources[id] === true : true
  }

  function deviceLabel() {
    var path = root.liveService ? String(root.liveService.configuredDevice || "") : ""
    if (path === "") return "Automatico"
    for (var i = 0; i < root.deviceChoices.length; i++) {
      if (String(root.deviceChoices[i].path) === path) return String(root.deviceChoices[i].name)
    }
    return path
  }

  function summonLabel() {
    var cur = root.liveService ? String(root.liveService.configuredSummon || "mode") : "mode"
    var idx = root.summonOptions.indexOf(cur)
    if (idx < 0) idx = 0
    return String(root.summonLabels[idx])
  }

  function settingsRows() {
    switch (root.settingsSection) {
    case 0:
      return [
        { label: "Modo ventana", id: "windowMode", value: root.displayValue("windowMode", root.windowModes) },
        { label: "Resolucion", id: "resolution", value: root.displayValue("resolution", root.resolutions) },
        { label: "Refresco", id: "refresh", value: root.displayValue("refresh", root.refreshRates) },
      ]
    case 1:
      return [
        { label: "Steam", id: "steam", value: root.sourceEnabled("steam") ? "ON" : "OFF", on: root.sourceEnabled("steam") },
        { label: "Epic", id: "epic", value: root.sourceEnabled("epic") ? "ON" : "OFF", on: root.sourceEnabled("epic") },
        { label: "GOG", id: "gog", value: root.sourceEnabled("gog") ? "ON" : "OFF", on: root.sourceEnabled("gog") },
        { label: "Sideload", id: "sideload", value: root.sourceEnabled("sideload") ? "ON" : "OFF", on: root.sourceEnabled("sideload") },
        { label: "Amazon", id: "amazon", value: root.sourceEnabled("amazon") ? "ON" : "OFF", on: root.sourceEnabled("amazon") },
      ]
    case 2:
      return [
        { label: "Bloquear", id: "lock", value: ">" },
        { label: "Suspender", id: "suspend", value: ">" },
        { label: "Apagar", id: "shutdown", value: ">" },
        { label: "Reiniciar", id: "reboot", value: ">" },
      ]
    case 3:
      return [
        { label: "Dispositivo", id: "device", value: root.deviceLabel() },
        { label: "Boton invocacion", id: "summon", value: root.summonLabel() },
      ]
    case 4:
      return [
        { label: "Modo consola", id: "aboutPlugin", value: "0.2.0" },
        { label: "Legendary", id: "aboutLegendary", value: "v0.20.43" },
        { label: "GOGDL", id: "aboutGogdl", value: "incluido" },
        { label: "Steam", id: "aboutSteam", value: "1.0.0.87" },
        { label: "gamescope", id: "aboutGamescope", value: "no instalado" },
      ]
    }
    return []
  }

  function activateRow(row) {
    switch (row.id) {
    case "steam": case "epic": case "gog": case "sideload": case "amazon":
      root.toggleSource(row.id)
      break
    case "lock": root.confirmAction = 1; root.confirmOpen = true; break
    case "suspend": root.confirmAction = 2; root.confirmOpen = true; break
    case "shutdown": root.confirmAction = 3; root.confirmOpen = true; break
    case "reboot": root.confirmAction = 4; root.confirmOpen = true; break
    case "device": root.cycleDevice(); break
    case "summon": root.cycleSummon(); break
    case "windowMode": root.cycleDisplay("windowMode", root.windowModes.length); break
    case "resolution": root.cycleDisplay("resolution", root.resolutions.length); break
    case "refresh": root.cycleDisplay("refresh", root.refreshRates.length); break
    }
  }

  function toggleSource(id) {
    if (!root.liveService) return
    var next = {}
    for (var k in root.liveService.sources) next[k] = root.liveService.sources[k]
    next[id] = !(next[id] === true)
    root.liveService.setSources(next)
  }

  function cycleDisplay(key, count) {
    if (!root.liveService) return
    var next = {}
    for (var k in root.liveService.display) next[k] = root.liveService.display[k]
    next[key] = ((next[key] || 0) + 1) % count
    root.liveService.setDisplay(next)
  }

  function cycleDevice() {
    if (!root.liveService) return
    var paths = [""]
    for (var i = 0; i < root.deviceChoices.length; i++) paths.push(root.deviceChoices[i].path)
    var cur = String(root.liveService.configuredDevice || "")
    var idx = paths.indexOf(cur)
    var next = paths[(idx + 1) % paths.length]
    root.liveService.setDevice(next)
  }

  function cycleSummon() {
    if (!root.liveService) return
    var cur = String(root.liveService.configuredSummon || "mode")
    var idx = root.summonOptions.indexOf(cur)
    if (idx < 0) idx = 0
    root.liveService.setSummon(root.summonOptions[(idx + 1) % root.summonOptions.length])
  }

  // ------------------------------------------------------------- hints

  function hintsText() {
    if (root.confirmOpen) return "A Confirmar   B Cancelar"
    switch (root.screen) {
    case 0:
      return root.tabIndex === 6
        ? "A Entrar   B Cerrar"
        : "A Lanzar   Y Opciones   LB/RB Pestañas   RT Orden   Start Ajustes   B Cerrar"
    case 1: return "A Lanzar   B Volver"
    case 2:
      return root.settingsEntered ? "A Activar   B Volver" : "A Entrar   LB/RB Seccion   B Volver"
    }
    return ""
  }

  function settingsSectionLabel() {
    return ["Pantalla", "Fuentes", "Energia", "Mando", "Acerca de"][root.settingsSection]
  }

  // ------------------------------------------------------------------- ui

  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-game-mode"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    Item {
      id: content
      anchors.fill: parent
      opacity: root.opened ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

      Rectangle {
        anchors.fill: parent
        color: root.scrimFill
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          var handled = true
          switch (event.key) {
          case Qt.Key_Escape:
          case Qt.Key_Backspace:
            root.back()
            break
          case Qt.Key_Left: root.moveFocus("left"); break
          case Qt.Key_Right: root.moveFocus("right"); break
          case Qt.Key_Up: root.moveFocus("up"); break
          case Qt.Key_Down: root.moveFocus("down"); break
          case Qt.Key_Tab: root.changeTab(1); break
          case Qt.Key_Backtab: root.changeTab(-1); break
          case Qt.Key_Return:
          case Qt.Key_Enter:
          case Qt.Key_Space:
            root.pressButton("south")
            break
          case Qt.Key_Y:
            root.pressButton("north")
            break
          case Qt.Key_S:
            root.pressButton("start")
            break
          default:
            handled = false
          }
          event.accepted = handled
        }

        // ====================================================== header

        Column {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.leftMargin: root.margin
          anchors.topMargin: Style.space(36)
          spacing: Style.space(4)

          Text {
            text: "GAME MODE"
            color: Color.accent
            font.family: root.fontFamily
            font.pixelSize: Math.max(Style.font.displayLarge, Math.round(viewport * 0.042))
            font.bold: true
            font.letterSpacing: Style.space(5)
          }

          Text {
            text: root.screenLabel()
            color: root.foreground
            opacity: 0.6
            font.family: root.fontFamily
            font.pixelSize: root.titleSize
          }
        }

        Text {
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.rightMargin: root.margin
          anchors.topMargin: Style.space(40)
          color: root.foreground
          opacity: root.liveService && root.liveService.connected ? 0.9 : 0.5
          font.family: root.fontFamily
          font.pixelSize: root.labelSize
          text: root.liveService && root.liveService.connected
            ? "Mando: " + root.liveService.deviceName + "   ·   Start Ajustes"
            : "Sin mando   ·   Start Ajustes"
        }

        // ============================================== 0 · biblioteca

        Item {
          id: libraryScreen
          anchors.fill: parent
          visible: root.screen === 0 && !root.confirmOpen

          // ------------------------------ pestanas de fuente

          Row {
            id: tabStrip
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: root.heroWidth + root.margin * 2
            anchors.rightMargin: root.margin
            anchors.topMargin: Style.space(88)
            spacing: Style.space(8)

            Repeater {
              model: root.tabLabels

              delegate: Rectangle {
                id: tab
                required property int index
                required property string modelData

                readonly property bool active: root.tabIndex === tab.index
                readonly property bool last: tab.index === 6

                width: Math.min(148, tabStrip.width / 7)
                height: Style.space(40)
                radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                color: tab.active
                  ? (tab.last ? Color.urgent : Color.accent)
                  : Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.5)
                border.width: 1
                border.color: tab.active ? "transparent" : root.outline

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                  anchors.centerIn: parent
                  color: tab.active ? Color.menu.text : root.foreground
                  opacity: tab.active ? 1.0 : 0.7
                  font.family: root.fontFamily
                  font.pixelSize: root.labelSize
                  font.bold: tab.active
                  text: tab.index >= 1 && tab.index <= 5
                    ? tab.modelData + " (" + root.sourceCount(root.tabSources[tab.index]) + ")"
                    : tab.modelData
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.tabIndex = tab.index
                    root.focusIndex = 0
                  }
                }
              }
            }
          }

          // ------------------------------ panel hero (izquierda)

          Item {
            id: heroPanel
            anchors.left: parent.left
            anchors.top: tabStrip.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.margin
            anchors.bottomMargin: Style.space(64)
            width: root.heroWidth

            // Contenido cuando hay juego seleccionado.
            Column {
              anchors.fill: parent
              spacing: Style.space(12)
              visible: root.visibleGames.length > 0 && root.tabIndex !== 6

              Row {
                spacing: Style.space(8)
                Text {
                  text: root.sourceBadge(root.selectedGame())
                  color: Color.accent
                  font.family: root.fontFamily
                  font.pixelSize: root.labelSize
                  font.bold: true
                  font.letterSpacing: Style.space(2)
                }
                Text {
                  text: root.sizeLabel(root.selectedGame())
                  color: root.foreground
                  opacity: 0.6
                  font.family: root.fontFamily
                  font.pixelSize: root.labelSize
                }
              }

              Text {
                width: parent.width
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: root.bigTitleSize
                font.bold: true
                maximumLineCount: 2
                elide: Text.ElideRight
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                text: root.selectedGame() ? String(root.selectedGame().title) : ""
              }

              // Portada grande.
              Rectangle {
                width: parent.width
                height: Math.min(root.heroWidth * 1.4, heroPanel.height - Style.space(220))
                radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(12)
                color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.55)
                border.width: 1
                border.color: root.outline

                Image {
                  id: heroCover
                  anchors.fill: parent
                  anchors.margins: Style.space(6)
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  source: root.selectedGame() ? root.coverUrl(root.selectedGame().cover) : ""
                  sourceSize.width: parent.width
                  onStatusChanged: if (status === Image.Error) source = ""
                }

                Text {
                  anchors.centerIn: parent
                  visible: heroCover.source === ""
                  text: "󰊲"
                  color: root.foreground
                  opacity: 0.35
                  font.family: root.fontFamily
                  font.pixelSize: Math.round(heroPanel.width * 0.3)
                }
              }

              Text {
                width: parent.width
                color: root.foreground
                opacity: 0.6
                font.family: root.fontFamily
                font.pixelSize: root.labelSize
                elide: Text.ElideMiddle
                visible: root.selectedGame() && root.selectedGame().installPath
                text: root.selectedGame() ? String(root.selectedGame().installPath || "") : ""
              }

              // Botones.
              Row {
                spacing: Style.space(12)

                Rectangle {
                  width: Style.space(150)
                  height: Style.space(46)
                  radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                  color: Color.accent
                  border.width: 0

                  Text {
                    anchors.centerIn: parent
                    color: Color.menu.text
                    font.family: root.fontFamily
                    font.pixelSize: root.labelSize
                    font.bold: true
                    text: "Lanzar (A)"
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.launch()
                  }
                }

                Rectangle {
                  width: Style.space(150)
                  height: Style.space(46)
                  radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                  color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.7)
                  border.width: 1
                  border.color: root.outline

                  Text {
                    anchors.centerIn: parent
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: root.labelSize
                    text: "Opciones (Y)"
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openDetail()
                  }
                }
              }
            }

            // Estado vacio.
            Column {
              anchors.centerIn: parent
              spacing: Style.space(10)
              visible: root.tabIndex !== 6 && root.visibleGames.length === 0

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "󰊲"
                color: root.foreground
                opacity: 0.3
                font.family: root.fontFamily
                font.pixelSize: Math.round(root.heroWidth * 0.3)
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: root.bigTitleSize
                font.bold: true
                text: root.emptyTitle()
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.foreground
                opacity: 0.6
                font.family: root.fontFamily
                font.pixelSize: root.labelSize
                horizontalAlignment: Text.AlignHCenter
                text: root.emptySubtitle()
              }
            }

            // Pestaña Ajustes seleccionada: aviso.
            Column {
              anchors.centerIn: parent
              spacing: Style.space(10)
              visible: root.tabIndex === 6

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "󰤉"
                color: Color.urgent
                font.family: root.fontFamily
                font.pixelSize: Math.round(root.heroWidth * 0.24)
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: root.bigTitleSize
                font.bold: true
                text: "Ajustes"
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.foreground
                opacity: 0.6
                font.family: root.fontFamily
                font.pixelSize: root.labelSize
                text: "Pulsa A (o Start) para entrar"
              }
            }
          }

          // ------------------------------ rejilla de portadas (derecha)

          Item {
            id: gridHost
            anchors.left: heroPanel.right
            anchors.right: parent.right
            anchors.top: tabStrip.bottom
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.margin
            anchors.rightMargin: root.margin
            anchors.topMargin: root.gridGap
            anchors.bottomMargin: Style.space(64)

            clip: true

            Grid {
              anchors.centerIn: parent
              columns: root.gridColumns
              horizontalItemAlignment: Grid.AlignHCenter
              verticalItemAlignment: Grid.AlignVCenter
              spacing: root.gridGap

              Repeater {
                model: root.visibleGames

                delegate: Rectangle {
                  id: tile
                  required property int index
                  required property var modelData

                  readonly property bool focused: root.focusIndex === tile.index

                  width: root.coverWidth
                  height: root.coverHeight
                  radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                  color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b,
                                 tile.focused ? 0.9 : 0.6)
                  border.width: tile.focused ? 2 : 1
                  border.color: tile.focused ? Color.accent : root.outline

                  scale: tile.focused ? 1.07 : 1.0
                  z: tile.focused ? 2 : 1

                  Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                  Behavior on border.color { ColorAnimation { duration: 120 } }
                  Behavior on border.width { NumberAnimation { duration: 120 } }

                  Image {
                    id: tileCover
                    anchors.fill: parent
                    anchors.margins: Style.space(5)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    source: root.coverUrl(tile.modelData.cover)
                    sourceSize.width: root.coverWidth
                    onStatusChanged: if (status === Image.Error) source = ""
                  }

                  Text {
                    anchors.centerIn: parent
                    visible: tileCover.source === ""
                    text: "󰊲"
                    color: root.foreground
                    opacity: 0.35
                    font.family: root.fontFamily
                    font.pixelSize: Math.round(root.coverWidth * 0.35)
                  }

                  Text {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: Style.space(5)
                    color: tile.focused ? Color.accent : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: root.labelSize
                    font.bold: tile.focused
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    text: String(tile.modelData.title || "")
                  }

                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.focusIndex = tile.index
                    onClicked: {
                      root.focusIndex = tile.index
                      root.launch()
                    }
                  }
                }
              }
            }

            // Aviso de orden invertido.
            Text {
              anchors.top: parent.top
              anchors.right: parent.right
              anchors.topMargin: Style.space(4)
              visible: root.sortDesc
              color: Color.accent
              font.family: root.fontFamily
              font.pixelSize: root.labelSize
              text: "Orden: Z-A (RT)"
            }
          }
        }

        // ============================================== 1 · detalle

        Item {
          id: detailScreen
          anchors.fill: parent
          visible: root.screen === 1 && !root.confirmOpen

          Item {
            id: detailHost
            anchors.centerIn: parent
            width: Math.min(panel.width - root.margin * 4, 860)
            height: Math.min(panel.height - Style.space(140), 560)

            Rectangle {
              anchors.fill: parent
              radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(16)
              color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.92)
              border.width: 1
              border.color: root.outline
            }

            Row {
              anchors.fill: parent
              anchors.margins: Style.space(28)
              spacing: Style.space(28)

              Rectangle {
                width: Math.round(detailHost.height * 0.72)
                height: detailHost.height
                radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(10)
                color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.5)
                border.width: 1
                border.color: root.outline

                Image {
                  anchors.fill: parent
                  anchors.margins: Style.space(6)
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  source: root.detailGame ? root.coverUrl(root.detailGame.cover) : ""
                  sourceSize.width: parent.width
                  onStatusChanged: if (status === Image.Error) source = ""
                }
              }

              Column {
                width: parent.width - parent.children[0].width - parent.spacing
                height: parent.height
                spacing: Style.space(14)

                Text {
                  text: root.detailGame ? root.sourceBadge(root.detailGame) : ""
                  color: Color.accent
                  font.family: root.fontFamily
                  font.pixelSize: root.labelSize
                  font.bold: true
                  font.letterSpacing: Style.space(2)
                }

                Text {
                  width: parent.width
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: root.bigTitleSize
                  font.bold: true
                  wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                  text: root.detailGame ? String(root.detailGame.title) : ""
                }

                Text {
                  width: parent.width
                  color: root.foreground
                  opacity: 0.75
                  font.family: root.fontFamily
                  font.pixelSize: root.titleSize
                  text: root.detailGame ? "Tamano: " + root.sizeLabel(root.detailGame) : ""
                }

                Text {
                  width: parent.width
                  color: root.foreground
                  opacity: 0.55
                  font.family: root.fontFamily
                  font.pixelSize: root.labelSize
                  elide: Text.ElideMiddle
                  text: root.detailGame ? "Ruta: " + String(root.detailGame.installPath || "") : ""
                }

                Item { width: 1; height: Style.space(12) }

                Row {
                  spacing: Style.space(12)

                  Rectangle {
                    width: Style.space(160)
                    height: Style.space(50)
                    radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                    color: Color.accent
                    Text {
                      anchors.centerIn: parent
                      color: Color.menu.text
                      font.family: root.fontFamily
                      font.pixelSize: root.titleSize
                      font.bold: true
                      text: "Lanzar (A)"
                    }
                    MouseArea {
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.launch()
                    }
                  }

                  Rectangle {
                    width: Style.space(160)
                    height: Style.space(50)
                    radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                    color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.7)
                    border.width: 1
                    border.color: root.outline
                    Text {
                      anchors.centerIn: parent
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: root.titleSize
                      text: "Volver (B)"
                    }
                    MouseArea {
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.back()
                    }
                  }
                }
              }
            }
          }
        }

        // ============================================== 2 · ajustes

        Item {
          id: settingsScreen
          anchors.fill: parent
          visible: root.screen === 2 && !root.confirmOpen

          Item {
            id: settingsHost
            anchors.centerIn: parent
            width: Math.min(panel.width - root.margin * 4, 900)
            height: Math.min(panel.height - Style.space(120), 560)

            Rectangle {
              anchors.fill: parent
              radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(16)
              color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.92)
              border.width: 1
              border.color: root.outline
            }

            Text {
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.topMargin: Style.space(22)
              anchors.leftMargin: Style.space(28)
              color: Color.accent
              font.family: root.fontFamily
              font.pixelSize: root.bigTitleSize
              font.bold: true
              text: "AJUSTES"
            }

            // Lista de secciones (izquierda).
            Column {
              id: settingsList
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.left: parent.left
              anchors.topMargin: Style.space(76)
              anchors.bottomMargin: Style.space(24)
              anchors.leftMargin: Style.space(24)
              width: Style.space(210)
              spacing: Style.space(8)

              Repeater {
                model: ["Pantalla", "Fuentes", "Energia", "Mando", "Acerca de"]

                delegate: Rectangle {
                  required property int index
                  required property string modelData

                  readonly property bool active: root.settingsSection === index

                  width: settingsList.width
                  height: Style.space(48)
                  radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                  color: active
                    ? Color.menu.selectedBackground
                    : Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.4)
                  border.width: active ? 2 : 1
                  border.color: active ? Color.accent : root.outline

                  Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.space(14)
                    color: active ? Color.accent : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: root.titleSize
                    font.bold: active
                    text: modelData
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.settingsSection = index
                  }
                }
              }
            }

            // Panel de la seccion (derecha).
            Column {
              id: settingsPanel
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.left: settingsList.right
              anchors.right: parent.right
              anchors.topMargin: Style.space(76)
              anchors.bottomMargin: Style.space(24)
              anchors.leftMargin: Style.space(24)
              anchors.rightMargin: Style.space(24)
              spacing: Style.space(8)

              Text {
                color: root.foreground
                opacity: 0.7
                font.family: root.fontFamily
                font.pixelSize: root.labelSize
                text: root.settingsEntered ? root.settingsSectionLabel() + " — elige una opcion y pulsa A"
                                           : root.settingsSectionLabel() + " — pulsa A para entrar"
              }

              Repeater {
                model: root.settingsRows()

                delegate: Rectangle {
                  id: settingRow
                  required property int index
                  required property var modelData

                  readonly property bool focused: root.settingsEntered && root.settingsRow === index

                  width: settingsPanel.width
                  height: Style.space(50)
                  radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(8)
                  color: focused
                    ? Color.menu.selectedBackground
                    : Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0.4)
                  border.width: focused ? 2 : 1
                  border.color: focused ? Color.accent : root.outline

                  Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.space(14)
                    color: focused ? Color.accent : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: root.titleSize
                    font.bold: focused
                    text: String(settingRow.modelData.label)
                  }

                  Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: Style.space(14)
                    color: settingRow.modelData.on === true
                      ? Color.accent
                      : (settingRow.modelData.on === false ? root.foreground : root.foreground)
                    opacity: settingRow.modelData.on === false ? 0.5 : 0.9
                    font.family: root.fontFamily
                    font.pixelSize: root.titleSize
                    text: String(settingRow.modelData.value || "")
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      root.settingsEntered = true
                      root.settingsRow = index
                      root.activateRow(settingRow.modelData)
                    }
                  }
                }
              }
            }
          }
        }

        // ============================================== confirmacion

        Item {
          id: confirmScrim
          anchors.fill: parent
          visible: root.confirmOpen
          z: 10

          Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.62)
          }

          Rectangle {
            anchors.centerIn: parent
            width: Math.min(panel.width * 0.6, 520)
            height: 210
            radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(16)
            color: root.surface
            border.width: 1
            border.color: Color.urgent

            Column {
              anchors.centerIn: parent
              spacing: Style.space(16)

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Color.urgent
                font.family: root.fontFamily
                font.pixelSize: root.bigTitleSize
                font.bold: true
                text: root.confirmTitle()
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.foreground
                opacity: 0.7
                font.family: root.fontFamily
                font.pixelSize: root.titleSize
                text: root.confirmSubtitle()
              }
            }
          }
        }

        // ============================================== footer

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(24)
          color: root.foreground
          opacity: 0.85
          font.family: root.fontFamily
          font.pixelSize: root.labelSize
          text: root.hintsText()
        }
      }
    }
  }

  // -------------------------------------------------------- helpers ui

  function screenLabel() {
    switch (root.screen) {
    case 0: return "Biblioteca · " + root.tabLabels[root.tabIndex]
    case 1: return "Detalle del juego"
    case 2: return "Ajustes"
    }
    return ""
  }

  // Util para depurar desde la CLI: devuelve el estado interno como JSON.
  function debugState() {
    var selected = root.selectedGame()
    return JSON.stringify({
      opened: root.opened,
      screen: root.screen,
      tabIndex: root.tabIndex,
      focusIndex: root.focusIndex,
      sortDesc: root.sortDesc,
      games: root.allGames.length,
      visible: root.visibleGames.length,
      selected: selected ? selected.title : "",
      settingsSection: root.settingsSection,
      settingsRow: root.settingsRow,
      settingsEntered: root.settingsEntered,
      confirmOpen: root.confirmOpen,
      connected: root.liveService ? root.liveService.connected : false,
      armed: root.liveService ? root.liveService.armed : false,
      device: root.liveService ? root.liveService.deviceName : "",
    })
  }

  function sourceBadge(game) {
    if (!game) return ""
    switch (game.source) {
    case "steam": return "STEAM"
    case "epic": return "EPIC"
    case "gog": return "GOG"
    case "sideload": return "SIDELOAD"
    case "amazon": return "AMAZON"
    }
    return String(game.source || "").toUpperCase()
  }

  function sizeLabel(game) {
    if (!game) return ""
    var gb = game.sizeGb
    if (typeof gb !== "number" || gb <= 0) return ""
    if (gb >= 100) return Math.round(gb) + " GB"
    if (gb >= 1) return gb.toFixed(1) + " GB"
    return Math.round(gb * 1024) + " MB"
  }

  function emptyTitle() {
    if (root.tabIndex === 0) return "No hay juegos instalados"
    var src = root.tabSources[root.tabIndex]
    if (src && root.liveService && root.liveService.sources
        && root.liveService.sources[src] === false) {
      return "Fuente desactivada"
    }
    return "Sin juegos"
  }

  function emptySubtitle() {
    if (root.tabIndex === 0) {
      return "Instala juegos con Steam o Heroic y apareceran aqui"
    }
    if (root.tabIndex === 6) return ""
    var src = root.tabSources[root.tabIndex]
    if (src && root.liveService && root.liveService.sources
        && root.liveService.sources[src] === false) {
      return "Activala en Ajustes > Fuentes para escanearla"
    }
    return "No hay juegos de " + root.tabLabels[root.tabIndex] + " instalados"
  }

  function confirmTitle() {
    switch (root.confirmAction) {
    case 1: return "¿Bloquear la sesion?"
    case 2: return "¿Suspender el equipo?"
    case 3: return "¿Apagar el equipo?"
    case 4: return "¿Reiniciar el equipo?"
    }
    return "¿Confirmar?"
  }

  function confirmSubtitle() {
    if (root.confirmAction === 1) return "La pantalla se bloqueara"
    return "A Confirmar · B Cancelar"
  }
}
