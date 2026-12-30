import QtQuick

// Letters to write with the gamepad.
Item {
  id: root

  property string query: ""
  property bool matched: true
  property real keyHeight: Theme.px(48)
  // The button that does the same as each of the wide keys.
  readonly property var caps: ({ space: "Y", erase: "X", done: "Menu" })
  readonly property var names: ({ space: I18n.t("search.space"), erase: I18n.t("search.erase"), done: I18n.t("search.done") })
  signal edited(string query)
  signal finished()
  signal cancelled()

  implicitHeight: keys.implicitHeight

  readonly property var rows: ["abcdef", "ghijkl", "mnopqr", "stuvwx", "yz0123", "456789"].map(function(row) { return row.split("") })
    .concat([["space", "erase", "done"]])
  property int row: 0
  property int column: 0
  // The last row has half the keys, twice as wide.
  readonly property int step: row === rows.length - 1 ? 2 : 1

  property bool gliding: false
  property Item marked: null
  function mark(nextRow, nextColumn) {
    row = nextRow
    column = nextColumn
    marked = lines.itemAt(row).cells.itemAt(Math.floor(column / step)) // qmllint disable missing-property
  }

  function start() { gliding = false; mark(0, 0) }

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
    gliding = true
    mark(nextRow, nextColumn)
    Sounds.play("move")
  }

  function input(action) {
    if (action.startsWith("type:")) edit(query + action.slice(5))
    else if (action === "up") move(row - 1, column)
    else if (action === "down") move(row + 1, column)
    else if (action === "right") move(row, column - column % step + step)
    else if (action === "left") { if (column >= step) move(row, column - column % step - step) }
    else if (action === "accept") press(rows[row][Math.floor(column / step)])
    else if (action === "options" || action === "erase") press("erase")
    else if (action === "discard") press("space")
    else if (action === "menu" || action === "done") press("done")
    else if (action === "back") { Sounds.play("back"); cancelled() }
  }

  Column {
    id: keys
    width: parent.width
    spacing: Theme.px(6)
    Repeater {
      id: lines
      model: root.rows
      Row {
        id: line
        required property int index
        required property var modelData
        property alias cells: cells
        spacing: keys.spacing
        Repeater {
          id: cells
          model: line.modelData
          Rectangle {
            id: cell
            required property int index
            required property string modelData
            readonly property bool wide: modelData.length > 1
            readonly property bool current: root.row === line.index && Math.floor(root.column / root.step) === index
            width: (keys.width - keys.spacing * (line.modelData.length - 1)) / line.modelData.length * (!wide ? 1 : modelData === "done" ? 1.16 : 0.92)
            height: root.keyHeight
            radius: Theme.rounding
            color: Theme.controlFill
            border.width: Theme.hairline
            border.color: Theme.controlLine
            Row {
              anchors.centerIn: parent
              spacing: Theme.px(8)
              scale: Math.min(1, (cell.width - Theme.px(12)) / Math.max(1, implicitWidth))
              KeyCap { visible: cell.wide && Gamepad.connected; key: root.caps[cell.modelData] || ""; anchors.verticalCenter: parent.verticalCenter }
              Label {
                text: cell.wide ? root.names[cell.modelData] : cell.modelData.toUpperCase()
                size: cell.wide ? 15 : 20
                color: cell.current ? Theme.accent : Theme.strong
                Behavior on color { enabled: root.gliding; ColorAnimation { duration: Theme.duration(120) } }
              }
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: { root.gliding = true; root.mark(line.index, cell.index * (cell.wide ? 2 : 1)); root.press(cell.modelData) }
            }
          }
        }
      }
    }
  }

  Rectangle {
    visible: root.marked !== null
    x: root.marked ? root.marked.x : 0
    y: root.marked ? root.marked.parent.y : 0
    width: root.marked ? root.marked.width : 0
    height: root.keyHeight
    radius: Theme.rounding
    color: Theme.chosenFill
    border.width: Theme.hairline
    border.color: Theme.accent
    Behavior on x { enabled: root.gliding; NumberAnimation { duration: Theme.duration(120); easing.type: Easing.OutCubic } }
    Behavior on y { enabled: root.gliding; NumberAnimation { duration: Theme.duration(120); easing.type: Easing.OutCubic } }
    Behavior on width { enabled: root.gliding; NumberAnimation { duration: Theme.duration(120); easing.type: Easing.OutCubic } }
  }
}
