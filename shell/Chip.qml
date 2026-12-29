import QtQuick

// A small label over a cover, so its background is solid.
Rectangle {
  id: root

  property alias text: label.text
  property alias size: label.size
  property color ink: Theme.strong

  implicitWidth: Math.max(implicitHeight, label.implicitWidth + Theme.px(14))
  implicitHeight: label.size > 13 ? Theme.px(28) : Theme.px(22)
  radius: Math.min(Theme.rounding, height / 2)
  border.width: Theme.hairline
  border.color: Theme.line
  color: Theme.bar
  Label { id: label; anchors.centerIn: parent; size: 12; color: root.ink }
}
