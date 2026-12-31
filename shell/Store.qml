pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property string configPath: Quickshell.env("HOME") + "/.config/omachine/config.json"
  readonly property string logPath: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/omachine/launch.log"
  readonly property var storeNames: ({ steam: "Steam", epic: "Epic", gog: "GOG", amazon: "Amazon" })

  property bool ready: false
  property bool introducing: false
  property var games: []
  property var sources: ({ steam: true, epic: true, gog: true, amazon: true })
  property bool closeStores: true
  property bool downloadArt: true
  property bool sounds: true
  property var recents: ({})

  readonly property var returned: (Quickshell.env("OMACHINE_RETURN") || "").match(/^([01]):(.+)$/)
  property int section: returned ? Number(returned[1]) : 0
  function returnIndex(list) {
    return returned ? Math.max(0, list.findIndex(function(game) { return game.id === returned[2] })) : 0
  }

  readonly property bool severalStores: {
    for (let i = 1; i < games.length; i++) if (games[i].source !== games[0].source) return true
    return false
  }

  property var hiddenGames: []
  property bool showHidden: false
  function isHidden(game) { return hiddenGames.indexOf(game.id) >= 0 }
  function toggleHidden(game) {
    hiddenGames = isHidden(game) ? hiddenGames.filter(function(id) { return id !== game.id }) : hiddenGames.concat([game.id])
    save()
  }
  function unhidden(list) { return list.filter(function(game) { return !isHidden(game) }) }
  readonly property var shownGames: showHidden ? games : unhidden(games)

  property var favorites: []
  function isFavorite(game) { return favorites.indexOf(game.id) >= 0 }
  function toggleFavorite(game) {
    favorites = isFavorite(game) ? favorites.filter(function(id) { return id !== game.id }) : favorites.concat([game.id])
    save()
  }

  readonly property var orders: ({
    name: { label: "order.name", field: "" },
    played: { label: "order.played", field: "lastPlayed" },
    time: { label: "order.time", field: "playtimeMinutes" },
    size: { label: "order.size", field: "sizeGb" }
  })
  property string order: "name"
  function setOrder(id) { order = id; save() }
  function sorted(list) {
    const field = orders[order].field
    const all = field === "" ? list : list.slice().sort((a, b) => (b[field] || 0) - (a[field] || 0) || a.sortTitle.localeCompare(b.sortTitle))
    return all.filter(isFavorite).concat(all.filter(game => !isFavorite(game)))
  }

  readonly property var recentGames: unhidden(games).sort(function(a, b) {
    return b.lastPlayed - a.lastPlayed || b.updated - a.updated || a.sortTitle.localeCompare(b.sortTitle)
  })

  function sortTitle(title) { return title.replace(/^(the|a|an|el|la|los|las)\s+/i, "") }

  function letterOf(title) {
    var first = title.normalize("NFD").charAt(0).toUpperCase()
    return first >= "A" && first <= "Z" ? first : "#"
  }

  function accept(text) {
    var found
    try { found = JSON.parse(text).games } catch (error) { found = null }
    if (!Array.isArray(found)) {
      console.warn("omachine: the scanner returned no library")
      found = []
    }
    for (let i = 0; i < found.length; i++) {
      const game = found[i]
      game.sortTitle = sortTitle(game.title)
      game.letter = letterOf(game.sortTitle)
      game.lastPlayed = Math.max(game.lastPlayed, recents[game.id] || 0)
    }
    found.sort(function(a, b) {
      return a.letter.localeCompare(b.letter) || a.sortTitle.localeCompare(b.sortTitle)
    })
    games = found
    ready = true
    if (downloadArt && !artSearched) {
      artSearched = true
      artFinder.running = true
    }
  }

  property bool scanAgain: false

  function scan() {
    if (scanner.running) { scanAgain = true; return }
    var enabled = Object.keys(sources).filter(function(id) { return sources[id] })
    scanner.command = [Quickshell.shellPath("bin/omachine-library"), "--sources", enabled.join(",")]
    scanner.running = true
  }

  Process {
    id: scanner
    stdout: StdioCollector { id: output }
    onExited: {
      if (root.scanAgain) {
        root.scanAgain = false
        Qt.callLater(root.scan)
      } else {
        root.accept(output.text)
      }
    }
  }

  property bool artSearched: false
  Process {
    id: artFinder
    command: [Quickshell.shellPath("bin/omachine-art")]
    stdout: StdioCollector { id: artCount }
    onExited: if (Number(artCount.text) > 0) root.scan()
  }

  FileView {
    id: config
    path: root.configPath
    blockLoading: true
    blockWrites: true
    printErrors: false
  }

  FileView {
    id: damaged
    path: root.configPath + ".damaged"
    preload: false
    blockWrites: true
    printErrors: false
  }

  function save() {
    config.setText(JSON.stringify({ sources: sources, closeStores: closeStores, downloadArt: downloadArt, sounds: sounds, language: I18n.chosen, clock: Clock.chosen, order: order, favorites: favorites, hidden: hiddenGames, recents: recents }, null, 2) + "\n")
  }

  function toggleSource(id) {
    var next = Object.assign({}, sources)
    next[id] = !next[id]
    sources = next
    save()
    scan()
  }

  function toggleCloseStores() { closeStores = !closeStores; save() }

  function toggleSounds() {
    sounds = !sounds
    save()
    Sounds.enabled = sounds
    Sounds.play("accept")
  }

  function setLanguage(code) { I18n.chosen = code; save() }

  function setClock(choice) { Clock.chosen = choice; save() }

  function toggleArt() {
    downloadArt = !downloadArt
    save()
    artSearched = false
    if (downloadArt) scan()
  }

  Component.onCompleted: {
    try {
      const stored = JSON.parse(config.text())
      if (stored === null || typeof stored !== "object" || Array.isArray(stored)) throw new Error("not an object")
      sources = Object.assign({}, sources, stored.sources)
      closeStores = stored.closeStores !== false
      downloadArt = stored.downloadArt !== false
      sounds = stored.sounds !== false
      recents = stored.recents || {}
      order = Object.keys(orders).includes(stored.order) ? stored.order : "name"
      favorites = Array.isArray(stored.favorites) ? stored.favorites : []
      hiddenGames = Array.isArray(stored.hidden) ? stored.hidden : []
      I18n.chosen = stored.language || ""
      Clock.chosen = Clock.choices.includes(stored.clock) ? stored.clock : ""
    } catch (error) {
      // The next change writes a new file over it.
      if (config.text().trim() !== "") {
        console.warn("omachine: config.json is damaged, so a copy is kept in " + damaged.path)
        damaged.setText(config.text())
      }
    }
    Sounds.enabled = sounds
    scan()
  }

  function runAndQuit(command) {
    Quickshell.execDetached(["uwsm-app", "--"].concat(command))
    leave()
  }

  property bool exiting: false
  property bool desktopReady: false
  property bool hurried: false
  function hurry() { hurried = true; if (desktopReady) quit() }
  function leave() {
    if (exiting) return
    exiting = true
    desktop.running = true
  }
  Process {
    id: desktop
    command: [Quickshell.shellPath("../bin/omachine-console"), "leave"]
    onExited: { root.desktopReady = true; if (root.hurried || !Theme.animated) root.quit() }
  }
  Timer { interval: 10000; running: root.exiting; onTriggered: root.quit() }

  property bool locked: false
  property bool tools: false
  function lock() {
    locked = true
    Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-console"), "lock"])
  }

  function openInSteam(address) { runAndQuit([Quickshell.shellPath("../bin/omachine-steam"), "open", address]) }

  property bool leaving: false
  function quit() { leaving = true; farewell.start() }
  Timer { id: farewell; interval: Theme.duration(140); onTriggered: Qt.quit() }

  property var launching: null
  property string launchStatus: ""
  Timer { id: patience; interval: 180000; running: root.launching !== null; onTriggered: root.quit() }
  onLaunchStatusChanged: if (launching) patience.restart()

  function cameBack(id, problem) {
    launching = null
    scan()
    tell(id, problem)
  }

  signal lockFailed()
  signal troubled(var game, string problem)
  function tell(id, problem) {
    var game = games.find(function(game) { return game.id === id })
    if (game && problem) troubled(game, problem)
  }

  function play(game) {
    if (launching) return
    var next = Object.assign({}, recents)
    next[game.id] = Math.floor(Date.now() / 1000)
    recents = next
    save()
    launchStatus = ""
    launching = game
    Sounds.play("launch")
    // Other users can read the arguments of a process, but not its environment.
    Quickshell.execDetached({
      command: ["uwsm-app", "--", Quickshell.shellPath("../bin/omachine-run")],
      environment: { OMACHINE_GAME: JSON.stringify(Object.assign({ section: String(section), closeStores: closeStores }, game)) }
    })
  }

  function lastPlayedText(game) {
    if (!game.lastPlayed && game.playtimeMinutes) return ""
    if (!game.lastPlayed) return I18n.t("played.never")
    var then = new Date(game.lastPlayed * 1000)
    var now = new Date()
    var days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate())
      - new Date(then.getFullYear(), then.getMonth(), then.getDate())) / 86400000)
    if (days <= 0) return I18n.t("played.today")
    if (days === 1) return I18n.t("played.yesterday")
    if (days < 30) return I18n.tn("played.days", days)
    return I18n.t("played.date", then.toLocaleDateString(I18n.locale, I18n.t("played.dateFormat")))
  }

  function playtimeText(game) {
    var minutes = game.playtimeMinutes
    if (!minutes) return ""
    if (minutes < 60) return minutes + " min"
    var rest = minutes % 60
    return Math.floor(minutes / 60) + " h" + (minutes < 600 && rest ? " " + rest + " min" : "")
  }

  function sizeText(game) {
    return game.sizeGb > 0 ? game.sizeGb.toLocaleString(I18n.locale, "f", 1) + " GB" : ""
  }
}
