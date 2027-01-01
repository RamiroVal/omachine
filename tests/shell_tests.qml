import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
  id: root

  function check(name, got, want) {
    if (JSON.stringify(got) !== JSON.stringify(want)) console.warn("FAIL " + name + ": " + JSON.stringify(got))
  }
  function press(view, actions) { actions.split(" ").forEach(action => view.input(action)) }
  function titles(list) { return list.map(game => game.title) }

  property int closed: 0
  property int step: 0
  property int waited: 0
  // What has to happen before a step, for those that need it.
  readonly property var steps: [[order], [home], [library],
    [sorting], [playedFirst, () => launcher.view.game.id === root.chosen], [favorites], [favoriteChosen, () => launcher.view.game === launcher.view.games[0]], [duplicates], [versionPlayed], [hiding], [unhidden, () => launcher.section === 0], [severalGames], [playing], [comingBack], [menus], [languages], [gamepads], [time], [sizes], [idleArt], [artGoes, () => launcher.resting], [artMoves], [escapeKey], [updates], [longNotes], [notesMove, () => launcher.announcement.most > 0], [notesMoved, () => launcher.announcement.position === launcher.announcement.most], [notesBack, () => launcher.announcement.position === 0],
    [hintsChange], [hintsGoBack], [hintsSettled, () => !hints.changing], [toolsPanel],
    [padAnswers, () => Gamepad.connected], [padReturns, () => !Gamepad.connected], [padIsBack, () => Gamepad.connected],
    [manager], [managing, () => Store.availableKnown && !Store.hasAvailable || Store.available.length > 0], [stores], [onlyHeroic, () => !Store.games.some(game => game.source === "steam")]]

  Timer {
    interval: 50
    running: Store.ready
    repeat: true
    onTriggered: {
      if (Quickshell.env("SAVE_ONLY")) { Store.toggleCloseStores(); Qt.quit(); return }
      if (Quickshell.env("UPDATE_ONLY")) { Store.installUpdate(); running = false; return }
      if (root.step === root.steps.length) { console.info("finished"); Qt.quit(); return }
      const [run, ready] = root.steps[root.step]
      if (ready && !ready() && ++root.waited < 200) return
      if (root.waited >= 200) console.warn("FAIL waited too long for step " + root.step)
      root.waited = 0
      root.step++
      run()
    }
  }

  function order() {
    check("the library's order", titles(Store.games), ["7 Lanterns", "Ábaco", "Cloud Bakery", "Copper Tide", "Ember Valley",
      "Glass Harvest", "Harbor Lights", "Iron Lagoon", "Moth & Moon", "Night Orchard", "The Paper Fox", "Quiet Peaks", "Rook's Garden", "Salt Railway",
      "Tin Soldiers", "Tiny Observatory", "Velvet Circuit", "Winter Post"])
    check("letters", Store.games.slice(0, 2).concat(Store.games[10]).map(game => game.letter), ["#", "A", "P"])
    check("the last played first", titles(Store.recentGames).slice(0, 4), ["The Paper Fox", "Ábaco", "Harbor Lights", "Night Orchard"])
    check("time", [0, 45, 125, 700].map(minutes => Store.playtimeText({ playtimeMinutes: minutes })), ["", "45 min", "2 h 5 min", "11 h"])
  }

  function home() {
    check("home fills the row", [1100, 1280, 2024].map(width => launcher.view.roomIn(Theme.px(width))), [12, 12, 16])
    press(launcher, "left")
    check("home stops at the first", launcher.view.game.title, "The Paper Fox")
    press(launcher, "right right")
    check("home moves", launcher.view.game.title, "Harbor Lights")
    for (let i = 0; i < 20; i++) launcher.input("right")
    check("home ends in the rest of the games", [launcher.view.onAll, launcher.view.game], [true, null])
    press(launcher, "accept")
    check("which opens the library", launcher.section, 1)
  }

  function library() {
    const view = launcher.view
    check("the library starts at the first", view.game.title, "7 Lanterns")
    press(launcher, "nextLetter nextLetter")
    check("the next letter", view.game.title, "Cloud Bakery")
    press(launcher, "right prevLetter")
    check("the previous letter", view.game.title, "Ábaco")
    for (let i = 0; i < 20; i++) launcher.input("down")
    check("down stops at the last row", Store.games.indexOf(view.game) >= Store.games.length - 6, true)
    press(launcher, "back")
    check("back goes home", launcher.section, 0)
    press(launcher, "back back")
    check("and never leaves Omachine", [launcher.section, Store.exiting, Store.leaving], [0, false, false])
  }

  property string chosen: ""
  function sorting() {
    press(launcher, "nextTab right right")
    root.chosen = launcher.view.game.id
    press(launcher, "discard down accept")
    check("the current order is marked", launcher.dialog.index, 0)
    press(launcher, "down accept")
    check("sorting closes the menu", [Store.order, launcher.dialog.opened], ["played", false])
    check("the last played first", titles(launcher.view.games).slice(0, 3), ["The Paper Fox", "Ábaco", "Harbor Lights"])
  }
  function playedFirst() {
    check("the same game stays chosen", launcher.view.game.id, root.chosen)
    Store.setOrder("time")
    const times = launcher.view.games.map(game => game.playtimeMinutes)
    check("the most played first", times, times.slice().sort((a, b) => b - a))
    const unplayed = launcher.view.games.filter(game => game.playtimeMinutes === 0).map(game => game.sortTitle)
    check("those never played go by name", unplayed, unplayed.slice().sort((a, b) => a.localeCompare(b)))
    Store.setOrder("size")
    check("the biggest first", launcher.view.games[0].sizeGb, Math.max(...Store.games.map(game => game.sizeGb)))
    Store.setOrder("name")
  }

  function favorites() {
    const view = launcher.view, title = () => view.game.title
    const total = view.games.length
    Store.toggleFavorite(Store.games.find(game => game.title === "Winter Post"))
    Store.toggleFavorite(Store.games.find(game => game.title === "Cloud Bakery"))
    check("favorites go first, also in order", titles(view.games).slice(0, 3), ["Cloud Bakery", "Winter Post", "7 Lanterns"])
    check("and only once", view.games.length, total)
    Store.setOrder("time")
    check("whatever the order", titles(view.games).slice(0, 3), ["Winter Post", "Cloud Bakery", "The Paper Fox"])
    Store.setOrder("name")
    check("they don't change home", Store.recentGames[0].title, "The Paper Fox")
    view.hold(0)
    press(launcher, "nextLetter")
    check("the next letter leaves them", title(), "7 Lanterns")
    press(launcher, "prevLetter")
    check("the previous one returns to the first", title(), "Cloud Bakery")
    Store.toggleFavorite(view.games[1])
    press(launcher, "options down accept")
    check("the options remove it", Store.favorites, [])
    view.hold(view.games.findIndex(game => game.title === "Quiet Peaks"))
    press(launcher, "options down accept")
    check("and add it", titles(Store.games.filter(Store.isFavorite)), ["Quiet Peaks"])
  }
  function favoriteChosen() {
    check("the game stays chosen", launcher.view.game.title, "Quiet Peaks")
    Store.toggleFavorite(launcher.view.game)
  }

  property var original: []
  function duplicates() {
    check("titles that are the same", [["LEGO® Batman™", "lego  batman"], ["Ábaco: Remastered", "Abaco — Remastered"], ["Quest II", "Quest III"], ["Quest", "Quest 2"], ["***", "+++"]]
      .map(pair => Store.titleKey(pair[0]) === Store.titleKey(pair[1])), [true, true, false, false, false])
    original = Store.found
    const total = Store.games.length
    const copy = (title, change) => Object.assign({}, original.find(game => game.title === title), change)
    Store.accept(JSON.stringify({ games: original.concat([
      copy("The Paper Fox", { id: "gog-1", source: "gog", title: "THE PAPER FOX™", appId: "1", playtimeMinutes: 5, lastPlayed: 0, sizeGb: 9 }),
      copy("Moth & Moon", { id: "steam-2", appId: "2" })]) }))
    const fox = () => Store.withId("gog-1")
    check("one game with two versions", [Store.games.length, Store.idsOf(fox()).sort()], [total + 2 - 1, ["gog-1", "steam-1001"]])
    check("in the same store they stay apart", Store.withId("steam-2").versions, undefined)
    check("the time of both", [fox().playtimeMinutes, fox().id, Store.storeText(fox())], [615, "steam-1001", "2 stores"])
    Store.toggleHidden({ id: "gog-1" })
    check("hiding only one version hides nothing", Store.isHidden(fox()), false)
    Store.toggleHidden(fox())
    check("hiding the game hides both", [Store.hiddenGames.length, Store.isHidden(fox())], [2, true])
    Store.toggleHidden(fox())
    Store.toggleFavorite(fox())

    launcher.view.hold(launcher.view.games.indexOf(fox()))
    press(launcher, "options down down accept")
    check("its versions", launcher.dialog.entries.map(entry => entry.label).sort(), ["GOG", "Steam"])
    check("the last one played is proposed", launcher.dialog.entries[launcher.dialog.index].label, "Steam")
    press(launcher, "back down accept")
    check("separated", [Store.games.length, fox().versions, Store.isFavorite(fox())], [total + 2, undefined, true])
    launcher.gameMenu(fox())
    press(launcher, "down down accept")
    check("and joined again", [Store.games.length, fox().versions.length], [total + 1, 2])
    Store.toggleFavorite(fox())
    check("nothing stays marked", [Store.favorites, Store.hiddenGames, Store.separated], [[], [], []])

    launcher.play(fox())
    check("it asks before playing", [Store.launching, launcher.dialog.opened], [null, true])
    press(launcher, "back")
    check("and can be left", [Store.launching, fox().chosen], [null, false])
    launcher.play(fox())
    launcher.dialog.index = launcher.dialog.entries.findIndex(entry => entry.label === "GOG")
    press(launcher, "accept")
    check("it opens the chosen one", [Store.launching.id, Store.launching.appId, launcher.dialog.opened], ["gog-1", "1", false])
    Store.launching = null
    launcher.play(fox())
    check("without asking again", Store.launching.id, "gog-1")
    Store.launching = null
    launcher.gameMenu(fox())
    press(launcher, "down down accept")
    launcher.dialog.index = launcher.dialog.entries.findIndex(entry => entry.label === "Steam")
    press(launcher, "accept")
    check("the options change it", [fox().id, launcher.dialog.opened, launcher.dialog.entries[2].value], ["steam-1001", true, "Steam"])
    press(launcher, "back")
    Store.tell("gog-1", "failed")
    check("a problem of any version is told", launcher.dialog.opened, true)
    press(launcher, "back")
    Store.found = original
  }
  function versionPlayed() {
    check("with one version there is nothing to choose", Store.withId("steam-1001").versions, undefined)
  }

  function hiding() {
    const fox = Store.games.find(game => game.title === "The Paper Fox")
    Store.toggleHidden(fox)
    check("a hidden game leaves home and the library", [Store.recentGames, launcher.view.games].map(list => list.includes(fox)), [false, false])
    press(launcher, "discard")
    check("and can be shown again", launcher.dialog.entries[launcher.dialog.entries.length - 1].icon, "hidden")
    launcher.dialog.index = launcher.dialog.entries.length - 1
    press(launcher, "accept back")
    check("only in the library", [Store.recentGames, launcher.view.games].map(list => list.includes(fox)), [false, true])
    Store.games.forEach(game => { if (!Store.isHidden(game)) Store.toggleHidden(game) })
    Store.showHidden = false
    press(launcher, "right down nextLetter discard back back right left")
    check("nothing breaks with all of them hidden", [launcher.section, launcher.view.game], [0, null])
    Store.games.forEach(Store.toggleHidden)
    Store.showHidden = true
    Store.toggleHidden(fox)
    Store.toggleHidden(fox)
    Store.toggleHidden(fox)
    check("once none is hidden, the next one leaves too", Store.shownGames.includes(fox), false)
    Store.toggleHidden(fox)
  }
  function unhidden() { check("they all come back", [Store.hiddenGames, launcher.view.game.title], [[], "The Paper Fox"]) }

  function severalGames() {
    const titled = title => Store.games.find(game => game.title === title)
    const fox = titled("The Paper Fox"), abacus = titled("Ábaco"), lights = titled("Harbor Lights")
    const nothing = Store.launching
    Store.openGames = Store.readOpen(JSON.stringify([{ id: lights.id, title: lights.title }]))
    check("an open game goes first", [Store.recentGames[0].title, Store.isAny(lights, Store.openId(lights)), Store.openId(fox)], ["Harbor Lights", true, ""])
    launcher.gameMenu(lights)
    check("it can be closed", launcher.dialog.entries[1].icon, "close")
    press(launcher, "down accept")
    check("after asking, with Cancel first", [launcher.dialog.previous.length, launcher.dialog.entries.length, launcher.dialog.index], [1, 2, 0])
    press(launcher, "accept back")
    check("cancelling closes nothing", [Store.closing, launcher.dialog.opened], [null, false])

    launcher.play(fox)
    check("another game asks first", [Store.launching, launcher.dialog.entries.length, launcher.dialog.index], [nothing, 3, 0])
    press(launcher, "accept")
    check("cancelling opens nothing", [Store.launching, launcher.dialog.opened], [nothing, false])
    launcher.play(fox)
    press(launcher, "down accept")
    check("it waits for the first to close", [Store.closing.title, Store.launching], ["Harbor Lights", nothing])
    press(launcher, "right accept nextTab")
    check("nothing else answers meanwhile", [launcher.dialog.opened, launcher.section], [false, 0])
    Store.checkClosing()
    check("still waiting", Store.closing !== null, true)
    press(launcher, "back")
    check("and it can be cancelled", Store.closing, null)
    Store.closeGames([lights.id], () => root.closed = 10)
    Store.openGames = []
    Store.checkClosing()
    check("then it goes on", [root.closed, Store.closing], [10, null])
    root.closed = 0

    Store.launching = fox
    Store.cameBack(abacus.id, "")
    check("a game that ends behind doesn't stop another from opening", Store.launching, fox)
    Store.launching = null
    Store.cameBack(lights.id, "closed")
    check("closing it on purpose isn't a problem", launcher.dialog.opened, false)

    const recents = Store.recents
    Store.play(lights)
    Store.recents = recents
    Store.cameBack(lights.id, "failed")
    check("but it is when it fails to open later", launcher.dialog.opened, true)
    press(launcher, "back")

    Store.openGames = [{ id: lights.id, title: lights.title }, { id: abacus.id, title: abacus.title }]
    launcher.input("close")
    check("leaving asks too", [Store.exiting, launcher.dialog.opened, launcher.dialog.entries.length], [false, true, 4])
    press(launcher, "back")
    Store.stuck(lights.id, false, null)
    check("a game that doesn't close can be forced", launcher.dialog.entries.length, 3)
    press(launcher, "back")
    check("a broken list is no list", [Store.readOpen("x"), Store.readOpen("")], [[], []])
    Store.openGames = []
  }

  function playing() {
    for (let i = 0; i < 20; i++) launcher.input("left")
    press(launcher, "accept")
    check("it opens the game", Store.launching.title, "The Paper Fox")
    press(launcher, "right accept nextTab")
    check("nothing else answers meanwhile", [Store.launching.title, launcher.section], ["The Paper Fox", 0])
  }

  function comingBack() {
    Store.cameBack("steam-1001", "failed")
    check("it is ready for another game", Store.launching, null)
    check("it says what failed", launcher.dialog.opened, true)
    press(launcher, "back")
    check("and lets go", launcher.dialog.opened, false)
  }

  function menus() {
    press(launcher, "options")
    check("a game's options", launcher.dialog.entries.length, 6)
    press(launcher, "back menu down down down down down accept")
    check("a switch keeps the menu open", [Store.closeStores, launcher.dialog.opened], [false, true])
    press(launcher, "up up up up accept")
    check("a menu inside another", launcher.dialog.previous.length, 1)
    press(launcher, "down back")
    check("back returns to the same entry", [launcher.dialog.opened, launcher.dialog.previous.length, launcher.dialog.index], [true, 0, 1])
    press(launcher, "accept menu")
    check("the menu button closes them all", launcher.dialog.opened, false)
    press(launcher, "menu")
    check("and it starts again", [launcher.dialog.previous.length, launcher.dialog.index], [0, 0])
    const restart = launcher.dialog.entries.findIndex(entry => entry.icon === "restart")
    for (let i = 0; i < restart; i++) launcher.input("down")
    press(launcher, "accept accept")
    check("cancelling returns too", [launcher.dialog.opened, launcher.dialog.index], [true, restart])
    press(launcher, "back")
    check("back closes the first one", launcher.dialog.opened, false)
  }

  function languages() {
    check("one", I18n.tn("played.days", 1) === I18n.tn("played.days", 2), false)
    check("numbers", I18n.tn("library.count", 5).indexOf("5") >= 0, true)
    check("an unknown text", I18n.t("no.such"), "no.such")
    check("a status with its value", I18n.message("status.shadersAt 94").indexOf("94") >= 0, true)
    check("codes", ["es_MX.UTF-8", "pt-br", "C", ""].map(I18n.normalize), ["es-MX", "pt-BR", "en", "en"])
    const english = I18n.t("common.back")
    Store.setLanguage("es")
    check("it changes at once", I18n.t("common.back") !== english && I18n.t("common.back") !== "common.back", true)
  }

  function gamepads() {
    check("the keyboard", Gamepad.labels.Tools, "Super + S")
    Gamepad.read("pad 054c:0ce6 playstation DualSense")
    check("a known model", Gamepad.family.file, "playstation")
    Gamepad.read("pad 1234:5678 unknown Something")
    check("an unknown one", Gamepad.family.file, "generic")
    Gamepad.read("nopad")
    check("without it", Gamepad.connected, false)
  }

  function bar(clock) { return JSON.stringify({ bar: { layout: { left: ["menu"], center: [Object.assign({ id: "omarchy.clock" }, clock)] } } }) }
  function time() {
    check("the bar's clock", [{ format: "dddd HH:mm" }, { format: "dddd h:mm AP" }, { format: "'AP' HH:mm" }, {},
      { format: "d MMMM", formatAlt: "h:mm ap" }].map(clock => Clock.barTwelve(bar(clock))), [false, true, false, false, true])
    check("without one", ["", "{}", "null"].map(Clock.barTwelve), [false, false, false])
    Store.setClock("12")
    check("12 hours", /^\d{1,2}:\d\d [AP]M$/.test(Clock.text), true)
    Store.setClock("24")
    check("24 hours", /^\d\d:\d\d$/.test(Clock.text), true)
  }

  function sizes() {
    const normal = Theme.unit
    check("a size that doesn't exist", [{ size: "huge" }, { size: "toString" }, {}, null].map(Theme.sizeFrom), ["normal", "normal", "normal", "normal"])
    launcher.sizeMenu()
    check("the size in use is chosen", launcher.dialog.index, 1)
    press(launcher, "down accept")
    check("a larger interface", [Theme.size, Math.round(Theme.unit / normal * 100)], ["large", 120])
    check("and the menu stays open", launcher.dialog.opened, true)
    launcher.dialog.opened = false
  }

  function idleArt() {
    check("the art comes before the lock", [0, 60, 240, 300, 3600].map(IdleLock.artAfter), [120, 30, 120, 120, 120])
    check("shuffling keeps them all", Store.shuffled([3, 1, 2]).sort(), [1, 2, 3])
    launcher.rest()
    check("no art unless it is turned on", [Store.idleArt, launcher.resting], [false, false])
    Store.toggleIdleArt()
    launcher.rest()
    check("nor without images", launcher.resting, false)
    Store.found = Store.found.map((game, at) => at < 3 ? Object.assign({}, game, { hero: Quickshell.shellPath("none.jpg") }) : game)
    check("only games with images", Store.artGames.length, 3)
    Store.toggleHidden(Store.artGames[0])
    check("and never hidden ones", Store.artGames.length, 2)
    launcher.section = 1
    launcher.rest()
  }

  function artMoves() {
    let last = [], repeated = 0
    for (let i = 0; i < 200; i++) {
      if (last[last.length - 1] === artwork.corner) repeated++
      last.push(artwork.corner)
      artwork.next()
    }
    check("never twice in the same corner", repeated, 0)
    check("but in all of them", [0, 1, 2, 3].every(corner => last.includes(corner)), true)
  }

  function escapeKey() {
    launcher.section = 0
    check("Esc leaves from home", launcher.actionOf(Qt.Key_Escape), "close")
    check("and only Esc", launcher.actionOf(Qt.Key_Backspace), "back")
    launcher.mainMenu()
    check("in a menu it goes back", launcher.actionOf(Qt.Key_Escape), "back")
    launcher.dialog.opened = false
    launcher.section = 1
    check("and in the library too", launcher.actionOf(Qt.Key_Escape), "back")
    launcher.section = 0
    launcher.input("back")
    check("B never leaves", [Store.exiting, launcher.dialog.opened], [false, false])
  }

  function version(number, installable) {
    return JSON.stringify({ version: number, current: "1.0.0", installable: installable, notes: "## Fixes\n- **One** [thing](https://example.org).\n\n<img src=x>" })
  }
  function updates() {
    const news = launcher.announcement
    check("it looks for a new version", Store.updateSearched, true)
    Store.readUpdate("")
    check("nothing to say without one", Store.update, null)
    Store.readUpdate(version("9.9.9", false))
    launcher.announce()
    check("no announcement over what someone is doing", news.opened, false)
    launcher.mainMenu()
    press(launcher, "accept")
    check("but it is in the menu", [news.opened, launcher.dialog.opened], [true, false])
    check("a copy of the code isn't updated from here", news.choices, ["later", "skip"])
    press(launcher, "back")
    launcher.used = false
    launcher.announce()
    check("it is announced on opening", [news.opened, Store.updateShown === Store.today()], [true, true])
    check("its notes", news.linesOf(news.update.notes), [{ heading: true, item: false, text: "Fixes" },
      { heading: false, item: true, text: "One thing." }, { heading: false, item: false, text: "<img src=x>" }])
    press(launcher, "back")
    launcher.used = false
    launcher.announce()
    check("once a day", [news.opened, Store.update !== null], [false, true])
    Store.readUpdate(version("9.9.9", true))
    launcher.openUpdate()
    check("the installed one is updated", news.choices, ["install", "later", "skip"])
    press(launcher, "right right accept")
    check("a version can be skipped", [Store.update, Store.skippedUpdate, news.opened], [null, "9.9.9", false])
    Store.readUpdate(version("9.9.10", true))
    check("but not the next one", Store.update.version, "9.9.10")
    launcher.mainMenu()
    const notices = launcher.dialog.entries.findIndex(entry => entry.label === I18n.t("menu.updates"))
    for (let i = 0; i < notices; i++) launcher.input("down")
    press(launcher, "accept")
    check("no notice when turned off", Store.update, null)
    check("and the cursor stays where it was", launcher.dialog.entries[launcher.dialog.index].label, I18n.t("menu.updates"))
    launcher.dialog.opened = false
    Store.updateSearched = false
    Store.findUpdate()
    check("nor does it ask", Store.updateSearched, false)
  }

  function longNotes() {
    Store.updates = true
    Store.skippedUpdate = ""
    Store.published = { version: "9.9.9", current: "1.0.0", installable: true, notes: "- A line.\n".repeat(60) }
    launcher.openUpdate()
  }
  function notesMove() { for (let i = 0; i < 100; i++) launcher.input("down") }
  function notesMoved() { for (let i = 0; i < 100; i++) launcher.input("up") }
  function notesBack() {
    launcher.input("back")
    check("long notes are read to the end and back", launcher.announcement.opened, false)
    Store.skippedUpdate = "9.9.9"
    Store.toggleUpdates()
  }

  function artGoes() {
    const game = launcher.view.game
    launcher.input("+nextTab")
    check("a button that was held doesn't wake it", launcher.resting, true)
    launcher.input("right")
    check("the first press only wakes it", [launcher.resting, launcher.view.game === game], [false, true])
    launcher.rest()
    launcher.input("accept")
    check("nor does it play", [launcher.resting, Store.launching], [false, null])
    launcher.rest()
    launcher.mainMenu()
    check("a menu isn't left behind the art", launcher.resting, false)
    launcher.dialog.opened = false
    launcher.rest()
    Store.tools = true
    check("nor the tools", launcher.resting, false)
    launcher.rest()
    check("and it waits until they close", launcher.resting, false)
    Store.tools = false
    Store.toggleIdleArt()
  }

  function hintsChange() {
    check("the first hints are there at once", [hints.shown, hints.changing], [[[["A"], "Play"]], false])
    hints.hints = [[["A"], "Play"]]
    check("the same ones don't blink", hints.changing, false)
    hints.hints = [[["B"], "Back"]]
    check("others wait for the old ones to fade", [hints.shown[0][1], hints.changing], ["Play", true])
  }
  function hintsGoBack() { hints.hints = [[["B"], "Close"]] }
  function hintsSettled() { check("the last ones stay", hints.shown[0][1], "Close") }

  function toolsPanel() {
    check("the panel has the keyboard with an app open", [tools.searching, tools.listening], [false, true])
    check("the apps' order", tools.apps.map(app => app.name), ["Fern", "Parrot", "Canción", "Ledger"])
    tools.query = "cancion"
    check("searching without accents", tools.apps.map(app => app.name), ["Canción"])
    tools.query = "web"
    check("searching by kind", tools.apps.map(app => app.name), ["Fern"])
    press(tools, "back")
    check("back clears the search first", [tools.query, root.closed], ["", 0])
    press(tools, "back")
    check("and then closes", root.closed, 1)

    tools.windows = [{ address: "0x1", place: "open", name: "fern", app: "" }, { address: "0x2", place: "elsewhere", name: "ledger", app: "" }]
    check("where the apps are", tools.apps.map(app => tools.placeOf(app)), ["open", "", "", ""])
    press(tools, "discard")
    check("closing one asks first", confirm.opened, true)
    press(tools, "back")
    tools.index = 3
    press(tools, "discard")
    check("windows of the desktop aren't closed", confirm.opened, false)
    tools.index = 1
    press(tools, "accept")
    check("opening an app", tools.opening, "parrot")
    check("the last one used goes first", tools.apps[0].name, "Parrot")
    press(tools, "left")
    check("left of the first is the search", tools.onField, true)
  }

  property int presses: 0
  function padAnswers() { service.active = false; root.guest.connected = false }
  function padReturns() { service.active = true }
  function padIsBack() { check("the pad's buttons arrive again", root.presses, 2) }
  property Socket guest: null

  SocketServer {
    id: service
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omachine-pad.sock"
    handler: Socket {
      onConnectedChanged: if (connected) {
        root.guest = this
        write("do up\npad 045e:0b12 xpad Pad\n")
        flush()
      }
    }
  }
  PadSocket { onPressed: root.presses++ }

  function manager() {
    launcher.section = 0
    check("it is off at first", [Store.modeOf("steam"), launcher.sections.length], ["play", 2])
    launcher.storesMenu()
    press(launcher, "accept")
    check("the mode in use is chosen", launcher.dialog.index, 1)
    press(launcher, "down accept")
    check("it warns, with Cancel first", [launcher.dialog.detail !== "", launcher.dialog.index, Store.managesSteam], [true, 0, false])
    press(launcher, "accept")
    check("cancelling returns to the modes", [launcher.dialog.detail, launcher.dialog.previous.length, launcher.dialog.opened], ["", 1, true])
    press(launcher, "accept down accept")
    check("and it can be turned on", [Store.managesSteam, Store.modeOf("steam"), launcher.dialog.opened], [true, "manage", false])
  }
  function managing() {
    const named = title => Store.games.find(game => game.title === title)
    const entry = icon => launcher.dialog.entries.find(entry => entry.icon === icon)
    const waiting = (appId, title) => ({ id: "steam-" + appId, title: title, source: "steam", appId: appId, sizeGb: 3, downloadGb: 2, lastPlayed: 0, updated: 0,
      playtimeMinutes: 0, systems: ["windows"], system: "", tool: "", cover: null, hero: null, logo: null })
    Store.openGames = []
    Store.available = Store.read(JSON.stringify({ games: [waiting("50", "Zebra Bay"), waiting("51", "HARBOR LIGHTS™")],
      folders: [{ index: 0, path: "/one", name: "", disk: "", device: 1, usedGb: 50, freeGb: 100, totalGb: 150 }] }), false)
    check("the sections", launcher.sections.length, 3)
    check("what isn't installed is in the library", titles(Store.everything).includes("Zebra Bay"), true)
    const lights = named("Harbor Lights")
    check("but not twice", [Store.everything.filter(game => game.key === lights.key).length, Store.elsewhere(lights).id], [1, "steam-51"])
    check("home and the art only have what can be played", [Store.recentGames, Store.artGames].map(list => list.some(game => !game.installed)), [false, false])
    launcher.gameMenu(lights)
    check("its options offer the other store", entry("download") !== undefined, true)
    press(launcher, "back")
    Store.toggleSeparated(lights)
    check("unless they are separated", [Store.everything.filter(game => game.key === lights.key).length, Store.elsewhere(lights)], [2, null])
    Store.toggleSeparated(lights)

    const fox = named("The Paper Fox")
    Store.openGames = [{ id: fox.id, title: fox.title }]
    launcher.gameMenu(fox)
    check("an open game can't lose its files", [Store.canReplace(fox), entry("remove")], [false, undefined])
    Store.uninstall(fox)
    Store.changeTool(fox, "proton_11")
    check("nor in any other way", Store.busy, false)
    press(launcher, "back")
    Store.openGames = []
    launcher.gameMenu(fox)
    launcher.dialog.index = launcher.dialog.entries.indexOf(entry("remove"))
    press(launcher, "accept")
    check("uninstalling asks, with Cancel first", [launcher.dialog.index, launcher.dialog.entries.length, launcher.dialog.detail !== ""], [0, 2, true])
    const warnings = [["none", 0], ["synced", 500], ["synced", 100], ["changes", 500], ["", 0]].map(([cloud, at]) => {
      Store.found = Store.found.map(game => game.id === fox.id ? Object.assign({}, game, { cloud: cloud, cloudSynced: at, lastPlayed: 400 }) : game)
      return launcher.uninstallWarnings[Store.cloudOf(fox)] || ""
    })
    check("the warning depends on the cloud, and on not having played since", warnings, ["uninstall.noCloud", "uninstall.synced", "", "", ""])
    press(launcher, "accept")
    check("cancelling returns to the options", [launcher.dialog.detail, launcher.dialog.entries.length > 2, Store.busy], ["", true, false])
    press(launcher, "back")

    launcher.section = 2
    launcher.view.search()
    "zeb".split("").forEach(letter => launcher.input("type:" + letter))
    launcher.input("done")
    check("searching", titles(launcher.view.games), ["Zebra Bay"])
    press(launcher, "back")
    check("back clears it", [launcher.view.query, launcher.section], ["", 2])
    const zebra = Store.everything.find(game => game.title === "Zebra Bay")
    launcher.play(zebra)
    check("it can't be opened", Store.launching, null)
    launcher.activate(zebra)
    check("it asks where", [launcher.dialog.opened, launcher.dialog.entries.length], [true, 1])
    press(launcher, "accept")
    check("and starts", [Store.progressOf(zebra).state, launcher.sections.length], ["starting", 4])
    launcher.section = 3
    Store.setMode("steam", "play")
    check("turning it off leaves the rest as it was", [launcher.sections.length, launcher.section, Store.everything.length, Store.queue.length], [2, 1, Store.games.length, 0])
    launcher.section = 0
  }

  function stores() { Store.toggleSource("steam") }
  function onlyHeroic() {
    check("a store turned off", titles(Store.games), ["Ember Valley", "Harbor Lights", "Iron Lagoon", "Night Orchard", "Tin Soldiers"])
  }

  FloatingWindow {
    implicitWidth: 1280
    implicitHeight: 800
    Launcher { id: launcher; anchors.fill: parent }
    MenuDialog { id: confirm; anchors.fill: parent }
    IdleArt { id: artwork; visible: false }
    Hints { id: hints; hints: [[["A"], "Play"]] }
    Tools {
      id: tools
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
      height: 156
      dialog: confirm
      shown: true
      function survey() {}
      onCloseRequested: root.closed++
    }
  }
}
