import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Rectangle {
  id: root

  signal closeRequested()
  property var dialog: null
  property bool searching: false
  property int index: 0
  property bool onControls: false
  // The gamepad's way to the search: left of the first app, and then the letters.
  property bool onField: false
  property bool typing: false
  property var keyboard: null
  property alias query: search.text
  readonly property bool amongApps: !onControls && !onField

  color: Theme.bar
  property bool shown: false
  onShownChanged: { typing = false; onField = false }
  property real hiddenPart: shown ? 0 : 1
  signal hidden()
  transform: Translate { y: root.hiddenPart * root.height }
  Behavior on hiddenPart {
    NumberAnimation {
      duration: Theme.duration(240)
      easing.type: Easing.OutCubic
      onRunningChanged: if (!running && !root.shown) root.hidden()
    }
  }
  Rectangle { width: parent.width; height: Math.max(1, Theme.px(1)); color: Theme.line }

  property var windows: []
  property bool surveyed: false
  function survey() { if (surveyor.running) again.restart(); else surveyor.running = true }
  Timer { id: again; interval: 80; onTriggered: root.survey() }
  Process {
    id: surveyor
    running: true
    command: ["hyprctl", "repl", "return omachine.windows()"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.windows = text.split("\n").map(line => line.trim().split("\t")).filter(part => part.length >= 3 && /^(0x)?[0-9a-f]+$/i.test(part[0]))
          .map(part => ({ address: part[0], place: part[1], name: part[2].toLowerCase(), app: part[3] || "" }))
        if (root.opening !== "" && root.windows.some(window => window.app === root.opening)) root.opening = ""
        if (root.surveyed) return
        root.surveyed = true
        root.searching = !root.windows.some(window => window.place === "open")
        if (root.searching) search.forceActiveFocus()
      }
    }
  }
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (["openwindow", "closewindow", "movewindow"].indexOf(event.name) >= 0) again.restart()
    }
  }

  property string opening: ""
  Timer { interval: 15000; running: root.opening !== ""; onTriggered: root.opening = "" }

  function slug(app) { return app.id.replace(/[^A-Za-z0-9_.]/g, "_") }
  readonly property var terminalApps: DesktopEntries.applications.values.filter(app => app.runInTerminal).map(slug)
  function windowsOf(app) {
    var id = slug(app), names = [app.id.toLowerCase(), String(app.startupClass || "").toLowerCase()]
    return windows.filter(function(window) {
      if (window.app === id) return true
      if (terminalApps.indexOf(window.app) >= 0 || window.name === "") return false
      return names.indexOf(window.name) >= 0 || (app.runInTerminal && window.name.endsWith("." + names[0]))
    })
  }
  function placeOf(app) {
    var own = windowsOf(app)
    return own.some(window => window.place === "open") ? "open"
      : own.some(window => window.place === "minimized") ? "minimized" : ""
  }

  FileView {
    id: history
    path: Quickshell.env("HOME") + "/.config/omachine/tools.json"
    blockLoading: true
    blockWrites: true
    printErrors: false
  }
  property var used: []
  FileView {
    path: Quickshell.env("HOME") + "/.config/omachine/config.json"
    blockLoading: true
    printErrors: false
    Component.onCompleted: {
      var stored = I18n.parse(text())
      Sounds.enabled = stored.sounds !== false
      I18n.chosen = stored.language || ""
    }
  }
  Component.onCompleted: { try { used = JSON.parse(history.text()) } catch (error) { used = [] } }

  function rank(app) {
    var at = used.indexOf(app.id)
    if (at >= 0) return at - 100
    var kinds = ["WebBrowser", "InstantMessaging", "Chat", "Music", "Player", "TerminalEmulator", "FileManager"]
    for (var i = 0; i < kinds.length; i++) if (app.categories.indexOf(kinds[i]) >= 0) return i
    return 100
  }
  function plain(text) { return String(text || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }

  readonly property var apps: {
    var wanted = plain(search.text)
    return DesktopEntries.applications.values.filter(function(app) {
      return !app.noDisplay && (wanted === "" || plain(app.name).indexOf(wanted) >= 0 || plain(app.genericName).indexOf(wanted) >= 0)
    }).sort(function(a, b) { return rank(a) - rank(b) || a.name.localeCompare(b.name) })
  }
  onAppsChanged: index = 0

  function toggle(app) {
    if (!app) return
    var own = windowsOf(app), place = placeOf(app)
    if (place === "open") {
      tell("minimize", own.filter(window => window.place === "open"))
      return
    }
    if (own.length === 0 && opening === slug(app)) return
    used = [app.id].concat(used.filter(id => id !== app.id)).slice(0, 8)
    history.setText(JSON.stringify(used) + "\n")
    searching = false
    search.text = ""
    if (own.length > 0) {
      tell("bring", place === "minimized" ? own.filter(window => window.place === place) : own.slice(0, 1))
      return
    }
    opening = slug(app)
    Quickshell.execDetached([Quickshell.shellPath("../bin/omachine-tools"), "open", app.id + ".desktop"])
  }
  function startTyping() {
    onControls = false
    onField = true
    if (!Gamepad.connected || !keyboard) { searching = true; search.forceActiveFocus(); return }
    keyboard.start()
    typing = true
  }
  // With something written it goes to what was found.
  function stopTyping() {
    typing = false
    onField = query === ""
  }
  function closable(app) { return app ? windowsOf(app).filter(window => window.place !== "elsewhere") : [] }
  function confirmClose(app) {
    if (!dialog || closable(app).length === 0) return
    Sounds.play("open")
    dialog.open(() => I18n.t("tools.closeQuestion", app.name), function() {
      return [
        { label: I18n.t("common.cancel"), run: function() {} },
        { label: I18n.t("common.close"), run: function() { root.tell("close", root.closable(app)) } }
      ]
    })
  }
  function tell(what, targets) {
    Quickshell.execDetached(["hyprctl", "eval", "omachine." + what + "({" + targets.map(window => "'" + window.address + "'").join(",") + "})"])
  }

  function input(action) {
    if (!shown) return
    var state = () => [index, onControls, onField, typing, controls.index, controls.volume, controls.brightness].join()
    var before = state()
    if (dialog && dialog.opened && action !== "tools" && action !== "close") {
      var entry = dialog.index
      dialog.input(action)
      if (!dialog.opened && action !== "accept") Sounds.play("back")
      else if (dialog.index !== entry) Sounds.play("move")
      return
    }
    var letter = action.replace(/^\+/, "")
    if (typing && ["up", "down", "left", "right", "accept", "options", "discard", "menu", "back"].indexOf(letter) >= 0) {
      keyboard.input(letter)
      return
    }
    act(action)
    if (action === "accept") Sounds.play("accept")
    else if (state() !== before) Sounds.play("move")
  }

  function act(action) {
    if (action.startsWith("+")) action = action.slice(1)
    if (action === "prevLetter" || action === "nextLetter") controls.step("volume", action === "nextLetter" ? 5 : -5)
    else if (action === "prevTab" || action === "nextTab") controls.step("brightness", action === "nextTab" ? 5 : -5)
    else if (action === "options") controls.toggleMute()
    else if (action === "discard") { if (amongApps) confirmClose(apps[index]) }
    else if (action === "tools" || action === "close") closeRequested()
    else if (action === "search") startTyping()
    else if (action === "back") {
      if (controls.adjusting) controls.adjusting = false
      else if (query !== "") query = ""
      else closeRequested()
    }
    else if (action === "up") { onControls = controls.items.length > 0; if (onControls) onField = false }
    else if (action === "down") onControls = false
    else if (onControls) controls.input(action)
    else if (onField) { if (action === "accept") startTyping(); else if (action === "right" && apps.length > 0) onField = false }
    else if (action === "left") { if (index > 0) index--; else onField = true }
    else if (action === "right") index = Math.min(apps.length - 1, index + 1)
    else if (action === "accept") toggle(apps[index])
  }

  Controls {
    id: controls
    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: Theme.px(8); topMargin: Theme.px(6) }
    height: Theme.px(54)
    focused: root.onControls
    narrow: root.width < Theme.px(1240)
  }

  Rectangle {
    id: field
    anchors { left: parent.left; leftMargin: Theme.px(20); verticalCenter: row.verticalCenter }
    width: Theme.px(230)
    height: Theme.px(44)
    radius: Theme.rounding
    color: root.onField && !root.typing ? Theme.selection : Theme.background
    border.width: Theme.px(2)
    border.color: root.searching || root.onField || root.typing ? Theme.accent : Theme.line
    Label {
      anchors { left: parent.left; leftMargin: Theme.px(14); verticalCenter: parent.verticalCenter }
      visible: search.text === ""
      text: I18n.t("tools.search")
      size: 15
      color: Theme.text
    }
    TextInput {
      id: search
      anchors { fill: parent; leftMargin: Theme.px(14); rightMargin: Theme.px(14) }
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      onTextChanged: { root.onControls = false; if (!root.typing) root.onField = false }
      color: Theme.strong
      selectionColor: Theme.selection
      font.family: Theme.font
      font.pixelSize: Theme.px(15)
      Keys.onPressed: function(event) {
        var action = ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Return]: "accept",
          [Qt.Key_Enter]: "accept", [Qt.Key_Escape]: "back", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Tab]: "right", [Qt.Key_Backtab]: "left" })[event.key]
        if (event.key === Qt.Key_Delete && search.text === "") action = "discard"
        if (!action) return
        event.accepted = true
        root.input(action)
      }
    }
    Rectangle {
      visible: root.typing && !search.cursorVisible
      x: search.x + Math.min(search.width - width, search.cursorRectangle.x)
      anchors.verticalCenter: parent.verticalCenter
      width: Theme.px(2)
      height: Theme.px(20)
      color: Theme.accent
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.IBeamCursor
      onPressed: { root.searching = true; search.forceActiveFocus() }
    }
  }

  ListView {
    id: row
    anchors { left: field.right; right: parent.right; top: controls.bottom; bottom: parent.bottom; leftMargin: Theme.px(16); rightMargin: Theme.px(16) }
    orientation: ListView.Horizontal
    clip: true
    model: root.apps
    currentIndex: root.index

    // Leaves part of the next app in sight, so that it shows there is more.
    readonly property real step: Theme.px(92)
    function follow() {
      var peek = step / 2, from = (glide.running ? glide.to : contentX) - originX
      var left = root.index * step - (root.index > 0 ? peek : 0)
      var right = (root.index + 1) * step + (root.index < count - 1 ? peek : 0)
      var most = Math.max(0, count * step - width)
      var goal = Math.max(0, Math.min(most, Math.max(right - width, Math.min(left, from))))
      if (goal === from) return
      glide.to = originX + goal
      glide.restart()
    }
    onCurrentIndexChanged: follow()
    onCountChanged: follow()
    onWidthChanged: follow()
    onMovementStarted: glide.stop()
    NumberAnimation { id: glide; target: row; property: "contentX"; duration: Theme.duration(220); easing.type: Easing.OutCubic }

    highlightFollowsCurrentItem: false
    highlight: Item {
      x: row.originX + root.index * row.step
      width: row.step
      height: row.height
      Behavior on x { NumberAnimation { duration: Theme.duration(220); easing.type: Easing.OutCubic } }
      Rectangle {
        anchors { fill: parent; margins: Theme.px(6) }
        radius: Theme.rounding
        color: Theme.selection
        border.width: Theme.px(2)
        border.color: Theme.accent
        opacity: root.amongApps ? 1 : 0.35
        Behavior on opacity { NumberAnimation { duration: Theme.duration(140) } }
      }
    }
    boundsBehavior: Flickable.StopAtBounds
    delegate: Item {
      id: tile
      required property var modelData
      required property int index
      readonly property bool current: root.index === index && root.amongApps
      readonly property string place: root.placeOf(modelData)
      readonly property bool opening: place === "" && root.opening === root.slug(modelData)
      width: row.step
      height: row.height
      Rectangle {
        anchors { fill: parent; margins: Theme.px(6) }
        radius: Theme.rounding
        color: Qt.alpha(Theme.accent, 0.22)
        opacity: tile.place === "open" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
      }
      Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.px(11) }
        width: Theme.px(tile.place === "open" ? 28 : 6)
        height: Theme.px(3)
        color: tile.place === "open" ? Theme.accent : Theme.text
        visible: tile.place !== "" || tile.opening
        Behavior on width { NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
        SequentialAnimation on opacity {
          running: tile.opening
          loops: Animation.Infinite
          alwaysRunToEnd: true
          NumberAnimation { to: 0.2; duration: 350 }
          NumberAnimation { to: 1; duration: 350 }
        }
      }
      Image {
        id: icon
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.px(16) }
        width: Theme.px(36)
        height: width
        sourceSize: Qt.size(width * 1.15, height * 1.15)
        scale: tile.current ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
        asynchronous: true
        source: Quickshell.iconPath(tile.modelData.icon, true)
      }
      Label {
        anchors.centerIn: icon
        visible: icon.status !== Image.Ready
        text: tile.modelData.name.charAt(0).toUpperCase()
        size: 26
        font.bold: true
        color: Theme.accent
      }
      Label {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(10); bottomMargin: Theme.px(17) }
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: tile.modelData.name
        size: 12
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function(mouse) {
          root.onControls = root.onField = root.typing = false
          root.index = tile.index
          if (mouse.button === Qt.RightButton) root.confirmClose(tile.modelData)
          else root.toggle(tile.modelData)
        }
      }
    }
    WheelHandler { onWheel: event => { glide.stop(); row.contentX = Math.max(0, Math.min(row.contentWidth - row.width, row.contentX - event.angleDelta.y)) } }
  }
  Label {
    anchors.centerIn: row
    visible: root.apps.length === 0
    text: I18n.t("tools.none")
    size: 15
    color: Theme.text
  }

  Row {
    id: hint
    readonly property real space: root.width - controls.contentWidth - (root.query !== "" ? Theme.px(90) : 0)
    readonly property bool closing: root.amongApps && root.closable(root.apps[root.index]).length > 0
    readonly property bool roomy: Gamepad.connected && space > Theme.px(closing ? 390 : 280)
    anchors { right: parent.right; rightMargin: Theme.px(20); verticalCenter: controls.verticalCenter }
    spacing: Theme.px(8)
    KeyCap { visible: hint.roomy && !root.typing; key: "X"; anchors.verticalCenter: parent.verticalCenter }
    Label { visible: hint.roomy && !root.typing; text: I18n.t("hint.mute") + "  "; size: 15; anchors.verticalCenter: parent.verticalCenter }
    KeyCap { visible: hint.closing && hint.space > Theme.px(260); key: Gamepad.connected ? "Y" : I18n.t("key.delete"); anchors.verticalCenter: parent.verticalCenter }
    Label { visible: hint.closing && hint.space > Theme.px(260); text: I18n.t("common.close") + "  "; size: 15; anchors.verticalCenter: parent.verticalCenter }
    KeyCap { key: Gamepad.connected ? "B" : "Super + S"; anchors.verticalCenter: parent.verticalCenter }
    Label { text: I18n.t(root.typing ? "common.cancel" : root.query !== "" ? "hint.clear" : "common.back"); size: 15; anchors.verticalCenter: parent.verticalCenter }
    TapHandler { onTapped: root.closeRequested() }
  }
}
