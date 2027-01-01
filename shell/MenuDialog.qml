import QtQuick

Item {
  id: root

  property bool opened: false
  property var heading: ""
  readonly property string title: typeof heading === "function" ? heading() : heading
  property var build: null
  property int index: 0
  property var previous: []
  readonly property var entries: opened && build ? build() : []

  function open(name, builder) {
    previous = opened ? previous.concat([{ heading: heading, build: build, index: index }]) : []
    heading = name
    index = 0
    build = builder
    opened = true
  }

  function back() {
    if (previous.length === 0) { opened = false; return }
    const menu = previous[previous.length - 1]
    previous = previous.slice(0, -1)
    heading = menu.heading
    build = menu.build
    index = Math.min(menu.index, entries.length - 1)
  }

  function run(entry) {
    if (!entry) return
    Sounds.play("accept")
    if (!entry.keepOpen) opened = false
    entry.run()
  }

  function input(action) {
    if (action === "up") index = Math.max(0, index - 1)
    else if (action === "down") index = Math.min(entries.length - 1, index + 1)
    else if (action === "accept") run(entries[index])
    else if (action === "back") back()
    else if (action === "menu" || action === "options") opened = false
  }

  property var shownEntries: []
  // As tall as Omarchy's rows, unless there are too many to leave the bars in sight.
  readonly property real rowHeight: {
    var room = height - Theme.px(2 * 64 + 48) - caption.height
    return Math.floor(Math.max(Theme.px(32), Math.min(Theme.px(52), room / Math.max(1, shownEntries.length))))
  }
  readonly property bool hasIcons: shownEntries.some(function(entry) { return entry.icon !== undefined })
  onEntriesChanged: if (opened) shownEntries = entries

  opacity: opened ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Theme.duration(root.opened ? 180 : 120); easing.type: Easing.OutCubic } }

  Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.light ? "#000000" : Theme.background, Theme.light ? 0.3 : 0.65) }
  MouseArea { anchors.fill: parent; enabled: root.opened; onClicked: root.opened = false; onWheel: {} }

  Rectangle {
    anchors.centerIn: parent
    scale: root.opened ? 1 : 0.96
    Behavior on scale { NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
    width: Theme.px(600)
    height: list.implicitHeight + Theme.px(48)
    color: Theme.background
    radius: Theme.rounding
    border.width: Theme.px(2)
    border.color: Theme.text
    MouseArea { anchors.fill: parent }

    Rectangle {
      id: mark
      readonly property Item target: rows.count > root.index ? rows.itemAt(root.index) : null
      x: list.x
      y: list.y + (target ? target.y : 0)
      width: list.width
      height: target ? target.height : 0
      radius: Theme.rounding
      color: Theme.cursorFill
      Behavior on y { enabled: root.visible; NumberAnimation { duration: Theme.duration(160); easing.type: Easing.OutCubic } }
    }

    Column {
      id: list
      anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(24) }
      Label {
        id: caption
        width: parent.width
        bottomPadding: Theme.px(16)
        text: root.title
        size: 20
        color: root.hasIcons ? Theme.text : Theme.strong
        wrapMode: Text.Wrap
      }
      Repeater {
        id: rows
        model: root.shownEntries.length
        Item {
          id: row
          required property int index
          readonly property var entry: root.shownEntries[index] || ({})
          readonly property bool current: root.index === index
          width: list.width
          height: root.rowHeight
          Label {
            anchors { horizontalCenter: parent.left; horizontalCenterOffset: Theme.px(30); verticalCenter: parent.verticalCenter }
            visible: root.hasIcons
            text: Icons.named(row.entry.icon || "")
            size: 20
            color: row.current ? Theme.accent : Theme.text
            Behavior on color { ColorAnimation { duration: Theme.duration(160) } }
          }
          Label {
            anchors { left: parent.left; leftMargin: Theme.px(root.hasIcons ? 56 : 16); verticalCenter: parent.verticalCenter }
            text: row.entry.label || ""
            color: row.current ? Theme.accent : Theme.strong
            Behavior on color { ColorAnimation { duration: Theme.duration(160) } }
          }
          Label {
            anchors { right: toggle.visible ? toggle.left : more.visible ? more.left : parent.right; rightMargin: Theme.px(more.visible ? 10 : 16); verticalCenter: parent.verticalCenter }
            text: row.entry.value || ""
            color: Theme.text
          }
          Label {
            id: more
            anchors { right: parent.right; rightMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
            visible: row.entry.more === true
            text: "›"
            color: row.current ? Theme.accent : Theme.text
            opacity: 0.6
          }
          Switch {
            id: toggle
            anchors { right: parent.right; rightMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
            visible: row.entry.on !== undefined
            on: row.entry.on === true
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.index = row.index; root.run(row.entry) }
          }
        }
      }
    }
  }
}
