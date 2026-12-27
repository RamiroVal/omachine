pragma Singleton

import QtQuick

QtObject {
  readonly property var byName: ({
    "volume-muted": "\uEEE8", "volume-low": "\uF026", "volume-medium": "\uF027", "volume-high": "\uF028",
    "microphone": "\u{F036C}", "microphone-muted": "\u{F036D}", "microphone-off": "\u{F036D}",
    "brightness": "\u{F0379}", "keyboard": "\u{F030C}", "touchpad": "\u{F07F8}", "output": "\u{F02CB}",
    "media": "\u{F075A}", "media-source": "\u{F075A}", "media-play": "\u{F040A}", "media-pause": "\u{F03E4}",
    "media-next": "\u{F04AD}", "media-previous": "\u{F04AE}",
    "download": "\u{F01DA}",
    "hidden": "\u{F0209}"
  })
  function named(name) { return byName[name] || name }
  function volume(percent, muted) {
    return byName[muted || percent <= 0 ? "volume-muted" : percent <= 33 ? "volume-low" : percent <= 66 ? "volume-medium" : "volume-high"]
  }
}
