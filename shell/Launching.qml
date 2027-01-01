import QtQuick

Item {
  id: root

  readonly property var game: Store.launching || Store.closing
  property var shown: null
  onGameChanged: if (game) { shown = game; closing = Store.launching === null }
  property bool closing: false

  opacity: game ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Theme.duration(220); easing.type: Easing.OutCubic } }

  Rectangle { anchors.fill: parent; color: Theme.background }
  Image {
    anchors.fill: parent
    asynchronous: true
    fillMode: Image.PreserveAspectCrop
    source: root.shown && root.shown.hero ? "file://" + root.shown.hero : ""
    opacity: 0.22
  }
  Column {
    anchors.centerIn: parent
    spacing: Theme.px(18)
    Image {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: status === Image.Ready
      layer.enabled: Theme.light
      layer.effect: LogoShadow {}
      asynchronous: true
      width: Theme.px(360)
      height: Theme.px(180)
      fillMode: Image.PreserveAspectFit
      sourceSize: Qt.size(width, height)
      source: root.shown && root.shown.logo ? "file://" + root.shown.logo : ""
    }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.shown ? I18n.t(root.closing ? "game.closing" : "game.opening", root.shown.title) : ""
      size: 24
      font.bold: true
    }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.closing ? "" : I18n.message(Store.launchStatus)
      visible: text !== ""
      size: 16
      color: Theme.text
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Theme.px(8)
      Repeater {
        model: 3
        Rectangle {
          required property int index
          width: Theme.px(10)
          height: width
          color: Theme.accent
          opacity: pulse.step === index ? 1 : 0.25
        }
      }
    }
  }
  Timer {
    id: pulse
    property int step: 0
    interval: 350
    repeat: true
    running: root.game !== null
    onTriggered: step = (step + 1) % 3
  }
  Hints {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    hints: [[["B"], I18n.t(root.closing ? "common.cancel" : "hint.hide")]]
  }
  MouseArea { anchors.fill: parent; enabled: root.game !== null }
}
