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
    "hidden": "\u{F0209}",
    "play": "\u{F040A}", "tune": "\u{F062E}", "cog": "\u{F0493}", "steam": "\u{F04D3}", "folder": "\u{F0770}",
    "remove": "\u{F01B4}", "show": "\u{F0208}", "experiment": "\u{F0093}", "tools": "\u{F1064}", "store": "\u{F04DC}", "disk": "\u{F02CA}",
    "language": "\u{F05CA}", "sound": "\u{F057E}", "image": "\u{F02E9}", "lock": "\u{F033E}", "suspend": "\u{F0904}",
    "restart": "\u{F0709}", "power": "\u{F0425}", "desktop": "\u{F0379}", "search": "\u{F0349}", "sort": "\u{F04BA}",
    "first": "\u{F005D}", "order": "\u{F04E2}", "close": "\u{F0156}"
  })
  function named(name) { return byName[name] || name }
  function volume(percent, muted) {
    return byName[muted || percent <= 0 ? "volume-muted" : percent <= 33 ? "volume-low" : percent <= 66 ? "volume-medium" : "volume-high"]
  }
}
