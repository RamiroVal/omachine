import QtQuick

// A new version, with what it brings.
Item {
  id: root

  property var update: null
  property bool opened: false
  property int index: 0
  readonly property var choices: [
    { name: "install", shown: update !== null && update.installable === true },
    { name: "later", shown: true },
    { name: "skip", shown: true }
  ].filter(choice => choice.shown).map(choice => choice.name)
  readonly property var labels: ({ install: "update.install", later: "update.later", skip: "update.skip" })
  signal picked(string choice)

  function open(found) {
    update = found
    index = 0
    glide.stop()
    scroller.contentY = 0
    opened = true
  }
  function pick(choice) { Sounds.play(choice === "later" ? "back" : "accept"); opened = false; picked(choice) }
  readonly property alias position: scroller.contentY
  readonly property real most: Math.max(0, scroller.contentHeight - scroller.height)
  function scroll(rows) {
    const from = glide.running ? glide.to : scroller.contentY
    glide.to = Math.max(0, Math.min(most, from + rows * Theme.px(60)))
    glide.restart()
  }

  function input(action) {
    if (action === "left") index = Math.max(0, index - 1)
    else if (action === "right") index = Math.min(choices.length - 1, index + 1)
    else if (action === "up") scroll(-1)
    else if (action === "down") scroll(1)
    else if (action === "accept") pick(choices[index])
    else if (action === "back") pick("later")
  }

  // The notes come from outside, so they are never read as rich text, only as lines.
  function linesOf(notes) {
    return String(notes || "").split(/\r?\n/).filter(line => line.trim() !== "").slice(0, 200).map(function(line) {
      const text = line.trim().replace(/\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/\*\*|`/g, "")
      return { heading: /^#+ /.test(text), item: /^[-*] /.test(text), text: text.replace(/^(#+|[-*]) /, "") }
    })
  }

  opacity: opened ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Theme.duration(root.opened ? 180 : 120); easing.type: Easing.OutCubic } }

  Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.light ? "#000000" : Theme.background, Theme.light ? 0.3 : 0.65) }
  MouseArea { anchors.fill: parent; enabled: root.opened; onWheel: {} }

  Rectangle {
    anchors.centerIn: parent
    scale: root.opened ? 1 : 0.96
    Behavior on scale { NumberAnimation { duration: Theme.duration(180); easing.type: Easing.OutCubic } }
    width: Math.min(parent.width - Theme.px(48), Theme.px(820))
    height: Math.min(parent.height - Theme.px(80), heading.height + scroller.contentHeight + buttons.height + Theme.px(88))
    color: Theme.background
    radius: Theme.rounding
    border.width: Theme.px(2)
    border.color: Theme.accent

    Column {
      id: heading
      anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(24) }
      spacing: Theme.px(4)
      Label {
        width: parent.width
        text: root.update ? I18n.t("update.available", root.update.version) : ""
        size: 24
        font.bold: true
        wrapMode: Text.Wrap
      }
      Label { text: root.update ? I18n.t("update.current", root.update.current) : ""; size: 15; color: Theme.text }
    }

    Flickable {
      id: scroller
      anchors { left: parent.left; right: parent.right; top: heading.bottom; bottom: buttons.top; margins: Theme.px(24); topMargin: Theme.px(20); bottomMargin: Theme.px(20) }
      contentHeight: lines.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      onMovementStarted: glide.stop()
      NumberAnimation { id: glide; target: scroller; property: "contentY"; duration: Theme.duration(140); easing.type: Easing.OutCubic }
      Column {
        id: lines
        width: scroller.width - Theme.px(16)
        spacing: Theme.px(8)
        Repeater {
          model: root.linesOf(root.update ? root.update.notes : "")
          Row {
            id: line
            required property var modelData
            required property int index
            width: lines.width
            topPadding: modelData.heading && index > 0 ? Theme.px(10) : 0
            spacing: Theme.px(10)
            Label { id: dot; visible: line.modelData.item; text: "·"; size: 16; color: Theme.accent }
            Label {
              width: line.width - (dot.visible ? dot.width + line.spacing : 0)
              text: line.modelData.text
              size: line.modelData.heading ? 17 : 16
              font.bold: line.modelData.heading
              color: line.modelData.heading ? Theme.accent : Theme.strong
              wrapMode: Text.Wrap
            }
          }
        }
      }
    }
    Rectangle {
      anchors { right: parent.right; rightMargin: Theme.px(16) }
      visible: scroller.contentHeight > scroller.height
      y: scroller.y + scroller.visibleArea.yPosition * scroller.height
      width: Theme.px(4)
      height: scroller.visibleArea.heightRatio * scroller.height
      radius: Theme.rounding
      color: Theme.line
    }

    Row {
      id: buttons
      anchors { left: parent.left; bottom: parent.bottom; margins: Theme.px(24) }
      spacing: Theme.px(12)
      Repeater {
        model: root.choices
        Rectangle {
          id: button
          required property string modelData
          required property int index
          readonly property bool current: root.index === index
          width: caption.implicitWidth + Theme.px(32)
          height: Theme.px(44)
          radius: Theme.rounding
          color: current ? Theme.selection : "transparent"
          border.width: Theme.px(2)
          border.color: current ? Theme.accent : Theme.line
          Label { id: caption; anchors.centerIn: parent; text: I18n.t(root.labels[button.modelData]); size: 16; color: button.current ? Theme.accent : Theme.strong }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.index = button.index; root.pick(button.modelData) } }
        }
      }
    }
  }
}
