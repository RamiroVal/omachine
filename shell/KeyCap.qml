import QtQuick

Rectangle {
  id: root

  property string key: ""
  readonly property var faces: ({ A: Theme.green, B: Theme.alert, X: Theme.blue, Y: Theme.yellow })
  readonly property bool face: faces[key] !== undefined

  implicitHeight: Theme.px(22)
  implicitWidth: face ? implicitHeight : Math.max(implicitHeight, label.implicitWidth + Theme.px(12))
  radius: face ? height / 2 : Math.min(Theme.rounding, height / 2)
  color: face ? faces[key] : Theme.raised
  border.width: face ? 0 : Math.max(1, Theme.px(1))
  border.color: Theme.line

  Label {
    id: label
    anchors.centerIn: parent
    text: root.key
    size: 13
    font.bold: true
    color: root.face ? Theme.inkOn(root.color) : Theme.strong
  }
}
