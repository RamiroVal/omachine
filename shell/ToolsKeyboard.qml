import QtQuick

// The letters for the search of the tools, over the panel.
Rectangle {
  id: root

  property var panel: null
  readonly property bool opened: panel !== null && panel.typing && panel.shown
  function start() { keyboard.start() }
  function input(action) { keyboard.input(action) }

  implicitWidth: Theme.px(480)
  implicitHeight: keyboard.implicitHeight + Theme.px(32)
  color: Theme.bar
  radius: Theme.rounding
  border.width: Theme.px(2)
  border.color: Theme.line

  opacity: opened ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: Theme.duration(root.opened ? 180 : 120); easing.type: Easing.OutCubic } }
  transform: Translate { y: (1 - root.opacity) * Theme.px(12) }

  Keyboard {
    id: keyboard
    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.px(16) }
    keyHeight: Theme.px(42)
    capped: true
    query: root.panel ? root.panel.query : ""
    matched: root.panel !== null && root.panel.apps.length > 0
    onEdited: query => root.panel.query = query
    onFinished: root.panel.stopTyping()
    onCancelled: { root.panel.query = ""; root.panel.stopTyping() }
  }
}
