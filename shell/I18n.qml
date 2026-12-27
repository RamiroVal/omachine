pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  property string chosen: ""
  readonly property string system: normalize(languageFile.text().trim() || Quickshell.env("LC_ALL")
    || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG"))
  readonly property string wanted: chosen || system

  readonly property var english: parse(englishFile.text())
  readonly property var general: parse(generalFile.text())
  readonly property var regional: parse(regionalFile.text())
  readonly property var strings: Object.assign({}, english, general, regional)

  readonly property bool translated: regional["language.name"] !== undefined || general["language.name"] !== undefined
  readonly property var locale: Qt.locale((!translated ? "en-US" : base(wanted) === base(system) ? system : wanted).replace("-", "_"))

  property var available: []
  function findAvailable() { if (available.length === 0) finder.running = true }
  function choices() { return [{ code: "", name: t("language.automatic") }].concat(available) }

  readonly property string chosenName: {
    var found = available.find(choice => choice.code === chosen)
    return found ? found.name : chosen === "" ? t("language.automatic") : chosen
  }

  function normalize(code) {
    var match = String(code || "").match(/^([a-z]{2,3})(?:[-_]([A-Za-z]{2}))?(?![A-Za-z])/)
    return !match ? "en" : match[2] ? match[1] + "-" + match[2].toUpperCase() : match[1]
  }
  function base(code) { return code.split("-")[0] }

  function parse(text) { try { return JSON.parse(text) || {} } catch (error) { return {} } }

  function fill(text, values) {
    return text.replace(/%(\d)/g, function(hole, at) { return values[at - 1] === undefined ? hole : String(values[at - 1]) })
  }
  function t(key, ...values) { return fill(String(strings[key] || key), values) }
  function tn(key, count) {
    var forms = strings[key] || {}
    return fill(String((count === 1 && forms.one) || forms.other || key), [count.toLocaleString(locale, "f", 0)])
  }

  // The helper scripts send a key and, optionally, its value: "status.shadersAt 94".
  function message(text) {
    var parts = text.split(" ")
    return text === "" ? "" : t(parts[0], ...parts.slice(1))
  }

  component Catalog: FileView {
    property string code: ""
    path: Quickshell.shellPath("i18n/" + code + ".json")
    preload: false
    blockAllReads: true
    printErrors: false
    onPathChanged: Qt.callLater(reload)
  }
  Catalog { id: englishFile; code: "en" }
  Catalog { id: generalFile; code: root.base(root.wanted) }
  Catalog { id: regionalFile; code: root.wanted }

  // reload() joins a background read already running, so the watcher is kept
  // apart from the reader, whose reads are all synchronous.
  FileView { id: languageFile; path: languageWatcher.path; preload: false; blockAllReads: true; printErrors: false }
  FileView {
    id: languageWatcher
    path: Quickshell.env("OMARCHY_LANGUAGE_FILE")
      || (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/language"
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); languageFile.reload() }
  }

  Process {
    id: finder
    command: ["sh", "-c", 'cd "$1" && jq -c \'[(input_filename | rtrimstr(".json")), ."language.name"]\' *.json', "sh", Quickshell.shellPath("i18n")]
    stdout: StdioCollector {
      onStreamFinished: root.available = text.trim().split("\n").filter(line => line !== "").map(line => JSON.parse(line))
        .map(pair => ({ code: pair[0], name: pair[1] })).sort((a, b) => a.name.localeCompare(b.name))
    }
  }
}
