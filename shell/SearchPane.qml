import QtQuick

Rectangle {
  id: root

  property string query: ""
  property bool matched: true
  signal edited(string query)
  signal finished()
  signal cancelled()

  readonly property var rows: ["abcdef", "ghijkl", "mnopqr", "stuvwx", "yz0123", "456789"].map(function(row) { return row.split("") })
    .concat([["space", "erase", "done"]])
  property int row: 0
  property int column: 0
  // The last row has half the keys, twice as wide.
  readonly property int step: row === rows.length - 1 ? 2 : 1

  function start() { row = 0; column = 0 }

  function edit(text) {
    var next = text.replace(/^\s+/, "").replace(/\s+/g, " ").slice(0, 40)
    if (next === query) return
    Sounds.play("move")
    edited(next)
  }

  function press(key) {
    if (key === "space") edit(query + " ")
    else if (key === "erase") edit(query.slice(0, -1))
    else if (key === "done") { if (matched) { Sounds.play("accept"); finished() } }
    else edit(query + key)
  }

  function move(nextRow, nextColumn) {
    if (nextRow < 0 || nextRow >= rows.length || nextColumn > 5) return
    row = nextRow
    column = nextColumn
    Sounds.play("move")
  }

  function input(action) {
    if (action.startsWith("type:")) edit(query + action.slice(5))
    else if (action === "up") move(row - 1, column)
    else if (action === "down") move(row + 1, column)
    else if (action === "right") move(row, column - column % step + step)
    else if (action === "left") { if (column >= step) move(row, column - column % step - step); else press("done") }
    else if (action === "accept") press(rows[row][Math.floor(column / step)])
    else if (action === "options" || action === "erase") press("erase")
    else if (action === "discard") press("space")
    else if (action === "menu" || action === "done") press("done")
    else if (action === "back") { Sounds.play("back"); cancelled() }
  }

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
    Column {
      id: keys
      width: parent.width
      spacing: Theme.px(6)
      Repeater {
        model: root.rows
        Row {
          id: line
          required property int index
          required property var modelData
          spacing: keys.spacing
          Repeater {
            model: line.modelData
            Rectangle {
              id: key
              required property int index
              required property string modelData
              readonly property bool wide: modelData.length > 1
              readonly property bool current: root.row === line.index && Math.floor(root.column / root.step) === index
              width: (keys.width - keys.spacing * (line.modelData.length - 1)) / line.modelData.length
              height: Theme.px(48)
              radius: Theme.rounding
              color: current ? Theme.accent : Theme.raised
              Label {
                anchors.centerIn: parent
                text: key.wide ? I18n.t("search." + key.modelData) : key.modelData.toUpperCase()
                size: key.wide ? 15 : 20
                font.bold: true
                color: key.current ? Theme.accentText : Theme.strong
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.row = line.index; root.column = key.index * (key.wide ? 2 : 1); root.press(key.modelData) }
              }
            }
          }
        }
      }
    }
  }
}
