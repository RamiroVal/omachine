pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  // "12", "24", or empty to do as the clock in Omarchy's bar.
  property string chosen: ""
  readonly property var choices: ["", "12", "24"]
  readonly property bool twelve: chosen === "" ? barTwelve(omarchyConfig.text()) : chosen === "12"
  // Not a string: a minute that changes while quitting leaves it undefined, which warns.
  readonly property var text: Qt.formatTime(clock.date, twelve ? "h:mm AP" : "HH:mm")

  function nameOf(choice) { return choice === "" ? I18n.t("clock.automatic") : I18n.t("clock.hours", choice) }

  // The bar can show only a date, with the time in its other formats.
  function barTwelve(config) {
    try {
      const entries = [].concat(...Object.values(JSON.parse(config).bar.layout))
      const bar = entries.find(entry => entry.id === "omarchy.clock")
      const format = [bar.format, bar.formatAlt, bar.verticalFormat].map(format => String(format || "").replace(/'[^']*'?/g, ""))
        .find(format => /h/i.test(format))
      return /ap/i.test(format)
    } catch (error) { return false }
  }

  FileView { id: omarchyConfig; path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"; blockLoading: true; printErrors: false }
  SystemClock { id: clock; precision: SystemClock.Minutes }
}
