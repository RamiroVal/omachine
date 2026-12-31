import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

Item {
  id: root

  property bool focused: false
  property int index: 0
  property bool narrow: false
  readonly property real contentWidth: row.x + row.implicitWidth
  property bool adjusting: false
  onFocusedChanged: adjusting = false

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  PwObjectTracker { objects: [root.sink, root.source].filter(node => node) }
  readonly property bool hasSound: sink !== null && sink.ready && sink.audio !== null
  readonly property int volume: hasSound ? Math.round(sink.audio.volume * 100) : 0
  readonly property bool muted: hasSound && sink.audio.muted
  readonly property bool hasMicrophone: source !== null && source.ready && source.audio !== null
  readonly property bool microphoneMuted: hasMicrophone && source.audio.muted

  function setVolume(percent) {
    if (!hasSound) return
    sink.audio.muted = false
    sink.audio.volume = Math.max(0, Math.min(100, percent)) / 100
  }
  function toggleMute() { if (hasSound) sink.audio.muted = !sink.audio.muted }
  function command(line) {
    Quickshell.execDetached(["sh", "-c", "PATH=\"$1:$PATH\"; exec $2", "sh", Quickshell.shellPath("../bin/console"), line])
  }

  // DDC monitors answer slowly and overlapping calls are dropped, so only the
  // latest value is sent, once the previous call ends.
  property int brightness: -1
  property int wanted: -1
  function setBrightness(percent) {
    if (brightness < 0) return
    brightness = wanted = Math.max(1, Math.min(100, percent))
    applyBrightness()
  }
  function applyBrightness() {
    if (wanted < 0 || dimmer.running) return
    dimmer.command = ["omarchy-brightness-display", "--no-osd", wanted + "%"]
    wanted = -1
    dimmer.running = true
  }
  Process { id: dimmer; onExited: root.applyBrightness() }
  Process {
    running: true
    command: ["omarchy-brightness-display"]
    stdout: StdioCollector {
      onStreamFinished: { var found = parseInt(text); if (!isNaN(found)) root.brightness = found }
    }
  }
  FileView {
    id: changes
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omachine-osd.json"
    watchChanges: true
    printErrors: false
    onFileChanged: { fresh = true; reload() }
    property bool fresh: false
    onLoaded: {
      if (!fresh) return
      try {
        const state = JSON.parse(text())
        if (state.icon === "brightness" && state.value !== "") root.brightness = Number(state.value)
      } catch (error) {}
    }
  }

  readonly property var player: {
    var players = Mpris.players.values
    return players.find(one => one.isPlaying) || players[0] || null
  }

  readonly property var items: [
    { id: "volume", shown: hasSound }, { id: "brightness", shown: brightness >= 0 },
    { id: "microphone", shown: hasMicrophone }, { id: "output", shown: hasSound },
    { id: "previous", shown: player !== null }, { id: "play", shown: player !== null }, { id: "next", shown: player !== null },
    { id: "screenshot", shown: true }
  ].filter(item => item.shown).map(item => item.id)
  onItemsChanged: index = Math.max(0, Math.min(index, items.length - 1))
  readonly property string current: items[index] || ""

  function step(action, amount) {
    if (action === "volume") setVolume(volume + amount)
    else if (brightness + amount < 5) setBrightness(brightness + (amount > 0 ? 1 : -1))
    else setBrightness(brightness + amount)
  }

  function run(id) {
    var at = items.indexOf(id)
    if (at >= 0) index = at
    if (id === "volume" || id === "brightness") adjusting = !adjusting
    else if (id === "microphone") source.audio.muted = !source.audio.muted
    else if (id === "output") command("omarchy-audio-output-switch")
    else if (id === "previous") player.previous()
    else if (id === "play") player.togglePlaying()
    else if (id === "next") player.next()
    else if (id === "screenshot") Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-screenshot"), "--from-tools"])
  }

  function input(action) {
    if (action === "left" || action === "right") {
      const way = action === "left" ? -1 : 1
      if (adjusting) step(current, way * 5)
      else index = Math.max(0, Math.min(items.length - 1, index + way))
    } else if (action === "accept") run(current)
  }

  Rectangle {
    readonly property Item target: {
      var all = row.children
      for (let i = 0; i < all.length; i++) if (all[i].name === root.current) return all[i]
      return null
    }
    x: row.x + (target ? target.x : 0)
    y: row.y
    width: target ? target.width : 0
    height: row.height
    radius: Theme.rounding
    color: root.adjusting ? Qt.alpha(Theme.accent, 0.22) : Theme.selection
    border.width: Theme.px(2)
    border.color: Theme.accent
    opacity: root.focused ? 1 : 0
    Behavior on color { ColorAnimation { duration: Theme.duration(140) } }
    Behavior on opacity { NumberAnimation { duration: Theme.duration(140) } }
    Behavior on x { enabled: root.focused; NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
    Behavior on width { enabled: root.focused; NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
  }

  Row {
    id: row
    anchors.verticalCenter: parent.verticalCenter
    height: Theme.px(44)
    spacing: Theme.px(8)

    ControlSlider {
      name: "volume"
      visible: root.hasSound
      icon: Icons.volume(root.volume, root.muted)
      value: root.volume
      dimmed: root.muted
      narrow: root.narrow
      keys: Gamepad.connected ? ["LT", "RT"] : []
      onPicked: percent => { root.index = root.items.indexOf("volume"); root.setVolume(percent) }
      onIconPressed: root.toggleMute()
    }
    ControlSlider {
      name: "brightness"
      visible: root.brightness >= 0
      icon: Icons.named("brightness")
      value: Math.max(0, root.brightness)
      narrow: root.narrow
      keys: Gamepad.connected ? ["LB", "RB"] : []
      onPicked: percent => { root.index = root.items.indexOf("brightness"); root.setBrightness(percent) }
    }
    ControlButton {
      name: "microphone"
      visible: root.hasMicrophone
      icon: Icons.named(root.microphoneMuted ? "microphone-muted" : "microphone")
      text: root.microphoneMuted ? I18n.t("tools.microphoneOff") : I18n.t("tools.microphoneOn")
      iconColor: root.microphoneMuted ? Theme.alert : Theme.strong
      onPressed: root.run(name)
    }
    ControlButton {
      name: "output"
      selected: root.focused && root.current === name
      visible: root.hasSound
      icon: Icons.named("output")
      textWidth: Theme.px(root.narrow ? 70 : 130)
      text: root.sink ? root.sink.nickname || root.sink.description || I18n.t("tools.output") : ""
      onPressed: root.run(name)
    }
    ControlButton { name: "previous"; visible: root.player !== null; icon: Icons.named("media-previous"); onPressed: root.run(name) }
    ControlButton {
      name: "play"
      selected: root.focused && root.current === name
      visible: root.player !== null
      icon: Icons.named(root.player && root.player.isPlaying ? "media-pause" : "media-play")
      textWidth: Theme.px(root.narrow ? 70 : 130)
      text: root.player ? String(root.player.trackTitle || root.player.identity).slice(0, 200) : ""
      onPressed: root.run(name)
    }
    ControlButton { name: "next"; visible: root.player !== null; icon: Icons.named("media-next"); onPressed: root.run(name) }
    ControlButton { name: "screenshot"; icon: Icons.named("screenshot"); onPressed: root.run(name) }
  }
}
