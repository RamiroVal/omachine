import QtQuick

Rectangle {
  id: root

  property string key: ""
  readonly property bool face: Gamepad.connected && ["A", "B", "X", "Y"].indexOf(key) >= 0
  readonly property string tint: Gamepad.colors[key] || ""
  readonly property bool blended: onAccent && Qt.colorEqual(color, Theme.accent)
  property bool onAccent: false

  opacity: Gamepad.ready ? 1 : 0
  implicitHeight: Theme.px(22)
  implicitWidth: face ? implicitHeight : Math.max(implicitHeight, label.implicitWidth + Theme.px(12))
  radius: face ? height / 2 : Math.min(Theme.rounding, height / 2)
  color: tint !== "" ? Theme.pick(tint, Theme.raised) : Theme.raised
  border.width: tint !== "" && !blended ? 0 : Math.max(1, Theme.px(1))
  border.color: blended ? Theme.accentText : Theme.line

  readonly property string text: Gamepad.labels[key] || key
  readonly property color ink: tint !== "" ? Theme.inkOn(color) : Theme.strong

  ButtonSymbol {
    id: symbol
    anchors.centerIn: parent
    // Whole margins on both sides, or it would be half a pixel off center.
    width: root.height - 2 * Math.round(root.height * (root.face ? 0.14 : 0.18))
    height: width
    visible: known
    symbol: root.text
    color: root.ink
  }
  Label {
    id: label
    anchors.centerIn: parent
    visible: !symbol.known
    text: symbol.known ? "" : root.text
    size: 13
    font.bold: true
    color: root.ink
  }
}
