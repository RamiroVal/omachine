import QtQuick
import Quickshell

Item {
  id: root

  signal gather()
  signal part()
  property bool assembled: false
  property size area: Qt.size(0, 0)

  readonly property var letters: ({
    O: ["####", "#..#", "#..#", "#..#", "####"], M: ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
    A: ["####", "#..#", "####", "#..#", "#..#"], L: ["#...", "#...", "#...", "#...", "####"],
    U: ["#..#", "#..#", "#..#", "#..#", "####"], N: ["#..#", "##.#", "#.##", "#..#", "#..#"],
    C: ["####", "#...", "#...", "#...", "####"], H: ["#..#", "#..#", "####", "#..#", "#..#"],
    E: ["####", "#...", "###.", "#...", "####"], R: ["####", "#..#", "####", "#.#.", "#..#"]
  })
  readonly property var word: [0, 1, 2, 3, 4].map(row => "OMALAUNCHER".split("").map(letter => letters[letter][row]).join("."))
  readonly property int columns: word[0].length
  readonly property int rows: logo.rows.length + 3 + word.length
  readonly property int cell: Math.max(2, Theme.px(9))
  readonly property var pixels: {
    var list = []
    function add(lines, left, top) {
      lines.forEach((line, y) => line.split("").forEach((mark, x) => {
        if (mark === "#") list.push({ column: left + x, row: top + y })
      }))
    }
    add(logo.rows, (columns - logo.rows[0].length) / 2, 0)
    add(word, 0, logo.rows.length + 3)
    return list
  }

  readonly property var effects: ({
    scatter: () => ({ x: (Math.random() - 0.5) * area.width, y: (Math.random() - 0.5) * area.height, delay: Math.random() * 260 }),
    pour: pixel => ({ x: 0, y: -area.height * 0.75, delay: (rows - pixel.row) * 16 + Math.random() * 160 }),
    slide: pixel => ({ x: (pixel.row % 2 ? 1 : -1) * area.width * 0.75, y: 0, delay: pixel.row * 16 }),
    expand: pixel => ({ x: (columns / 2 - pixel.column) * cell, y: (rows / 2 - pixel.row) * cell, delay: Math.random() * 180 })
  })
  readonly property var effect: effects[Quickshell.env("OMALAUNCHER_INTRO")]
    || effects[Object.keys(effects)[Math.floor(Math.random() * Object.keys(effects).length)]]

  width: columns * cell
  height: rows * cell

  Logo { id: logo; visible: false }

  Repeater {
    model: root.pixels
    Rectangle {
      id: pixel
      required property var modelData
      readonly property var from: root.effect(modelData)
      readonly property real across: modelData.column / root.columns
      readonly property color tint: Theme.blend(Theme.accent, Theme.accentEnd, across)
      x: modelData.column * root.cell
      y: modelData.row * root.cell
      width: root.cell
      height: root.cell
      transform: Translate { id: offset }
      Component.onCompleted: {
        color = root.assembled ? tint : Theme.strong
        opacity = root.assembled ? 1 : 0
        offset.x = root.assembled ? 0 : from.x
        offset.y = root.assembled ? 0 : from.y
      }

      Connections {
        target: root
        function onGather() { arrival.start(); coloring.start() }
        function onPart() { departure.start() }
      }
      SequentialAnimation {
        id: arrival
        PauseAnimation { duration: pixel.from.delay }
        ParallelAnimation {
          NumberAnimation { target: pixel; property: "opacity"; to: 1; duration: 160 }
          NumberAnimation { target: offset; properties: "x,y"; to: 0; duration: 520; easing.type: Easing.OutCubic }
        }
      }
      SequentialAnimation {
        id: coloring
        PauseAnimation { duration: 780 + pixel.across * 260 }
        ColorAnimation { target: pixel; property: "color"; to: pixel.tint; duration: 220 }
      }
      // They leave past the side opposite to the one they would have come from.
      SequentialAnimation {
        id: departure
        PauseAnimation { duration: pixel.from.delay * 0.7 }
        ParallelAnimation {
          NumberAnimation { target: offset; property: "x"; to: -pixel.from.x; duration: 420; easing.type: Easing.InCubic }
          NumberAnimation { target: offset; property: "y"; to: -pixel.from.y; duration: 420; easing.type: Easing.InCubic }
          SequentialAnimation {
            PauseAnimation { duration: 200 }
            NumberAnimation { target: pixel; property: "opacity"; to: 0; duration: 220 }
          }
        }
      }
    }
  }
}
