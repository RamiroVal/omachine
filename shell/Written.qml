import QtQuick

// What is being written, with each new letter fading in as the cursor moves on.
Item {
  id: root

  property string text: ""
  property real size: 20
  property string before: ""

  clip: true

  function shown(part) { return part.replace(/ /g, "\u00a0") }
  onTextChanged: {
    if (visible && text.length === before.length + 1 && text.startsWith(before)) arrive.restart()
    else arrive.complete()
    before = text
  }

  Item {
    id: line
    readonly property real end: written.implicitWidth + last.implicitWidth
    x: Math.min(0, root.width - end - cursor.width - Theme.px(2))
    height: parent.height
    Behavior on x { enabled: root.visible; NumberAnimation { duration: Theme.duration(120); easing.type: Easing.OutCubic } }

    Label { id: written; height: parent.height; verticalAlignment: Text.AlignVCenter; text: root.shown(root.text.slice(0, -1)); size: root.size }
    Label {
      id: last
      x: written.implicitWidth
      height: parent.height
      verticalAlignment: Text.AlignVCenter
      text: root.shown(root.text.slice(-1))
      size: root.size
      NumberAnimation { id: arrive; target: last; property: "opacity"; from: 0; to: 1; duration: Theme.duration(80); easing.type: Easing.OutCubic }
    }
    Rectangle {
      id: cursor
      x: line.end + Theme.px(1)
      anchors.verticalCenter: parent.verticalCenter
      width: Theme.px(2)
      height: Theme.px(root.size * 1.2)
      color: Theme.accent
      Behavior on x { enabled: root.visible; NumberAnimation { duration: Theme.duration(120); easing.type: Easing.OutCubic } }
    }
  }
}
