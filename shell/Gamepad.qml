pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  property bool connected: false
  // The service answers a moment after opening; until then, the hints would be a guess.
  property bool ready: false
  Timer { interval: 300; running: !root.ready; onTriggered: root.ready = true }
  property string device: ""
  property string driver: ""
  property string chosen: ""
  onChosenChanged: if (chosen !== "") connected = ready = true

  readonly property var known: ["generic", "xbox", "playstation", "playstation4", "nintendo", "steam"]
  readonly property var families: files.instances.map(function(file) {
    try { return Object.assign(JSON.parse(file.text()), { file: file.modelData }) } catch (error) { return {} }
  })
  readonly property var family: families.find(family => family.file === chosen) || recognize()
    || families.find(family => family.file === "generic") || {}
  readonly property var keyboard: ({
    A: "Enter", B: "Esc", X: "X", Y: "F", LB: "", RB: "Tab", LT: I18n.t("key.pageUp"), RT: I18n.t("key.pageDown"), Menu: "M", Tools: "Super + S"
  })
  readonly property var labels: connected ? family.labels || {} : keyboard
  readonly property var colors: connected ? family.colors || {} : {}

  function caps(buttons) {
    if (connected && buttons[0] === "Tools") return ["View", "Menu"]
    return buttons.filter(button => labels[button] !== "")
  }

  // From the most to the least specific: the model, its driver, its maker.
  function recognize() {
    var maker = device.split(":")[0]
    return families.find(family => (family.ids || []).indexOf(device) >= 0)
      || families.find(family => (family.drivers || []).some(prefix => driver.startsWith(prefix)))
      || families.find(family => (family.ids || []).indexOf(maker) >= 0)
  }

  function disconnect() { connected = false; ready = true }
  function read(line) {
    if (line === "nopad") disconnect()
    if (!line.startsWith("pad ")) return
    var parts = line.match(/^pad ([0-9a-f]{4}:[0-9a-f]{4}) (\S+)/) || ["", "", ""]
    device = parts[1]
    driver = parts[2]
    connected = ready = true
  }

  Variants {
    id: files
    model: root.known
    FileView {
      required property string modelData
      path: Quickshell.shellPath("gamepads/" + modelData + ".json")
      preload: false
      blockAllReads: true
    }
  }
}
