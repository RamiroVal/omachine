import QtQuick

Item {
  id: root

  property bool opened: false
  property var heading: ""
  readonly property string title: typeof heading === "function" ? heading() : heading
  property var build: null
  property int index: 0
  readonly property var entries: opened && build ? build() : []

  function open(name, builder) {
    heading = name
    index = 0
    build = builder
    opened = true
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
    else if (action === "back" || action === "menu" || action === "options") opened = false
  }

  property var shownEntries: []
  onEntriesChanged: if (opened) shownEntries = entries

  opacity: opened ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Theme.duration(root.opened ? 180 : 120); easing.type: Easing.OutCubic } }

  Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.light ? "#000000" : Theme.bar, Theme.light ? 0.45 : 0.8) }
  MouseArea { anchors.fill: parent; enabled: root.opened; onClicked: root.opened = false; onWheel: {} }

  Rectangle {
    anchors.centerIn: parent
    scale: root.opened ? 1 : 0.96
    Behavior on scale { NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
    width: Theme.px(560)
    height: list.implicitHeight + Theme.px(48)
    color: Theme.background
    radius: Theme.rounding
    border.width: Theme.px(2)
    border.color: Theme.accent
    MouseArea { anchors.fill: parent }

    Rectangle {
      id: mark
      readonly property Item target: rows.count > root.index ? rows.itemAt(root.index) : null
      x: list.x
      y: list.y + (target ? target.y : 0)
      width: list.width
      height: Theme.px(48)
      radius: Theme.rounding
      color: Theme.accent
      Behavior on y { enabled: root.visible; NumberAnimation { duration: Theme.duration(160); easing.type: Easing.OutCubic } }
    }

    Column {
      id: list
      anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(24) }
      Label {
        width: parent.width
        bottomPadding: Theme.px(16)
        text: root.title
        size: 24
        font.bold: true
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
          height: Theme.px(48)
          Label {
            anchors { left: parent.left; leftMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
            text: row.entry.label || ""
            font.bold: row.current
            color: row.current ? Theme.accentText : Theme.strong
            Behavior on color { ColorAnimation { duration: Theme.duration(160) } }
          }
          Label {
            anchors { right: parent.right; rightMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
            text: row.entry.value || ""
            color: row.current ? Theme.accentText : Theme.text
            Behavior on color { ColorAnimation { duration: Theme.duration(160) } }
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
