pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property string current: Quickshell.env("OMACHINE_THEME")
    || Quickshell.env("HOME") + "/.local/state/omarchy/current/theme"

  readonly property var sizes: ({ small: 0.85, normal: 1, large: 1.2 })
  property string size: "normal"
  function sizeFrom(config) { return config && Object.keys(sizes).includes(config.size) ? config.size : "normal" }
  property real fitted: 2
  function fit(width, height) { if (width > 0 && height > 0) fitted = Math.min(height / 720, width / 1100) }
  readonly property real unit: fitted * sizes[size]
  function px(value) { return Math.round(value * unit) }

  property var colors: ({})
  readonly property bool light: colors.mode === "light"
  readonly property color background: pick("background", "#1a1b26")
  readonly property color bar: pick("dark_background", "#13141c")
  readonly property color raised: pick("lighter_background", "#24283b")
  readonly property color selection: pick("selection", "#292e42")
  readonly property color line: pick("muted", "#414868")
  readonly property color text: pick("foreground", "#a9b1d6")
  readonly property color strong: pick("bright_foreground", "#c0caf5")
  readonly property color accent: pick("accent", "#7aa2f7")
  readonly property color alert: pick("red", "#f7768e")
  readonly property color green: pick("green", "#9ece6a")
  readonly property color yellow: pick("yellow", "#e0af68")
  readonly property color blue: pick("blue", "#7aa2f7")
  readonly property color accentEnd: pick("cyan", pick("green", "#7dcfff"))
  // What Omarchy's shell uses for its own buttons, menus and labels.
  readonly property color controlFill: Qt.alpha(text, 0.04)
  readonly property color controlLine: Qt.alpha(text, 0.4)
  readonly property color cursorFill: Qt.alpha(text, 0.08)
  readonly property color chosenFill: Qt.alpha(accent, 0.12)
  readonly property int hairline: Math.max(1, px(1))
  readonly property string font: "monospace"

  property int rounding: 0
  property bool animated: true
  function duration(ms) { return animated ? ms : 0 }

  function pick(key, fallback) { return colors[key] || fallback }

  function inkOn(c) { return luminance(c) > 0.18 ? "#101014" : "#ffffff" }

  function blend(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }

  function luminance(c) {
    function linear(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
  }

  function parse(text) {
    var found = {}
    var lines = String(text).split("\n")
    for (let i = 0; i < lines.length; i++) {
      const match = lines[i].match(/^\s*([A-Za-z0-9_]+)\s*=\s*["']?(#[0-9A-Fa-f]{6,8}|light|dark)\b/)
      if (match) found[match[1]] = match[2]
    }
    return found
  }

  FileView {
    id: palette
    path: root.current + "/colors.toml"
    blockLoading: true
    printErrors: false
    onTextChanged: root.colors = root.parse(palette.text())
    Component.onCompleted: root.colors = root.parse(palette.text())
  }

  // Switching themes replaces the whole folder; theme.name is what stays watchable.
  FileView {
    path: root.current + "/../theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); palette.reload() }
  }

  Process {
    running: true
    command: ["hyprctl", "-j", "--batch", "getoption decoration:rounding ; getoption animations:enabled"]
    stdout: StdioCollector {
      onStreamFinished: {
        var rounding = text.match(/"decoration:rounding"[^}]*"int":\s*(\d+)/)
        if (rounding) root.rounding = Number(rounding[1])
        if (/"animations:enabled"[^}]*"bool":\s*false/.test(text)) root.animated = false
      }
    }
  }
}
