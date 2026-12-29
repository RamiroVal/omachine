import QtQuick
import Quickshell

FocusScope {
  id: root

  property int section: 0
  property int before: 0
  property int lastSection: 0
  readonly property var sections: [I18n.t("section.home"), I18n.t("section.installed")]
    .concat(Store.hasAvailable ? [I18n.t("section.library")] : [])
    .concat(Store.hasAvailable && Store.queue.length > 0 ? [I18n.t("section.downloads")] : [])
  onSectionsChanged: if (section >= sections.length) section = sections.length - 1
  onSectionChanged: {
    before = lastSection
    lastSection = section
    if (settled) { Sounds.play("section"); slide.restart() }
    if (section === 1) installedLoader.active = true
    if (section === 2) libraryLoader.active = true
    if (section === 3) downloadsLoader.active = true
    Store.section = section
  }
  property real arrival: 1
  NumberAnimation { id: slide; target: root; property: "arrival"; from: 0; to: 1; duration: Theme.duration(280); easing.type: Easing.OutCubic }
  function presence(index) { return index === section ? arrival : index === before ? 1 - arrival : 0 }
  function offset(index) {
    var side = section > before ? 1 : -1
    return Theme.px(140) * side * (index === section ? 1 - arrival : -arrival)
  }
  property bool settled: false
  function settle() {
    if (settled || !Store.ready) return
    section = Math.min(Store.section, sections.length - 1)
    Qt.callLater(function() {
      settled = true
      if (Store.returned) Store.tell(Store.returned[2], Quickshell.env("OMACHINE_PROBLEM") || "")
    })
  }
  Component.onCompleted: settle()
  Connections { target: Store; function onReadyChanged() { root.settle() } }
  readonly property var view: section === 0 ? home : section === 1 ? installedLoader.item || home
    : section === 2 ? libraryLoader.item || home : downloadsLoader.item || home
  readonly property bool empty: Store.ready && (section >= 2 ? Store.everything : Store.games).length === 0

  focus: true
  onWidthChanged: rescale()
  onHeightChanged: rescale()
  function rescale() { if (width > 0 && height > 0) Theme.unit = Math.min(height / 720, width / 1100) }

  signal introSkipped()

  function openTools() { Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "tools"]) }

  function input(action) {
    var opened = menu.opened, entry = menu.index, section = root.section, game = view.game, exiting = Store.exiting
    var typing = view.searching === true && !opened, searched = view.query || "", arranging = view.arranging === true && !opened
    act(action)
    if (typing || arranging) return
    if (menu.opened !== opened) { if (action !== "accept" || menu.opened) Sounds.play(menu.opened ? "open" : "back") }
    else if (menu.index !== entry && action !== "accept") Sounds.play("move")
    else if (view.game !== game && root.section === section) Sounds.play("move")
    else if (action === "search" && view.searching) Sounds.play("open")
    else if (action === "back" && searched) Sounds.play("back")
    else if (action === "back" && !exiting && (Store.leaving || Store.exiting)) Sounds.play("back")
  }

  function act(action) {
    if (action.startsWith("+")) return
    if (Store.exiting) { Store.hurry(); return }
    if (Store.leaving || Store.locked || Store.tools) return
    mouseInUse = false
    if (idle.running) idle.restart()
    if (action === "close") { Store.leave(); return }
    if (Store.introducing) { introSkipped(); return }
    if (Store.launching) { if (action === "back") Store.quit(); return }
    if (action === "tools") { menu.opened = false; openTools(); return }
    if (menu.opened) { menu.input(action); return }
    if (view.searching || view.arranging) { view.input(action); return }
    if (action === "menu") mainMenu()
    else if (action === "prevTab" || action === "nextTab") section = (section + (action === "nextTab" ? 1 : sections.length - 1)) % sections.length
    else if (action === "back" && view.query) view.clearSearch()
    else if (action === "back") { if (section > 0) section = 0; else Store.leave() }
    else if (empty) return
    else if (section === 3) { if (action === "options") downloadMenu(view.download); else view.input(action) }
    else if (action === "accept") { if (view.game) activate(view.game); else section = 1 }
    else if (action === "options") { if (view.game) gameMenu(view.game) }
    else if (action === "discard") { if (section > 0) filterMenu() }
    else if (action === "search") { if (section > 0) view.search() }
    else view.input(action)
  }

  readonly property var keys: ({
    [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
    [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept", [Qt.Key_Space]: "accept",
    [Qt.Key_Escape]: "back", [Qt.Key_Backspace]: "back", [Qt.Key_X]: "options", [Qt.Key_F]: "discard", [Qt.Key_Slash]: "search", [Qt.Key_M]: "menu",
    [Qt.Key_Tab]: "nextTab", [Qt.Key_Backtab]: "prevTab",
    [Qt.Key_PageUp]: "prevLetter", [Qt.Key_PageDown]: "nextLetter"
  })
  Keys.onPressed: function(event) {
    var action = keys[event.key]
    var typing = view.searching === true && !menu.opened
    if (typing && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) action = "done"
      else if (event.key === Qt.Key_Backspace) action = "erase"
      else if (event.text >= " " && event.key !== Qt.Key_Delete && event.key !== Qt.Key_Escape) action = "type:" + event.text
    }
    if (!action) return
    event.accepted = true
    if (typing && event.isAutoRepeat && action === "erase") { input(action); return }
    if (!event.isAutoRepeat || ["left", "right", "up", "down"].indexOf(action) >= 0) input(action)
  }

  function gameMenu(game) {
    menu.open(game.title, function() {
      var entries = game.installed ? [{ icon: "play", label: I18n.t("game.play"), run: function() { Store.play(game) } }] : []
      if (Store.progressOf(game)) entries.push({ icon: "download", label: I18n.t("download.manage"),
        run: function() { section = 3 } })
      else if (!game.installed && Store.folder) entries.push({ icon: "download", label: I18n.t("game.install"), more: true, keepOpen: true, run: function() { storageMenu(game) } })
      if (game.source === "steam") {
        if (canChangeTool(game)) entries.push({ icon: "tune", label: I18n.t("compat.title"), value: Store.versionText(game), more: true, keepOpen: true,
          run: function() { compatMenu(game) } })
        if (game.installed) entries.push({ icon: "cog", label: I18n.t("game.properties"),
          run: function() { Store.openInSteam("steam://gameproperties/" + game.appId) } })
        entries.push({ icon: "steam", label: I18n.t("game.viewInSteam"),
          run: function() { Store.openInSteam("steam://nav/games/details/" + game.appId) } })
      }
      if (game.installPath && game.source !== "sideload")
        entries.push({ icon: "folder", label: I18n.t("game.folder"), run: function() { Store.runAndQuit(["xdg-open", game.installPath]) } })
      if (Store.managesSteam && game.source === "steam" && game.installed && !Store.isRemoving(game) && !Store.isChanging(game))
        entries.push({ icon: "remove", label: I18n.t("uninstall.action"), keepOpen: true, run: function() { uninstallMenu(game) } })
      entries.push({ icon: Store.isHidden(game) ? "show" : "hidden", label: I18n.t(Store.isHidden(game) ? "game.unhide" : "game.hide"), run: function() { Store.toggleHidden(game) } })
      return entries
    })
  }

  function toolsFor(game) {
    return [{ name: "", title: I18n.t("compat.automatic") }]
      .concat(Store.runsNative(game) ? [{ name: "native", title: I18n.t("compat.native") }] : [])
      .concat(Store.runsOnWindows(game) ? Store.versions : [])
  }
  function canChangeTool(game) {
    return Store.managesSteam && game.source === "steam" && game.installed && !Store.isRemoving(game) && !Store.isChanging(game) && toolsFor(game).length > 1
  }
  function compatMenu(game) {
    var tools = toolsFor(game)
    menu.open(() => I18n.t("compat.title"), function() {
      return tools.map(function(tool) {
        var replaces = Store.replacesFiles(game, tool.name)
        return { label: tool.title, value: tool.name === game.tool ? "✓" : "", keepOpen: replaces, run: function() {
          if (replaces) replaceMenu(game, tool)
          else Store.changeTool(game, tool.name)
        } }
      })
    }, game.title)
    menu.index = Math.max(0, tools.findIndex(function(tool) { return tool.name === game.tool }))
  }
  function replaceMenu(game, tool) {
    menu.open(() => I18n.t("compat.question", tool.title), function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t("compat.change"), run: function() { Store.changeTool(game, tool.name) } }
      ]
    }, I18n.t("compat.warning"))
  }

  function uninstallMenu(game) {
    menu.open(() => I18n.t("uninstall.question", game.title), function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t("uninstall.action"), run: function() { Store.uninstall(game) } }
      ]
    }, I18n.t("uninstall.warning", Store.sizeText(game) || "0 MB"))
  }

  function activate(game) {
    if (game.installed) Store.play(game)
    else if (Store.folder && !Store.progressOf(game)) { storageMenu(game); Sounds.play("open") }
  }

  // With a game, choosing a disk installs it there, and each one shows how it would be left.
  function storageMenu(game) {
    menu.open(() => game ? I18n.t("install.title", game.title) : I18n.t("menu.storage"), function() {
      return Store.folders.map(function(folder) {
        var size = game ? game.sizeGb : 0, left = folder.freeGb - size
        var note = !size ? I18n.t("disk.used", Store.gigabytes(folder.usedGb) || "0 GB", Store.gigabytes(folder.totalGb))
          : left > 0 ? I18n.t("disk.left", Store.gigabytes(left)) : I18n.t("disk.missing", Store.gigabytes(-left) || "1 MB")
        return { label: Store.folderName(folder) + (folder === Store.folder && Store.folders.length > 1 ? "  ✓" : ""),
          value: I18n.t("disk.free", Store.gigabytes(folder.freeGb) || "0 GB"), note: note,
          meter: { used: Store.usedShare(folder), added: size / ((folder.usedGb + folder.freeGb) || 1), full: size > 0 ? left <= 0 : folder.freeGb < 10 },
          keepOpen: !game || left <= 0, run: function() {
            if (game && left <= 0) return
            Store.chooseFolder(folder.path)
            if (game) Store.install(game)
          } }
      })
    })
    menu.index = Math.max(0, Store.folders.indexOf(Store.folder))
  }

  function filterMenu() {
    menu.open(() => I18n.t("hint.filter"), function() {
      var all = section === 1 ? Store.shownGames : Store.shownEverything, shown = Store.shownStores(all), stores = Store.storesOf(all)
      var hiddenCount = (section === 1 ? Store.games : Store.everything).filter(Store.isHidden).length
      return [
        { icon: "search", label: I18n.t("search.title"), value: view.query ? "“" + view.query.trim() + "”" : "", run: function() { view.search() } },
        { icon: "sort", label: I18n.t("order.title"), value: I18n.t(Store.orders[Store.order].label), more: true, keepOpen: true, run: orderMenu }
      ].concat(stores.length < 2 ? [] : stores.map(function(id) {
        return { label: Store.storeNames[id], value: String(all.filter(function(game) { return game.source === id }).length),
          on: shown.indexOf(id) >= 0, keepOpen: true, run: function() { Store.toggleShown(id, all) } }
      })).concat(hiddenCount === 0 ? [] : [
        { icon: "hidden", label: I18n.t("filter.hidden"), value: String(hiddenCount), on: Store.showHidden, keepOpen: true,
          run: function() { Store.showHidden = !Store.showHidden } }
      ])
    })
  }

  function orderMenu() {
    var ids = Object.keys(Store.orders)
    menu.open(() => I18n.t("order.title"), function() {
      return ids.map(function(id) {
        return { label: I18n.t(Store.orders[id].label), value: id === Store.order ? "✓" : "", run: function() { Store.setOrder(id) } }
      })
    })
    menu.index = ids.indexOf(Store.order)
  }

  function downloadMenu(download) {
    if (!download || download.state === "starting") return
    var line = Store.inLine(), at = line.findIndex(function(other) { return other.id === download.id })
    menu.open(download.game.title, function() {
      var entries = []
      if (at > 0) entries.push({ icon: "first", label: I18n.t("download.first"), run: function() { Store.downloadFirst(download) } })
      if (at >= 0 && line.length > 1) entries.push({ icon: "order", label: I18n.t("download.move"), run: function() { view.arrange() } })
      if (!download.update) entries.push({ icon: "remove", label: I18n.t("download.remove"), keepOpen: true, run: function() { removeMenu(download) } })
      entries.push({ icon: "steam", label: I18n.t("download.steam"), run: function() { Store.openInSteam("steam://open/downloads") } })
      return entries
    })
  }

  function removeMenu(download) {
    menu.open(() => I18n.t("download.removeQuestion", download.game.title), function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t("download.remove"), run: function() { Store.removeDownload(download) } }
      ]
    })
  }

  function mainMenu() {
    I18n.findAvailable()
    menu.open(() => I18n.t("menu.title"), function() {
      return [
        { icon: "tools", label: I18n.t("menu.tools"), value: "Super + S", run: openTools },
        { icon: "store", label: I18n.t("menu.stores"), more: true, keepOpen: true, run: storesMenu },
      ].concat(Store.folder ? [
        { icon: "disk", label: I18n.t("menu.storage"), more: true, keepOpen: true, run: function() { storageMenu(null) } }
      ] : []).concat(Store.sources.steam ? [
        { icon: "experiment", label: I18n.t("menu.manager"), value: I18n.t("manager.experimental"), on: Store.steamManager, keepOpen: true,
          run: function() { if (Store.steamManager) Store.setSteamManager(false); else managerMenu() } }
      ] : []).concat([
        { icon: "language", label: I18n.t("menu.language"), value: I18n.chosenName, more: true, keepOpen: true, run: languageMenu },
        { icon: "close", label: I18n.t("menu.closeStores"), on: Store.closeStores, keepOpen: true,
          run: Store.toggleCloseStores },
        { icon: "sound", label: I18n.t("menu.sounds"), on: Store.sounds, keepOpen: true, run: Store.toggleSounds },
        { icon: "image", label: I18n.t("menu.art"), on: Store.downloadArt, keepOpen: true, run: Store.toggleArt },
        { icon: "lock", label: I18n.t("menu.lock"), run: Store.lock },
        { icon: "suspend", label: I18n.t("menu.suspend"), run: function() { Quickshell.execDetached(["systemctl", "suspend"]) } },
        { icon: "restart", label: I18n.t("menu.restart"), keepOpen: true,
          run: function() { confirm("menu.restartQuestion", "menu.restart", ["omarchy-system", "reboot"]) } },
        { icon: "power", label: I18n.t("menu.shutdown"), keepOpen: true,
          run: function() { confirm("menu.shutdownQuestion", "menu.shutdown", ["omarchy-system", "shutdown"]) } },
        { icon: "desktop", label: I18n.t("menu.desktop"), run: function() { Store.leave() } }
      ])
    })
  }

  Connections {
    target: Store
    function onTroubled(game, problem) { root.troubleMenu(game, problem) }
    function onInstallFailed(game) { root.steamFailed("install.failed", game, "steam://install/") }
    function onUninstallFailed(game) { root.steamFailed("uninstall.failed", game, "steam://nav/games/details/") }
    function onChangeFailed(game) { root.steamFailed("compat.failed", game, "steam://gameproperties/") }
    function onLockFailed() {
      Sounds.play("problem")
      menu.open(() => I18n.t("trouble.lock"), function() {
        return [
          { label: I18n.t("common.back"), run: function() {} },
          { label: I18n.t("trouble.retry"), run: Store.lock }
        ]
      })
    }
  }

  function steamFailed(message, game, address) {
    if (menu.opened || Store.exiting) return
    Sounds.play("problem")
    menu.open(() => I18n.t(message, game.title), function() {
      return [
        { label: I18n.t("common.back"), run: function() {} },
        { label: I18n.t("game.viewInSteam"), run: function() { Store.openInSteam(address + game.appId) } }
      ]
    })
  }

  function troubleMenu(game, problem) {
    var steam = game.source === "steam"
    Sounds.play("problem")
    menu.open(() => I18n.t(problem === "failed" ? "trouble.failed" : "trouble.closed", game.title), function() {
      return [
        { label: I18n.t("common.back"), run: function() {} },
        { label: I18n.t("trouble.retry"), run: function() { Store.play(game) } },
        steam && canChangeTool(game) ? { label: I18n.t("compat.title"), keepOpen: true, run: function() { compatMenu(game) } }
          : steam ? { label: I18n.t("game.properties"),
            run: function() { Store.openInSteam("steam://gameproperties/" + game.appId) } }
          : { label: I18n.t("trouble.log"), run: function() { Store.runAndQuit(["xdg-open", Store.logPath]) } }
      ]
    })
  }

  function managerMenu() {
    menu.open(() => I18n.t("manager.question"), function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t("manager.enable"), run: function() { Store.setSteamManager(true) } }
      ]
    }, I18n.t("manager.warning"))
  }

  function storesMenu() {
    menu.open(() => I18n.t("menu.stores"), function() {
      return Object.keys(Store.storeNames).map(function(id) {
        return { label: Store.storeNames[id], on: Store.sources[id],
          keepOpen: true, run: function() { Store.toggleSource(id) } }
      })
    })
  }

  function languageMenu() {
    menu.open(() => I18n.t("menu.language"), function() {
      return I18n.choices().map(function(choice) {
        return { label: choice.name, value: choice.code === I18n.chosen ? "✓" : "",
          keepOpen: true, run: function() { Store.setLanguage(choice.code) } }
      })
    })
  }

  function confirm(question, label, command) {
    menu.open(() => I18n.t(question), function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t(label), run: function() { Quickshell.execDetached(["uwsm-app", "--"].concat(command)) } }
      ]
    })
  }

  Rectangle { anchors.fill: parent; color: Theme.background }

  HomeView {
    id: home
    width: parent.width
    height: parent.height
    shift: root.offset(0)
    opacity: root.presence(0)
    visible: opacity > 0 && !root.empty
    onAllRequested: root.section = 1
    onPlayRequested: game => root.activate(game)
    onOptionsRequested: game => root.gameMenu(game)
  }

  Timer { interval: 500; running: Store.ready; onTriggered: installedLoader.active = true }
  Loader {
    id: installedLoader
    width: parent.width
    height: parent.height
    active: false
    asynchronous: root.section === 0
    x: root.offset(1)
    opacity: root.presence(1)
    visible: opacity > 0 && !root.empty
    sourceComponent: LibraryView {
      all: Store.shownGames
      onFilterRequested: root.filterMenu()
      onPlayRequested: game => root.activate(game)
      onOptionsRequested: game => root.gameMenu(game)
    }
  }
  Loader {
    id: libraryLoader
    width: parent.width
    height: parent.height
    active: false
    x: root.offset(2)
    opacity: root.presence(2)
    visible: opacity > 0 && !root.empty
    sourceComponent: LibraryView {
      all: Store.shownEverything
      onFilterRequested: root.filterMenu()
      countKey: "library.total"
      onPlayRequested: game => root.activate(game)
      onOptionsRequested: game => root.gameMenu(game)
    }
  }

  Loader {
    id: downloadsLoader
    width: parent.width
    height: parent.height
    active: false
    x: root.offset(3)
    opacity: root.presence(3)
    visible: opacity > 0 && !root.empty
    sourceComponent: DownloadsView { onOptionsRequested: download => root.downloadMenu(download) }
  }

  Column {
    anchors.centerIn: parent
    visible: root.empty
    spacing: Theme.px(12)
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t("library.empty"); size: 32; font.bold: true }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: I18n.t("library.emptyHelp")
      color: Theme.text
    }
  }

  Header {
    width: parent.width
    current: root.section
    sections: root.sections
    backgroundOpacity: 1 - 0.28 * root.presence(0)
    onStorageRequested: root.storageMenu(null)
    onPicked: index => root.section = index
  }
  Hints {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    hints: menu.opened ? [[["A"], I18n.t("common.choose")], [["B"], I18n.t("common.close")]]
      : root.empty ? [[["LB", "RB"], I18n.t("hint.section")], [["Menu"], I18n.t("menu.title")], [["B"], I18n.t(root.section > 0 ? "common.back" : "common.exit")]]
      : root.view.hints
  }
  MenuDialog { id: menu; anchors.fill: parent; anchors.bottomMargin: Theme.px(40) }

  Launching { anchors.fill: parent }

  Rectangle {
    anchors.fill: parent
    color: Theme.background
    opacity: Store.exiting && !Theme.animated ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.duration(160); easing.type: Easing.OutCubic } }
    Label { anchors.centerIn: parent; text: I18n.t("launcher.leaving"); size: 24; font.bold: true }
  }

  // Hyprland doesn't count the pad as activity, and Omarchy's idle lock is off.
  Timer {
    id: idle
    interval: Math.max(1, IdleLock.seconds) * 1000
    running: IdleLock.seconds > 0 && Store.launching === null && !Store.tools && !Store.locked && !Store.exiting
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
