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
      if (Store.returned) Store.tell(Store.returned[2], Quickshell.env("OMACHINE_PROBLEM") || "")
    })
  }
  Component.onCompleted: settle()
  Connections { target: Store; function onReadyChanged() { root.settle() } }
  readonly property var view: section === 0 ? home : library
  readonly property bool empty: Store.ready && Store.games.length === 0

  focus: true
  onWidthChanged: Theme.fit(width, height)
  onHeightChanged: Theme.fit(width, height)

  property alias dialog: menu
  property alias announcement: news
  signal introSkipped()

  function openTools() { Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "tools"]) }

  function input(action) {
    if (resting) { if (!action.startsWith("+")) wake(); return }
    var opened = menu.opened, entry = menu.index, section = root.section, game = view.game, exiting = Store.exiting
    act(action)
    if (menu.opened !== opened) { if (action !== "accept" || menu.opened) Sounds.play(menu.opened ? "open" : "back") }
    else if (opened && action === "back") Sounds.play("back")
    else if (menu.index !== entry && action !== "accept") Sounds.play("move")
    else if (view.game !== game && action !== "accept" && root.section === section) Sounds.play("move")
    else if (action === "back" && !exiting && (Store.leaving || Store.exiting)) Sounds.play("back")
  }

  function act(action) {
    if (action.startsWith("+")) return
    if (Store.exiting) { Store.hurry(); return }
    if (Store.leaving || Store.locked || Store.tools) return
    mouseInUse = false
    stayAwake()
    if (action === "close") { askToLeave(); return }
    if (Store.introducing) { introSkipped(); return }
    if (Store.launching) { if (action === "back") Store.quit(); return }
    if (Store.closing) { if (action === "back") Store.closing = null; return }
    used = true
    if (action === "tools") { menu.opened = news.opened = false; openTools(); return }
    if (news.opened) { news.input(action); return }
    if (menu.opened) { menu.input(action); return }
    if (action === "menu") mainMenu()
    else if (action === "prevTab" || action === "nextTab") section = 1 - section
    else if (action === "back") { section = 0 }
    else if (empty) return
    else if (action === "accept") { if (view.game) play(view.game); else section = 1 }
    else if (action === "options") { if (view.game) gameMenu(view.game) }
    else if (action === "discard") { if (section === 1) sortMenu() }
    else view.input(action)
  }

  // Only for the keyboard: on the gamepad, B never leaves.
  readonly property bool atHome: section === 0 && !menu.opened && !news.opened && !Store.launching && !Store.closing && !Store.introducing && !Store.exiting
  readonly property var keys: ({
    [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
    [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept", [Qt.Key_Space]: "accept",
    [Qt.Key_Escape]: "back", [Qt.Key_Backspace]: "back", [Qt.Key_X]: "options", [Qt.Key_F]: "discard", [Qt.Key_M]: "menu",
    [Qt.Key_Tab]: "nextTab", [Qt.Key_Backtab]: "prevTab",
    [Qt.Key_PageUp]: "prevLetter", [Qt.Key_PageDown]: "nextLetter"
  })
  function actionOf(key) { return key === Qt.Key_Escape && atHome ? "close" : keys[key] }
  Keys.onPressed: function(event) {
    if (resting) { event.accepted = true; wake(); return }
    var action = actionOf(event.key)
    if (!action) return
    event.accepted = true
    if (!event.isAutoRepeat || ["left", "right", "up", "down"].indexOf(action) >= 0) input(action)
  }

  function play(game) {
    const open = Store.openId(game)
    if (open !== "") Store.show(open)
    else if (game.versions && !game.chosen) versionMenu(game, true)
    else start(game)
  }

  function start(game) {
    const count = Store.openGames.length
    if (count === 0) { Store.play(game); return }
    menu.open(openHeading, function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.tn("open.closeAndPlay", count), run: () => Store.closeGames(Store.openGames.map(open => open.id), () => Store.play(game)) },
        { label: I18n.t("open.keepAndPlay"), run: () => Store.play(game) }
      ]
    })
  }

  function openHeading() {
    const open = Store.openGames
    return (open.length === 1 ? I18n.t("open.one", open[0].title) : I18n.tn("open.many", open.length)) + " " + I18n.t("open.unsaved")
  }

  property var leaveEntries: null
  function askToLeave() {
    if (Store.openGames.length === 0 || Store.launching || (menu.opened && menu.build === leaveEntries)) { Store.leave(); return }
    Store.closing = null
    if (Store.tools) openTools()
    const first = Store.openGames[0].id
    menu.opened = false
    menu.open(openHeading, function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t("open.return", Store.openTitle(first)), run: () => Store.show(first) },
        { label: I18n.tn("open.closeAndLeave", Store.openGames.length), run: () => Store.closeGames(Store.openGames.map(open => open.id), Store.leave) },
        { label: I18n.t("open.keepAndLeave"), run: Store.leave }
      ]
    })
    leaveEntries = menu.build
  }

  function closeMenu(id) {
    menu.open(() => I18n.t("open.closeQuestion", Store.openTitle(id)) + " " + I18n.t("open.unsaved"), function() {
      return [
        { label: I18n.t("common.cancel"), keepOpen: true, run: menu.back },
        { label: I18n.t("game.close"), run: () => Store.closeGames([id], null) }
      ]
    })
  }

  function stuckMenu(id, windowless, then) {
    const title = Store.openTitle(id)
    Sounds.play("problem")
    menu.open(() => I18n.t(windowless ? "open.windowless" : "open.stuck", title), function() {
      return [{ label: I18n.t("common.back"), run: function() {} }]
        .concat(windowless ? [] : [{ label: I18n.t("open.return", title), run: () => Store.show(id) }])
        .concat([{ label: I18n.t("open.force"), run: () => Store.closeGames(then ? Store.openGames.map(open => open.id) : [id], then, true) }])
    })
  }

  function versionMenu(game, playing) {
    menu.open(() => I18n.t("version.title", game.title), function() {
      const current = Store.withId(game.id) || game
      return (current.versions || []).map(version => ({
        label: Store.storeNames[version.source],
        value: [Store.playtimeText(version), Store.sizeText(version), current.chosen && version.id === current.id ? "✓" : ""]
          .filter(part => part !== "").join("  ·  "),
        keepOpen: !playing,
        run: function() {
          Store.choose(version)
          if (playing) start(Store.withId(version.id))
          else menu.back()
        }
      }))
    })
    menu.index = Math.max(0, game.versions.findIndex(version => version.id === game.id))
  }

  function gameMenu(asked) {
    menu.open(asked.title, function() {
      const game = Store.withId(asked.id) || asked
      const open = Store.openId(game)
      var entries = [{ icon: "play", label: I18n.t(open !== "" ? "game.return" : "game.play"), run: function() { play(game) } },
        { icon: Store.isFavorite(game) ? "unfavorite" : "favorite", label: I18n.t(Store.isFavorite(game) ? "game.unfavorite" : "game.favorite"),
          run: function() { Store.toggleFavorite(game) } }]
      if (open !== "") entries.splice(1, 0, { icon: "close", label: I18n.t("game.close"), keepOpen: true, run: () => closeMenu(open) })
      if (game.versions) {
        entries.push({ icon: "store", label: I18n.t("version.choose"), value: game.chosen ? Store.storeNames[game.source] : "", more: true, keepOpen: true,
          run: function() { versionMenu(game, false) } })
        entries.push({ icon: "separate", label: I18n.t("version.separate"), run: function() { Store.toggleSeparated(game) } })
      } else if (Store.canJoin(game)) {
        entries.push({ icon: "join", label: I18n.t("version.join"), run: function() { Store.toggleSeparated(game) } })
      }
      if (game.source === "steam") {
        entries.push({ icon: "cog", label: I18n.t("game.properties"),
          run: function() { Store.openInSteam("steam://gameproperties/" + game.appId) } })
        entries.push({ icon: "steam", label: I18n.t("game.viewInSteam"),
          run: function() { Store.openInSteam("steam://nav/games/details/" + game.appId) } })
      }
      if (game.installPath)
        entries.push({ icon: "folder", label: I18n.t("game.folder"), run: function() { Store.runAndQuit(["xdg-open", game.installPath]) } })
      entries.push({ icon: Store.isHidden(game) ? "show" : "hidden", label: I18n.t(Store.isHidden(game) ? "game.unhide" : "game.hide"),
        run: function() { Store.toggleHidden(game) } })
      return entries
    })
  }

  function sortMenu() {
    const ids = Object.keys(Store.orders)
    menu.open(() => I18n.t("order.title"), function() {
      const hidden = Store.games.filter(Store.isHidden).length
      return ids.map(id => ({ label: I18n.t(Store.orders[id].label), value: id === Store.order ? "✓" : "", run: () => Store.setOrder(id) }))
        .concat(hidden === 0 ? [] : [{ label: I18n.t("filter.hidden"), value: String(hidden), on: Store.showHidden, keepOpen: true,
          run: () => Store.showHidden = !Store.showHidden }])
    })
    menu.index = ids.indexOf(Store.order)
  }

  function mainMenu() {
    // Kept while the menu is open, so that the entries don't move under the cursor.
    const update = Store.update
    I18n.findAvailable()
    menu.open(() => I18n.t("menu.title"), function() {
      return (update ? [{ icon: "update", label: I18n.t("update.available", update.version), more: true, run: openUpdate }] : []).concat([
        { icon: "tools", label: I18n.t("menu.tools"), value: "Super + S", run: openTools },
        { icon: "store", label: I18n.t("menu.stores"), more: true, keepOpen: true, run: storesMenu },
        { icon: "language", label: I18n.t("menu.language"), value: I18n.chosenName, more: true, keepOpen: true, run: languageMenu },
        { icon: "clock", label: I18n.t("menu.clock"), value: Clock.nameOf(Clock.chosen), more: true, keepOpen: true, run: clockMenu },
        { icon: "size", label: I18n.t("menu.size"), value: I18n.t(sizeNames[Theme.size]), more: true, keepOpen: true, run: sizeMenu },
        { icon: "close", label: I18n.t("menu.closeStores"), on: Store.closeStores, keepOpen: true,
          run: Store.toggleCloseStores },
        { icon: "sound", label: I18n.t("menu.sounds"), on: Store.sounds, keepOpen: true, run: Store.toggleSounds },
        { icon: "image", label: I18n.t("menu.art"), on: Store.downloadArt, keepOpen: true, run: Store.toggleArt },
        { icon: "art", label: I18n.t("menu.idleArt"), on: Store.idleArt, keepOpen: true, run: Store.toggleIdleArt },
        { icon: "update", label: I18n.t("menu.updates"), on: Store.updates, keepOpen: true, run: Store.toggleUpdates },
        { icon: "lock", label: I18n.t("menu.lock"), run: Store.lock },
        { icon: "suspend", label: I18n.t("menu.suspend"), run: function() { Quickshell.execDetached(["systemctl", "suspend"]) } },
        { icon: "restart", label: I18n.t("menu.restart"), keepOpen: true,
          run: function() { confirm("menu.restartQuestion", "menu.restart", ["omarchy-system", "reboot"]) } },
        { icon: "power", label: I18n.t("menu.shutdown"), keepOpen: true,
          run: function() { confirm("menu.shutdownQuestion", "menu.shutdown", ["omarchy-system", "shutdown"]) } },
        { icon: "desktop", label: I18n.t("menu.desktop"), run: askToLeave }
      ])
    })
  }

  function openUpdate() { menu.opened = false; news.open(Store.update) }

  // Left for the next time when already in use, so that no press lands on it by accident.
  property bool used: false
  readonly property bool mayAnnounce: settled && Store.update !== null && Store.updateShown !== Store.today() && !used && !Store.returned
    && !Store.introducing && !menu.opened && !Store.launching && !Store.closing && !Store.tools && !Store.locked && !Store.exiting && !Store.leaving
  onMayAnnounceChanged: if (mayAnnounce) Qt.callLater(announce)
  function announce() {
    if (!mayAnnounce) return
    Store.announceUpdate()
    Sounds.play("open")
    resting = false
    openUpdate()
  }

  Connections {
    target: Store
    function onTroubled(game, problem) { root.troubleMenu(game, problem) }
    function onStuck(id, windowless, then) { root.stuckMenu(id, windowless, then) }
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

  function troubleMenu(game, problem) {
    var steam = game.source === "steam"
    Sounds.play("problem")
    menu.open(() => I18n.t(problem === "failed" ? "trouble.failed" : "trouble.closed", game.title), function() {
      return [
        { label: I18n.t("common.back"), run: function() {} },
        { label: I18n.t("trouble.retry"), run: function() { play(game) } },
        steam ? { label: I18n.t("game.properties"),
            run: function() { Store.openInSteam("steam://gameproperties/" + game.appId) } }
          : { label: I18n.t("trouble.log"), run: function() { Store.runAndQuit(["xdg-open", Store.logPath]) } }
      ]
    })
  }

  function storesMenu() {
    menu.open(() => I18n.t("menu.stores"), function() {
      return Object.keys(Store.storeNames).map(function(id) {
        return { label: Store.storeNames[id], on: Store.sources[id] === true,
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

  function clockMenu() {
    menu.open(() => I18n.t("menu.clock"), function() {
      return Clock.choices.map(function(choice) {
        return { label: Clock.nameOf(choice), value: choice === Clock.chosen ? "✓" : "",
          keepOpen: true, run: function() { Store.setClock(choice) } }
      })
    })
  }

  readonly property var sizeNames: ({ small: "size.small", normal: "size.normal", large: "size.large" })
  function sizeMenu() {
    const names = Object.keys(sizeNames)
    menu.open(() => I18n.t("menu.size"), function() {
      return names.map(name => ({ label: I18n.t(sizeNames[name]), value: name === Theme.size ? "✓" : "",
        keepOpen: true, run: () => Store.setSize(name) }))
    })
    menu.index = names.indexOf(Theme.size)
  }

  function confirm(question, label, command) {
    menu.open(() => I18n.t(question), function() {
      return [
        { label: I18n.t("common.cancel"), keepOpen: true, run: menu.back },
        { label: I18n.t(label), run: function() { Quickshell.execDetached(["uwsm-app", "--"].concat(command)) } }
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
    onAllRequested: root.section = 1
    onPlayRequested: game => root.play(game)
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
      onPlayRequested: game => root.play(game)
      onOptionsRequested: game => root.gameMenu(game)
      onSortRequested: root.sortMenu()
    }
  }

  Column {
    anchors.centerIn: parent
    visible: root.empty || Store.ready && (root.section === 0 ? Store.recentGames : Store.shownGames).length === 0
    spacing: Theme.px(12)
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.t(root.empty ? "library.empty" : "library.allHidden"); size: 32; font.bold: true }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: I18n.t(root.empty ? "library.emptyHelp" : "library.allHiddenHelp")
      color: Theme.text
    }
  }

  Header {
    width: parent.width
    current: root.section
    backgroundOpacity: 0.72 + 0.28 * root.progress
    onPicked: index => root.section = index
    onUpdateRequested: root.openUpdate()
  }
  Hints {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    hints: news.opened ? [[["A"], I18n.t("common.choose")], [["B"], I18n.t("update.later")]]
      : menu.opened ? [[["A"], I18n.t("common.choose")], [["B"], I18n.t(menu.previous.length > 0 ? "common.back" : "common.close")]]
      : root.empty ? [[["Menu"], I18n.t("menu.title")]]
      : root.view.hints
  }
  MenuDialog {
    id: menu
    anchors { fill: parent; bottomMargin: Theme.px(40) }
    // Questions and problems can't wait behind the art.
    onBuildChanged: { root.resting = false; news.opened = false }
  }
  UpdateDialog {
    id: news
    anchors { fill: parent; bottomMargin: Theme.px(40) }
    onPicked: choice => { if (choice === "install") Store.installUpdate(); else if (choice === "skip") Store.skipUpdate() }
  }

  Launching { anchors.fill: parent }

  Loader {
    anchors.fill: parent
    active: root.resting || opacity > 0
    visible: active
    opacity: root.resting ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.duration(root.resting ? 900 : 200); easing.type: Easing.OutCubic } }
    sourceComponent: IdleArt {
      MouseArea { anchors.fill: parent; enabled: root.resting; onPressed: root.wake(); onWheel: root.wake() }
    }
  }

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

  function stayAwake() {
    if (idle.running) idle.restart()
    if (drowsy.running) drowsy.restart()
  }

  property bool resting: false
  readonly property bool mayRest: Store.idleArt && Store.artGames.length > 0 && !news.opened && !Store.introducing && !Store.launching
    && !Store.closing && !Store.tools && !Store.locked && !Store.exiting && !Store.leaving
  onMayRestChanged: if (!mayRest) resting = false
  function rest() { if (mayRest) resting = true }
  function wake() { resting = false; stayAwake() }
  Timer {
    id: drowsy
    interval: IdleLock.artAfter(IdleLock.seconds) * 1000
    running: root.mayRest && !root.resting
    onTriggered: root.rest()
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
      if (root.resting) root.wake(); else root.stayAwake()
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
