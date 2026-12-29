import QtQuick

Rectangle {
  id: root

  property string query: ""
  property bool matched: true
  signal edited(string query)
  signal finished()
  signal cancelled()

  function start() { keyboard.start() }
  function input(action) { keyboard.input(action) }

  color: Theme.bar
  radius: Theme.rounding
  border.width: Theme.px(2)
  border.color: Theme.line

  Column {
    id: content
    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(24) }
    spacing: Theme.px(20)

    Label { text: I18n.t("search.title"); size: 24; font.bold: true }
    Rectangle {
      width: parent.width
      height: Theme.px(52)
      radius: Theme.rounding
      color: Theme.background
      border.width: Theme.px(2)
      border.color: root.matched ? Theme.accent : Theme.alert
      Label {
        id: written
        anchors { left: parent.left; leftMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, parent.width - Theme.px(40))
        text: root.query.replace(/ $/, "\u00a0")
        size: 20
        elide: Text.ElideLeft
      }
      Rectangle {
        anchors { left: written.right; leftMargin: Theme.px(2); verticalCenter: parent.verticalCenter }
        width: Theme.px(2)
        height: Theme.px(24)
        color: Theme.accent
      }
    }
    Keyboard {
      id: keyboard
      width: parent.width
      query: root.query
      matched: root.matched
      onEdited: query => root.edited(query)
      onFinished: root.finished()
      onCancelled: root.cancelled()
    }
  }
}
