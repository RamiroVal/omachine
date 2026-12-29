import QtQuick

// Like Omarchy's own: square, or round when the theme rounds the windows.
Rectangle {
  id: root

  property bool on: false
  property color ink: Theme.accent
  property color offInk: Theme.text
  readonly property real inset: Theme.px(4)

  width: Theme.px(46)
  height: Theme.px(24)
  radius: Theme.rounding > 0 ? height / 2 : 0
  color: Qt.alpha(on ? ink : offInk, on ? 0.22 : 0.06)
  border.width: Math.max(1, Theme.px(1.5))
  border.color: Qt.alpha(on ? ink : offInk, on ? 1 : 0.5)
  Behavior on color { ColorAnimation { duration: Theme.duration(120) } }

  Rectangle {
    width: root.height - root.inset * 2
    height: width
    radius: Theme.rounding > 0 ? height / 2 : 0
    x: root.on ? root.width - width - root.inset : root.inset
    y: root.inset
    color: root.on ? root.ink : root.offInk
    Behavior on x { NumberAnimation { duration: Theme.duration(120); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Theme.duration(120) } }
  }
}
