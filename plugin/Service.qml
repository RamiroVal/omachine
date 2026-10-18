import QtQuick
import Quickshell
import Quickshell.Io

// Cerebro del modo consola: es dueno del daemon del mando y de la biblioteca
// de juegos instalados. Traduce los eventos del mando a llamadas sobre el
// overlay (que decide, segun su pantalla, que hacer con cada uno) y lanza los
// juegos con el runner correcto (steam / legendary / gogdl / sideload / nile).
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string pluginId: "rami.game-mode"
  readonly property string pluginDir: (manifest && manifest.__sourceDir) ? String(manifest.__sourceDir) : ""

  // ---------------------------------------------------------------- estado

  // Estado reflejado del daemon. El daemon es la fuente de verdad: solo se
  // fija desde sus lineas de estado, nunca optimistamente.
  property bool armed: false
  property bool connected: false
  property string deviceName: ""
  property string devicePath: ""

  // Biblioteca de juegos instalados (salida de omarchy-library) y ajustes.
  property var games: []
  property var sources: ({ steam: true, epic: true, gog: true, sideload: true, amazon: true })
  property var recents: ({})
  property var display: ({ windowMode: 0, resolution: 0, refresh: 0 })

  // ------------------------------------------------------------- daemon i/o

  Process {
    id: daemon
    stdinEnabled: true

    stdout: SplitParser {
      onRead: function(line) { root.handleLine(line) }
    }
    stderr: SplitParser {
      onRead: function(line) {
        var text = String(line || "").trim()
        if (text) console.warn("game-mode: " + text)
      }
    }

    onExited: {
      root.armed = false
      root.connected = false
      root.hideGameMode()
      // Deferred: `running` todavia es true dentro de su propio handler, y
      // startDaemon() lo trataria como "ya arriba".
      if (root.restartingForSetting) {
        root.restartingForSetting = false
        Qt.callLater(root.startDaemon)
      }
    }
  }

  readonly property string configuredDevice: root.settingValue("device")
  readonly property string configuredSummon: root.settingValue("summon") || "mode"

  function startDaemon() {
    if (root.pluginDir === "" || daemon.running) return
    var argv = [root.pluginDir + "/bin/omarchy-game-moded"]
    if (root.configuredSummon !== "") argv.push("--summon", root.configuredSummon)
    if (root.configuredDevice !== "") argv.push("--device", root.configuredDevice)
    daemon.command = argv
    daemon.running = true
  }

  // El daemon lee --device/--summon una sola vez al arrancar, asi que un
  // cambio de ajuste solo llega reiniciandolo.
  property bool restartingForSetting: false

  function restartForSetting() {
    if (!daemon.running) {
      startDaemon()
      return
    }
    root.restartingForSetting = true
    daemon.running = false
  }

  onConfiguredDeviceChanged: root.restartForSetting()
  onConfiguredSummonChanged: root.restartForSetting()

  // Los bar widgets reciben su entrada de shell.json como `settings`; los
  // services no, asi que se lee la misma entrada que leeria el bar widget.
  function settingValue(key) {
    var config = root.shell ? root.shell.shellConfig : null
    if (!config) return ""

    var layout = (config.bar && config.bar.layout) ? config.bar.layout : {}
    var sections = ["left", "center", "right"]
    for (var s = 0; s < sections.length; s++) {
      var entries = layout[sections[s]] || []
      for (var i = 0; i < entries.length; i++) {
        var found = root.entryValue(entries[i], key)
        if (found !== "") return found
      }
    }

    var plugins = Array.isArray(config.plugins) ? config.plugins : []
    for (var p = 0; p < plugins.length; p++) {
      var hit = root.entryValue(plugins[p], key)
      if (hit !== "") return hit
    }
    return ""
  }

  function entryValue(entry, key) {
    if (!entry || !entry.id) return ""
    if (String(entry.id).split("#")[0] !== root.pluginId) return ""
    return (key in entry) ? String(entry[key]) : ""
  }

  // Persiste ajustes del daemon (device, summon) en la entrada de la barra,
  // de forma que settingValue los vuelva a encontrar tras un reinicio.
  function persistDaemonSettings(overrides) {
    if (!root.shell || typeof root.shell.updateEntryInline !== "function") return
    var device = (overrides && "device" in overrides) ? overrides.device : root.configuredDevice
    var summon = (overrides && "summon" in overrides) ? overrides.summon : root.configuredSummon
    root.shell.updateEntryInline(root.pluginId, {
      id: root.pluginId,
      device: device,
      summon: summon,
    })
  }

  function send(command) {
    if (!daemon.running) return
    daemon.write(command + "\n")
  }

  function arm() { send("arm") }
  function disarm() { send("disarm") }

  // --------------------------------------------------------------- overlay

  function gameModeItem() {
    if (!root.shell || !root.shell.panelLoaders) return null
    var loader = root.shell.panelLoaders[root.pluginId]
    return (loader && loader.item) ? loader.item : null
  }

  function showGameMode() {
    if (!root.shell) return
    if (!root.armed) root.arm()
    root.scanLibrary()
    root.shell.summon(root.pluginId, "{}")
  }

  function hideGameMode() {
    if (!root.shell) return
    if (root.armed) root.disarm()
    if (typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
  }

  function toggleGameMode() {
    var item = root.gameModeItem()
    if (item && item.opened) root.hideGameMode()
    else root.showGameMode()
  }

  // ------------------------------------------------------------ lanzamiento

  function launchGame(game) {
    if (!game || !Array.isArray(game.launch) || game.launch.length === 0) return
    root.touchRecent(game.id)
    var argv = []
    if (Array.isArray(game.env) && game.env.length > 0) {
      argv.push("env")
      for (var e = 0; e < game.env.length; e++) argv.push(String(game.env[e]))
    }
    for (var i = 0; i < game.launch.length; i++) argv.push(String(game.launch[i]))
    Quickshell.execDetached(argv)
    root.hideGameMode()
  }

  // ------------------------------------------------------------------ ui

  // Las acciones sobre el overlay son solo suyas: aqui se traduce el mando en
  // llamadas, y el overlay decide la semantica segun su pantalla activa.

  function overlayHandle(event, arg) {
    var mode = root.gameModeItem()
    if (!mode || !mode.opened) return
    mode.handleController(event, arg)
  }

  // ---------------------------------------------------------------- events

  function handleLine(line) {
    var text = String(line || "").trim()
    if (!text) return

    var event
    try {
      event = JSON.parse(text)
    } catch (error) {
      console.warn("game-mode: linea del daemon no parseable: " + text)
      return
    }

    switch (event.t) {
    case "status":
      root.armed = event.armed === true
      root.connected = event.connected === true
      root.deviceName = String(event.name || "")
      break

    case "device":
      root.connected = event.connected === true
      if (event.name) root.deviceName = String(event.name)
      root.devicePath = root.connected ? String(event.path || "") : ""
      if (!root.connected) root.hideGameMode()
      break

    // El boton de invocacion (PS / Xbox / Steam) abre o cierra el modo
    // consola. Abrirlo arma el mando; cerrarlo lo suelta.
    case "summon":
      root.toggleGameMode()
      break

    case "nav":
      root.overlayHandle("nav", event.d)
      break

    case "btn":
      if (event.pressed !== true) break
      root.overlayHandle("btn", event.name)
      break

    case "error":
      console.warn("game-mode: " + String(event.msg || ""))
      break
    }
  }

  // -------------------------------------------------------------- biblioteca

  Process {
    id: scanner
    property string collected: ""
    property string signature: ""

    stdout: SplitParser {
      onRead: function(line) { scanner.collected += line + "\n" }
    }
    onExited: function(code) {
      var raw = scanner.collected
      scanner.collected = ""
      if (code !== 0) return
      if (raw === scanner.signature) return

      var parsed
      try {
        parsed = JSON.parse(raw)
      } catch (error) {
        console.warn("game-mode: escaneo de biblioteca devolvio JSON invalido")
        return
      }
      if (!parsed || !Array.isArray(parsed.games)) return

      scanner.signature = raw
      root.games = parsed.games
      if (parsed.sources) root.sources = parsed.sources

      var mode = root.gameModeItem()
      if (mode && typeof mode.libraryUpdated === "function") mode.libraryUpdated()
    }
  }

  function scanLibrary() {
    if (scanner.running || root.pluginDir === "") return
    scanner.collected = ""
    scanner.command = [root.pluginDir + "/bin/omarchy-library"]
    scanner.running = true
  }

  Timer {
    id: rescanTimer
    interval: 30000
    repeat: true
    running: root.pluginDir !== ""
    onTriggered: root.scanLibrary()
  }

  // --------------------------------------------------------- config usuario

  Process {
    id: configLoader
    property string collected: ""

    stdout: SplitParser {
      onRead: function(line) { configLoader.collected += line + "\n" }
    }
    onExited: function(code) {
      var raw = configLoader.collected
      configLoader.collected = ""
      if (code !== 0) return
      try {
        var cfg = JSON.parse(raw)
        if (cfg && typeof cfg.sources === "object") root.sources = cfg.sources
        if (cfg && typeof cfg.recents === "object") root.recents = cfg.recents
        if (cfg && typeof cfg.display === "object") root.display = cfg.display
      } catch (error) {
        // config por defecto es suficiente
      }
    }
  }

  function loadUserConfig() {
    if (configLoader.running || root.pluginDir === "") return
    configLoader.collected = ""
    configLoader.command = [root.pluginDir + "/bin/omarchy-game-mode-config", "get"]
    configLoader.running = true
  }

  function persistUserConfig() {
    if (root.pluginDir === "") return
    var payload = JSON.stringify({ sources: root.sources, recents: root.recents, display: root.display })
    Quickshell.execDetached([
      root.pluginDir + "/bin/omarchy-game-mode-config", "set", payload,
    ])
  }

  function touchRecent(gameId) {
    if (!gameId) return
    var next = {}
    for (var k in root.recents) next[k] = root.recents[k]
    next[gameId] = Date.now() / 1000
    root.recents = next
    root.persistUserConfig()
  }

  // API de ajustes para el overlay ----------------------------------------

  // Fuentes de biblioteca visibles: actualiza memoria + disco y reescanea.
  function setSources(next) {
    root.sources = next
    root.persistUserConfig()
    root.scanLibrary()
  }

  // Ajustes de pantalla (windowMode/resolution/refresh como indices).
  function setDisplay(next) {
    root.display = next
    root.persistUserConfig()
  }

  // Boton de invocacion del mando (mode/select/start): persiste y reinicia
  // el daemon para que lo lea de nuevo.
  function setSummon(button) {
    if (!button) return
    root.persistDaemonSettings({ summon: button })
  }

  // Mando concreto (path): persiste y reinicia el daemon.
  function setDevice(path) {
    root.persistDaemonSettings({ device: path })
  }

  // Lista de mandos conectados, para el selector de "Mando". callback(list).
  Process {
    id: deviceLister
    property string collected: ""
    property var callback: null

    stdout: SplitParser {
      onRead: function(line) { deviceLister.collected += line + "\n" }
    }
    onExited: function(code) {
      var raw = deviceLister.collected
      deviceLister.collected = ""
      var result = []
      if (code === 0) {
        try {
          var parsed = JSON.parse(raw)
          if (Array.isArray(parsed)) result = parsed
        } catch (error) {
          // sin mandos listables
        }
      }
      if (deviceLister.callback) {
        var cb = deviceLister.callback
        deviceLister.callback = null
        cb(result)
      }
    }
  }

  function listDevices(callback) {
    if (deviceLister.running || root.pluginDir === "") {
      if (callback) callback([])
      return
    }
    deviceLister.callback = callback
    deviceLister.collected = ""
    deviceLister.command = [
      root.pluginDir + "/bin/omarchy-game-moded", "--list-devices", "--json",
    ]
    deviceLister.running = true
  }

  // El daemon arranca en cuanto existe el pluginDir (la shell lo inyecta una
  // paso despues de crear el objeto).
  onPluginDirChanged: {
    startDaemon()
    loadUserConfig()
    scanLibrary()
  }
}
