pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  readonly property int seconds: {
    if (stayAwake.loaded) return 0
    try {
      const value = JSON.parse(omarchyConfig.text()).idle.lock
      return value === undefined ? 300 : Math.max(0, Number(value) || 0)
    } catch (error) { return 300 }
  }
  FileView { id: omarchyConfig; path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"; blockLoading: true; printErrors: false }
  FileView { id: stayAwake; path: Quickshell.env("HOME") + "/.local/state/omarchy/indicators/stay-awake"; blockLoading: true; printErrors: false }
}
