import QtQuick

Rectangle {
  id: root

  property bool shown: false
  property string icon: ""
  property string message: ""
  property string detail: ""
  property int value: -1

  function show(state) {
    value = state.message === "" && !state.key && state.value !== "" ? Math.max(0, Math.min(100, Number(state.value) || 0)) : -1
    icon = state.icon.startsWith("volume") && value >= 0 ? Icons.volume(value, state.icon === "volume-muted") : Icons.named(state.icon)
    message = state.key ? I18n.t(state.key, state.place) : state.message
    detail = state.detail || ""
    shown = true
  }

  width: row.implicitWidth + Theme.px(40)
  height: Theme.px(detail === "" ? 52 : 72)
  radius: Theme.rounding
  color: Qt.alpha(Theme.background, 0.97)
  border.width: Theme.px(2)
  border.color: Theme.accent

  opacity: shown ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: Theme.duration(140); easing.type: Easing.OutCubic } }
  transform: Translate {
    y: root.shown ? 0 : Theme.px(8)
    Behavior on y { NumberAnimation { duration: Theme.duration(140); easing.type: Easing.OutCubic } }
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Theme.px(14)
    Label {
      anchors.verticalCenter: parent.verticalCenter
      width: Theme.px(26)
      horizontalAlignment: Text.AlignHCenter
      text: root.icon
      size: 22
    }
    Meter {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.value >= 0
      width: Theme.px(170)
      value: root.value
    }
    Column {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.detail !== ""
      spacing: Theme.px(4)
      Label { width: Math.min(implicitWidth, Theme.px(560)); elide: Text.ElideMiddle; text: root.message; size: 16; font.bold: true }
      Label { width: Math.min(implicitWidth, Theme.px(560)); elide: Text.ElideMiddle; text: root.detail; size: 14; color: Theme.text }
    }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.detail === ""
      width: root.value >= 0 ? Theme.px(44) : Math.min(implicitWidth, Theme.px(380))
      horizontalAlignment: root.value >= 0 ? Text.AlignRight : Text.AlignLeft
      elide: Text.ElideRight
      text: root.value >= 0 ? root.value + "%" : root.message
      size: 16
      font.bold: true
    }
  }
}
