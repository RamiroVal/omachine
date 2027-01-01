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
  property var found: []
  readonly property var games: joined(found)
  property var sources: ({ steam: true, epic: true, gog: true, amazon: true })
  property bool closeStores: true
  property bool downloadArt: true
  property bool sounds: true
  property bool idleArt: false
  property bool updates: true
  property string skippedUpdate: ""
  property string updateShown: ""
  // Only written by hand, but saving must not lose it.
  property var screenshots: undefined
  property var recents: ({})

  readonly property var returned: (Quickshell.env("OMACHINE_RETURN") || "").match(/^([01]):(.+)$/)
  property int section: returned ? Number(returned[1]) : 0
  function returnIndex(list) {
    return returned ? Math.max(0, list.findIndex(function(game) { return isAny(game, returned[2]) })) : 0
  }

  readonly property bool severalStores: {
    for (let i = 1; i < found.length; i++) if (found[i].source !== found[0].source) return true
    return false
  }

  // The same game in several stores is one game, with the data of the version that would open.
  property var versions: ({})
  property var separated: []
  function titleKey(title) {
    return title.normalize("NFD").toLowerCase()
      .replace(/[\u0000-\u002f\u003a-\u0040\u005b-\u0060\u007b-\u00bf\u0300-\u036f\u2000-\u206f\u2100-\u214f]/g, "") || title
  }
  function joined(list) {
    const groups = new Map()
    for (const game of list) {
      const group = groups.get(game.key) || []
      const alone = separated.includes(game.key) || group.some(other => other.source === game.source)
      groups.set(alone ? game.id : game.key, alone ? [game] : group.concat([game]))
    }
    return Array.from(groups.values()).map(group => {
      if (group.length === 1) return group[0]
      const chosen = group.find(game => game.id === versions[game.key])
      const current = chosen || group.reduce((last, game) => game.lastPlayed > last.lastPlayed ? game : last)
      const art = name => current[name] || group.map(game => game[name]).find(file => file) || ""
      return Object.assign({}, current, {
        versions: group, chosen: chosen !== undefined, cover: art("cover"), hero: art("hero"), logo: art("logo"),
        lastPlayed: Math.max(...group.map(game => game.lastPlayed)), updated: Math.max(...group.map(game => game.updated)),
        playtimeMinutes: group.reduce((total, game) => total + game.playtimeMinutes, 0)
      })
    })
  }
  function idsOf(game) { return (game.versions || [game]).map(version => version.id) }
  function isAny(game, id) { return idsOf(game).includes(id) }
  function withId(id) { return games.find(game => isAny(game, id)) || null }
  function choose(version) { versions = Object.assign({}, versions, { [version.key]: version.id }); save() }
  function canJoin(game) { return separated.includes(game.key) && found.some(other => other.key === game.key && other.source !== game.source) }
  function toggleSeparated(game) {
    separated = separated.includes(game.key) ? separated.filter(key => key !== game.key) : separated.concat([game.key])
    save()
  }
  function storeText(game) { return game.versions ? I18n.tn("game.stores", game.versions.length) : storeNames[game.source] }

  function toggled(list, game, listed) {
    const ids = idsOf(game), rest = list.filter(id => !ids.includes(id))
    return listed ? rest : rest.concat(ids)
  }

  property var hiddenGames: []
  property bool showHidden: false
  function isHidden(game) { return idsOf(game).every(id => hiddenGames.includes(id)) }
  function toggleHidden(game) {
    hiddenGames = toggled(hiddenGames, game, isHidden(game))
    if (hiddenGames.length === 0) showHidden = false
    save()
  }
  function unhidden(list) { return list.filter(function(game) { return !isHidden(game) }) }
  readonly property var shownGames: showHidden ? games : unhidden(games)

  readonly property var artGames: unhidden(games).filter(game => game.hero)
  function shuffled(list) {
    const mixed = list.slice()
    for (let i = mixed.length - 1; i > 0; i--) {
      const other = Math.floor(Math.random() * (i + 1))
      const kept = mixed[i]
      mixed[i] = mixed[other]
      mixed[other] = kept
    }
    return mixed
  }

  property var favorites: []
  function isFavorite(game) { return idsOf(game).some(id => favorites.includes(id)) }
  function toggleFavorite(game) {
    favorites = toggled(favorites, game, isFavorite(game))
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
    return openRank(a) - openRank(b) || b.lastPlayed - a.lastPlayed || b.updated - a.updated || a.sortTitle.localeCompare(b.sortTitle)
  })

  function sortTitle(title) { return title.replace(/^(the|a|an|el|la|los|las)\s+/i, "") }

  function letterOf(title) {
    var first = title.normalize("NFD").charAt(0).toUpperCase()
    return first >= "A" && first <= "Z" ? first : "#"
  }

  function accept(text) {
    var list
    try { list = JSON.parse(text).games } catch (error) { list = null }
    if (!Array.isArray(list)) {
      console.warn("omachine: the scanner returned no library")
      list = []
    }
    for (let i = 0; i < list.length; i++) {
      const game = list[i]
      game.key = titleKey(game.title)
      game.sortTitle = sortTitle(game.title)
      game.letter = letterOf(game.sortTitle)
      game.lastPlayed = Math.max(game.lastPlayed, recents[game.id] || 0)
    }
    list.sort(function(a, b) {
      return a.letter.localeCompare(b.letter) || a.sortTitle.localeCompare(b.sortTitle)
    })
    found = list
    ready = true
    if (downloadArt && !artSearched) {
      artSearched = true
      artFinder.running = true
    }
    if (openGames.length === 0) findUpdate()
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

  property bool updateSearched: false
  property var published: null
  readonly property var update: updates && published && published.version !== skippedUpdate ? published : null
  function findUpdate() {
    if (!updates || updateSearched) return
    updateSearched = true
    updateFinder.running = true
  }
  function toggleUpdates() { updates = !updates; save(); findUpdate() }
  function skipUpdate() { skippedUpdate = published.version; save() }
  function readUpdate(text) {
    try { published = JSON.parse(text) } catch (error) { published = null }
  }
  // Once a day, so that it isn't missed nor becomes a nuisance.
  function today() { return new Date().toDateString() }
  function announceUpdate() { updateShown = today(); save() }
  Process {
    id: updateFinder
    command: [Quickshell.shellPath("../bin/omachine-update")]
    stdout: StdioCollector { id: updateFound }
    onExited: root.readUpdate(updateFound.text)
  }
  function installUpdate() {
    leaveFor(["omarchy-launch-floating-terminal-with-presentation", "omarchy plugin update ramiroval.omachine"])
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
    config.setText(JSON.stringify({ sources: sources, closeStores: closeStores, downloadArt: downloadArt, sounds: sounds, idleArt: idleArt, updates: updates, skippedUpdate: skippedUpdate, updateShown: updateShown, language: I18n.chosen, clock: Clock.chosen, size: Theme.size, order: order, favorites: favorites, hidden: hiddenGames, versions: versions, separated: separated, recents: recents, screenshots: screenshots }, null, 2) + "\n")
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

  function toggleIdleArt() { idleArt = !idleArt; save() }
  function setClock(choice) { Clock.chosen = choice; save() }
  function setSize(name) { Theme.size = name; save() }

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
      idleArt = stored.idleArt === true
      updates = stored.updates !== false
      skippedUpdate = String(stored.skippedUpdate || "")
      updateShown = String(stored.updateShown || "")
      screenshots = stored.screenshots
      recents = stored.recents || {}
      order = Object.keys(orders).includes(stored.order) ? stored.order : "name"
      favorites = Array.isArray(stored.favorites) ? stored.favorites : []
      hiddenGames = Array.isArray(stored.hidden) ? stored.hidden : []
      versions = stored.versions || {}
      separated = Array.isArray(stored.separated) ? stored.separated : []
      I18n.chosen = stored.language || ""
      Clock.chosen = Clock.choices.includes(stored.clock) ? stored.clock : ""
      Theme.size = Theme.sizeFrom(stored)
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

  // Once Omarchy's shell is back, for what needs it.
  property var afterwards: null
  function leaveFor(command) { afterwards = command; leave() }
  function follow() {
    if (afterwards) Quickshell.execDetached(["uwsm-app", "--"].concat(afterwards))
    afterwards = null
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
    onExited: { root.follow(); root.desktopReady = true; if (root.hurried || !Theme.animated) root.quit() }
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
    if (launching && launching.id === id) launching = null
    scan()
    refreshOpen()
    if (!launching && !dismissed.includes(id)) tell(id, problem)
  }

  // The games that are running, the one shown last first.
  property var openGames: readOpen(Quickshell.env("OMACHINE_OPEN"))
  function readOpen(text) {
    try { return JSON.parse(text || "[]") } catch (error) { return [] }
  }
  function openId(game) {
    const open = openGames.find(other => isAny(game, other.id))
    return open ? open.id : ""
  }
  function openRank(game) {
    const at = openGames.findIndex(other => isAny(game, other.id))
    return at < 0 ? openGames.length : at
  }
  function openTitle(id) { return (openGames.find(game => game.id === id) || { title: "" }).title }
  function refreshOpen() { if (openFinder.running) findAgain = true; else openFinder.running = true }
  property bool findAgain: false
  Process {
    id: openFinder
    command: [Quickshell.shellPath("../bin/omachine-games"), "list"]
    stdout: StdioCollector { id: openList }
    onExited: {
      root.openGames = root.readOpen(openList.text)
      if (root.findAgain) { root.findAgain = false; Qt.callLater(root.refreshOpen) }
      root.checkClosing()
    }
  }

  signal stuck(string id, bool windowless, var then)
  property string shownId: ""
  function show(id) {
    if (shower.running) return
    shownId = id
    shower.command = [Quickshell.shellPath("../bin/omachine-games"), "show", id]
    shower.running = true
  }
  Process {
    id: shower
    onExited: code => {
      if (code === 0) { Sounds.play("launch"); root.quit(); return }
      root.refreshOpen()
      root.stuck(root.shownId, true, null)
    }
  }

  // Closing waits for the games to end, as they may still be saving.
  property var closing: null
  property var dismissed: []
  function closeGames(ids, then, forced) {
    dismissed = dismissed.concat(ids)
    closing = { ids: ids, title: openTitle(ids[0]), then: then }
    Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-games"), forced ? "kill" : "close"].concat(ids))
  }
  function checkClosing() {
    if (!closing || openGames.some(game => closing.ids.includes(game.id))) return
    const then = closing.then
    closing = null
    if (then) then()
  }
  Timer {
    interval: 15000
    running: root.closing !== null
    onTriggered: {
      const { ids, then } = root.closing
      const left = ids.find(id => root.openTitle(id) !== "")
      root.closing = null
      if (left) root.stuck(left, false, then)
    }
  }

  signal lockFailed()
  signal troubled(var game, string problem)
  function tell(id, problem) {
    var game = withId(id)
    if (game && problem) troubled(game, problem)
  }

  function play(game) {
    if (launching || closing) return
    dismissed = dismissed.filter(id => id !== game.id)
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
      environment: { OMACHINE_GAME: JSON.stringify(Object.assign({ section: String(section), closeStores: closeStores }, game, { versions: undefined })) }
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
