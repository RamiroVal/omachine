pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property string configPath: Quickshell.env("HOME") + "/.config/omachine/config.json"
  readonly property string logPath: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/omachine/launch.log"
  readonly property var storeNames: ({ steam: "Steam", epic: "Epic", gog: "GOG", amazon: "Amazon", sideload: I18n.t("store.other") })

  property bool ready: false
  property bool introducing: false
  property var games: []
  property var available: []
  property bool availableKnown: false
  property var folders: []
  property string chosenFolder: ""
  readonly property var folder: folders.find(function(folder) { return folder.path === chosenFolder }) || folders[0] || null
  // Several folders can share a disk, and its space.
  readonly property var disks: folders.filter(function(folder, index) {
    return folders.findIndex(function(other) { return other.device === folder.device }) === index
  })
  // What is free is what can be used: some systems keep a part of the disk for themselves.
  function usedShare(folder) { return folder.usedGb / ((folder.usedGb + folder.freeGb) || 1) }
  function folderName(folder) { return folder.name || I18n.t("disk.main") }
  function chooseFolder(path) { chosenFolder = path; save() }
  function fits(game) { return folder === null || folder.freeGb > game.sizeGb }

  property var hiddenStores: ({})
  function storesOf(list) {
    return Object.keys(storeNames).filter(function(id) { return list.some(function(game) { return game.source === id }) })
  }
  // A section where every store is hidden shows them all, rather than nothing.
  function shownStores(list) {
    var present = storesOf(list)
    var shown = present.filter(function(id) { return !hiddenStores[id] })
    return shown.length > 0 ? shown : present
  }
  function filtered(list) {
    var shown = shownStores(list)
    return list.filter(function(game) { return shown.indexOf(game.source) >= 0 })
  }
  function toggleShown(id, list) {
    var next = Object.assign({}, hiddenStores), shown = shownStores(list)
    storesOf(list).forEach(function(store) { next[store] = shown.indexOf(store) < 0 })
    if (shown.length === 1 && shown[0] === id) return
    next[id] = !next[id]
    hiddenStores = next
  }
  property var hiddenGames: []
  property bool showHidden: false
  function isHidden(game) { return hiddenGames.indexOf(game.id) >= 0 }
  function toggleHidden(game) {
    hiddenGames = isHidden(game) ? hiddenGames.filter(function(id) { return id !== game.id }) : hiddenGames.concat([game.id])
    if (hiddenGames.length === 0) showHidden = false
    save()
  }
  function unhidden(list) { return list.filter(function(game) { return !isHidden(game) }) }
  readonly property var shownGames: showHidden ? games : unhidden(games)
  readonly property var shownEverything: showHidden ? everything : unhidden(everything)

  readonly property var orders: ({
    name: { label: "order.name", field: "" },
    played: { label: "order.played", field: "lastPlayed" },
    time: { label: "order.time", field: "playtimeMinutes" },
    size: { label: "order.size", field: "sizeGb" }
  })
  property string order: "name"
  function setOrder(id) { order = id; save() }
  function sorted(list) {
    var field = orders[order].field
    return field ? list.slice().sort(function(a, b) { return (b[field] || 0) - (a[field] || 0) }) : list
  }

  function plain(text) {
    return text.normalize("NFD").replace(/[\u0300-\u036f'’.™®©]/g, "").toLowerCase().replace(/[^a-z0-9\u0080-\uffff]+/g, " ")
  }
  function matching(list, query) {
    var words = plain(query).split(" ").filter(function(word) { return word !== "" })
    if (words.length === 0) return list
    return list.filter(function(game) { return words.every(function(word) { return game.plainTitle.indexOf(word) >= 0 }) })
  }

  readonly property bool hasAvailable: sources.steam && (available.length > 0 || !availableKnown)
  readonly property var everything: {
    if (!hasAvailable) return games
    var installed = new Set(games.map(function(game) { return game.id }))
    return inOrder(games.concat(available.filter(function(game) { return !installed.has(game.id) })))
  }
  property var sources: ({ steam: true, epic: true, gog: true, amazon: true, sideload: true })
  property bool closeStores: true
  property bool downloadArt: true
  property bool sounds: true
  property var recents: ({})

  readonly property var returned: (Quickshell.env("OMACHINE_RETURN") || "").match(/^([012]):(.+)$/)
  property int section: returned ? Number(returned[1]) : 0
  function returnIndex(list) {
    return returned ? Math.max(0, list.findIndex(function(game) { return game.id === returned[2] })) : 0
  }

  readonly property bool severalStores: {
    for (var i = 1; i < games.length; i++) if (games[i].source !== games[0].source) return true
    return false
  }

  readonly property var recentGames: unhidden(games).sort(function(a, b) {
    return b.lastPlayed - a.lastPlayed || b.updated - a.updated || a.sortTitle.localeCompare(b.sortTitle)
  })

  function sortTitle(title) { return title.replace(/^(the|a|an|el|la|los|las)\s+/i, "") }

  function letterOf(title) {
    var first = title.normalize("NFD").charAt(0).toUpperCase()
    return first >= "A" && first <= "Z" ? first : "#"
  }

  function inOrder(list) {
    return list.sort(function(a, b) {
      return a.letter.localeCompare(b.letter) || a.sortTitle.localeCompare(b.sortTitle)
    })
  }

  function read(text, installed) {
    var found
    try {
      var result = JSON.parse(text)
      found = result.games
      if (result.folders) folders = result.folders
    } catch (error) { found = null }
    if (!Array.isArray(found)) {
      console.warn("omachine: the scanner returned no library")
      found = []
    }
    for (var i = 0; i < found.length; i++) {
      var game = found[i]
      game.installed = installed
      game.sortTitle = sortTitle(game.title)
      game.plainTitle = plain(game.title)
      game.letter = letterOf(game.sortTitle)
      game.lastPlayed = Math.max(game.lastPlayed, recents[game.id] || 0)
    }
    return inOrder(found)
  }

  function accept(text) {
    games = read(text, true)
    ready = true
    if (sources.steam && !availableScanner.running) availableScanner.running = true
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

  Process {
    id: availableScanner
    command: [Quickshell.shellPath("bin/omachine-library"), "--available"]
    stdout: StdioCollector { id: availableOutput }
    onExited: {
      root.available = root.read(availableOutput.text, false)
      root.availableKnown = true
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

  function save() {
    config.setText(JSON.stringify({ sources: sources, closeStores: closeStores, downloadArt: downloadArt, sounds: sounds, folder: chosenFolder, order: order, hidden: hiddenGames, language: I18n.chosen, recents: recents }, null, 2) + "\n")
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

  function toggleArt() {
    downloadArt = !downloadArt
    save()
    artSearched = false
    if (downloadArt) scan()
  }

  Component.onCompleted: {
    try {
      var stored = JSON.parse(config.text())
      sources = Object.assign({}, sources, stored.sources)
      closeStores = stored.closeStores !== false
      downloadArt = stored.downloadArt !== false
      sounds = stored.sounds !== false
      recents = stored.recents || {}
      chosenFolder = stored.folder || ""
      order = stored.order in orders ? stored.order : "name"
      hiddenGames = Array.isArray(stored.hidden) ? stored.hidden : []
      I18n.chosen = stored.language || ""
    } catch (error) {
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
    if (launching || !game.installed) return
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

  function gigabytes(amount) {
    if (!(amount > 0)) return ""
    if (amount >= 1000) return (amount / 1024).toLocaleString(I18n.locale, "f", 1) + " TB"
    return amount < 0.95 ? Math.ceil(amount * 1024) + " MB" : amount.toLocaleString(I18n.locale, "f", amount < 100 ? 1 : 0) + " GB"
  }

  function sizeText(game) {
    return gigabytes(game.sizeGb)
  }
}
