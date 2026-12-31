import QtQuick
import Quickshell

ShellRoot {
  id: root

  function check(name, got, want) {
    if (JSON.stringify(got) !== JSON.stringify(want)) console.warn("FAIL " + name + ": " + JSON.stringify(got))
  }
  function press(view, actions) { actions.split(" ").forEach(action => view.input(action)) }
  function titles(list) { return list.map(game => game.title) }

  property int closed: 0
  property int step: 0
  readonly property var steps: [order, home, library, playing, comingBack, menus, languages, gamepads, toolsPanel, stores, onlyHeroic]

  Timer {
    interval: 900
    running: Store.ready
    repeat: true
    onTriggered: {
      if (root.step === root.steps.length) { console.info("finished"); Qt.quit(); return }
      root.steps[root.step++]()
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
    check("a game's options", launcher.dialog.entries.length, 4)
    press(launcher, "back menu down down down accept")
    check("a switch keeps the menu open", [Store.closeStores, launcher.dialog.opened], [false, true])
    press(launcher, "up")
    press(launcher, "back")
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

  function toolsPanel() {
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

  function stores() { Store.toggleSource("steam") }
  function onlyHeroic() {
    check("a store turned off", titles(Store.games), ["Ember Valley", "Harbor Lights", "Iron Lagoon", "Night Orchard", "Tin Soldiers"])
  }

  FloatingWindow {
    implicitWidth: 1280
    implicitHeight: 800
    Launcher { id: launcher; anchors.fill: parent }
    MenuDialog { id: confirm; anchors.fill: parent }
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
