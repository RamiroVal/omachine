import QtQuick

Item {
  id: root

  signal optionsRequested(var download)

  property string held: ""
  readonly property var shown: {
    if (!arranging) return Store.queue
    var rest = Store.queue.filter(function(download) { return order.indexOf(download.id) < 0 })
    return order.map(find).filter(function(download) { return download }).concat(rest)
  }
  readonly property int index: Math.max(0, shown.findIndex(function(download) { return download.id === held }))
  readonly property var download: shown[index] || null
  function find(id) { return Store.queue.find(function(download) { return download.id === id }) || null }
  readonly property var game: download ? download.game : null
  readonly property bool running: Store.queue.some(function(download) { return download.state === "active" })
  readonly property string action: !download || download.state === "starting" ? ""
    : download.state === "active" ? I18n.t("download.pause")
    : download.state === "paused" ? I18n.t("download.resume") : I18n.t("download.first")
  property bool arranging: false
  property var order: []
  property string lifted: ""
  property int liftedFrom: 0

  readonly property var hints: arranging ? [
    [["A"], I18n.t(lifted ? "download.drop" : "download.take")], [["B"], I18n.t(lifted ? "common.cancel" : "download.arranged")]
  ] : (action ? [[["A"], action], [["X"], I18n.t("game.options")]] : []).concat([
    [["Y"], I18n.t(running ? "download.pauseAll" : "download.resumeAll")],
    [["LB", "RB"], I18n.t("hint.section")]
  ]).concat(Store.inLine().length > 1 ? [[["LT", "RT"], I18n.t("download.move")]] : []).concat([
    [["Menu"], I18n.t("menu.title")], [["B"], I18n.t("common.back")]
  ])

  function hold(index) { if (shown[index]) held = shown[index].id }

  function arrange() {
    var line = Store.inLine().map(function(download) { return download.id })
    if (line.length < 2) return
    order = line
    if (line.indexOf(held) < 0) held = line[0]
    arranging = true
    Sounds.play("open")
  }
  function finish() {
    if (!arranging) return
    var ids = order
    lifted = ""
    arranging = false
    Store.arrangeDownloads(ids)
  }
  function place(to) {
    var next = order.slice(), from = next.indexOf(held)
    if (from < 0 || to < 0 || to >= next.length || to === from) return
    next.splice(to, 0, next.splice(from, 1)[0])
    order = next
    Sounds.play("move")
  }
  function lift() {
    if (lifted === "") liftedFrom = order.indexOf(held)
    lifted = lifted === "" ? held : ""
    Sounds.play("accept")
  }
  // Steam only orders what is waiting: the paused ones stay where they are.
  function inputArranging(action) {
    var at = order.indexOf(held), step = action === "up" ? -1 : action === "down" ? 1 : 0
    if (step !== 0) {
      if (lifted) place(at + step)
      else if (at + step >= 0 && at + step < order.length) { held = order[at + step]; Sounds.play("move") }
    }
    else if (action === "accept") lift()
    else if (action === "back" && lifted) { place(liftedFrom); lifted = ""; Sounds.play("back") }
    else if (action === "back" || action === "prevLetter" || action === "nextLetter") { finish(); Sounds.play("back") }
  }
  onVisibleChanged: if (!visible) finish()
  Connections {
    target: Store
    function onQueueChanged() {
      if (!root.arranging) return
      root.order = root.order.filter(function(id) { return root.find(id) })
      if (root.lifted && !root.find(root.lifted)) root.lifted = ""
      if (root.order.length < 2) root.finish()
      else if (root.order.indexOf(root.held) < 0) root.held = root.order[0]
    }
  }

  // Moves the rows instead of drawing them again, so they can slide into place.
  ListModel { id: rows }
  function lineRows() {
    var ids = shown.map(function(download) { return download.id })
    for (let i = rows.count - 1; i >= 0; i--) if (ids.indexOf(rows.get(i).key) < 0) rows.remove(i)
    ids.forEach(function(id, to) {
      let from = to
      for (; from < rows.count; from++) if (rows.get(from).key === id) break
      if (from >= rows.count) rows.insert(to, { key: id })
      else if (from !== to) rows.move(from, to, 1)
    })
    list.currentIndex = index
  }
  onShownChanged: Qt.callLater(lineRows)
  onIndexChanged: list.currentIndex = index
  Component.onCompleted: lineRows()

  function input(action) {
    if (!download) return
    if (arranging) { inputArranging(action); return }
    if (action === "up") hold(index - 1)
    else if (action === "down") hold(index + 1)
    else if (action === "accept") toggle()
    else if (action === "discard") toggleAll()
    else if (action === "prevLetter" || action === "nextLetter") arrange()
  }

  function toggle() {
    if (download.state === "starting") return
    held = download.id
    Sounds.play("accept")
    if (download.state === "active") Store.pauseDownload(download)
    else Store.downloadFirst(download)
  }

  function toggleAll() {
    Sounds.play("accept")
    if (running) Store.stopDownloads()
    else Store.resumeDownloads()
  }

  Label {
    id: total
    x: Theme.px(24)
    y: Theme.px(64)
    text: I18n.tn("download.count", Store.queue.length) + (root.arranging ? "  ·  " + I18n.t("download.move") : "")
    size: 24
    font.bold: true
  }

  ListView {
    id: list
    anchors { left: parent.left; right: parent.right; top: total.bottom; bottom: parent.bottom; margins: Theme.px(24); bottomMargin: Theme.px(56) }
    clip: true
    spacing: Theme.px(12)
    boundsBehavior: Flickable.StopAtBounds
    model: rows
    moveDisplaced: Transition { NumberAnimation { property: "y"; duration: Theme.duration(180); easing.type: Easing.OutCubic } }
    move: Transition { NumberAnimation { property: "y"; duration: Theme.duration(180); easing.type: Easing.OutCubic } }
    highlightMoveDuration: Theme.duration(180)
    highlightResizeDuration: 0
    // While arranging, each row shows by itself whether it is the current one.
    highlight: Rectangle {
      z: 2
      visible: !root.arranging
      radius: Theme.rounding
      color: Theme.cursorFill
      border.width: Theme.px(2)
      border.color: Theme.accent
    }
    delegate: Rectangle {
      id: row
      required property int index
      required property string key
      readonly property var download: root.find(key)
      readonly property bool current: root.download !== null && root.download.id === key
      readonly property bool lifted: root.lifted === key
      readonly property bool resting: root.arranging && !lifted
      z: lifted ? 1 : 0
      scale: resting ? 0.97 : 1
      opacity: !resting ? 1 : current ? 0.75 : 0.45
      Behavior on scale { NumberAnimation { duration: Theme.duration(160); easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: Theme.duration(160); easing.type: Easing.OutCubic } }
      readonly property bool active: download !== null && download.state === "active"
      width: ListView.view.width
      height: Theme.px(112)
      radius: Theme.rounding
      readonly property bool marked: root.arranging && current
      color: marked ? Theme.raised : Theme.bar
      border.width: Theme.px(2)
      border.color: marked ? Theme.accent : Theme.line

      Rectangle {
        id: cover
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: Theme.px(8) }
        width: height * 2 / 3
        color: Theme.raised
        clip: true
        Placeholder { anchors.fill: parent; game: row.download ? row.download.game : null; visible: art.status !== Image.Ready }
        Image {
          id: art
          anchors.fill: parent
          asynchronous: true
          fillMode: Image.PreserveAspectCrop
          mipmap: true
          sourceSize.height: Theme.px(192)
          source: row.download && row.download.game.cover ? "file://" + row.download.game.cover : ""
        }
      }
      Label {
        id: title
        anchors { left: cover.right; right: percent.left; top: parent.top; margins: Theme.px(16) }
        text: row.download ? row.download.game.title : ""
        size: 20
        font.bold: true
        elide: Text.ElideRight
      }
      Label {
        id: percent
        anchors { right: parent.right; top: parent.top; margins: Theme.px(16) }
        text: row.download && (row.download.total > 0 || !row.download.update) ? Store.percentOf(row.download) + "%" : ""
        size: 20
        font.bold: true
        color: row.active ? Theme.accent : Theme.text
      }
      Rectangle {
        id: track
        anchors { left: title.left; right: parent.right; rightMargin: Theme.px(16); top: title.bottom; topMargin: Theme.px(10) }
        height: Theme.px(8)
        radius: Theme.rounding > 0 ? height / 2 : 0
        color: Qt.alpha(Theme.text, 0.2)
        Rectangle {
          width: row.download ? parent.width * Store.percentOf(row.download) / 100 : 0
          height: parent.height
          radius: parent.radius
          color: row.active ? Theme.accent : Theme.text
          Behavior on width { NumberAnimation { duration: Theme.duration(300); easing.type: Easing.OutCubic } }
        }
      }
      Label {
        anchors { left: title.left; top: track.bottom; topMargin: Theme.px(8) }
        text: row.download ? Store.progressText(row.download) : ""
        size: 15
        color: row.active ? Theme.strong : Theme.text
      }
      Label {
        anchors { right: track.right; top: track.bottom; topMargin: Theme.px(8) }
        text: {
          if (!row.download || !row.download.total) return ""
          var folder = Store.folders.find(function(folder) { return folder.index === row.download.folder })
          var gigabyte = 1024 * 1024 * 1024
          return I18n.t("download.size", Store.gigabytes(row.download.done / gigabyte) || "0 MB", Store.gigabytes(row.download.total / gigabyte))
            + (folder && Store.folders.length > 1 ? "  ·  " + Store.folderName(folder) : "")
        }
        size: 15
        color: Theme.text
      }
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
          if (root.arranging) {
            if (root.order.indexOf(row.key) < 0) return
            if (root.lifted) root.place(root.order.indexOf(row.key))
            else root.held = row.key
            root.lift()
            return
          }
          var again = row.current
          root.hold(row.index)
          if (mouse.button === Qt.RightButton) root.optionsRequested(row.download)
          else if (again) root.toggle()
          else Sounds.play("move")
        }
      }
    }
  }
}
