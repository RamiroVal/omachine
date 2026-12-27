import QtQuick
import Quickshell

Item {
  id: root

  signal finished()
  property bool leaving: false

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
    scatter: () => ({ x: (Math.random() - 0.5) * width, y: (Math.random() - 0.5) * height, delay: Math.random() * 260 }),
    pour: pixel => ({ x: 0, y: -height * 0.75, delay: (rows - pixel.row) * 16 + Math.random() * 160 }),
    slide: pixel => ({ x: (pixel.row % 2 ? 1 : -1) * width * 0.75, y: 0, delay: pixel.row * 16 }),
    expand: pixel => ({ x: (columns / 2 - pixel.column) * cell, y: (rows / 2 - pixel.row) * cell, delay: Math.random() * 180 })
  })
  readonly property var effect: effects[Quickshell.env("OMALAUNCHER_INTRO")]
    || effects[Object.keys(effects)[Math.floor(Math.random() * Object.keys(effects).length)]]

  function leave() {
    if (leaving) return
    leaving = true
    gone.start()
  }

  Logo { id: logo; visible: false }

  readonly property int tile: Theme.px(60)
  readonly property int tileColumns: Math.ceil(width / tile)
  Repeater {
    model: root.tileColumns * Math.ceil(root.height / root.tile)
    Rectangle {
      id: block
      required property int index
      x: (index % root.tileColumns) * root.tile
      y: Math.floor(index / root.tileColumns) * root.tile
      width: root.tile
      height: root.tile
      color: Theme.background
      SequentialAnimation {
        running: root.leaving
        PauseAnimation { duration: Math.random() * 220 }
        NumberAnimation { target: block; property: "opacity"; to: 0; duration: 130 }
      }
    }
  }

  Item {
    id: stage
    width: root.columns * root.cell
    height: root.rows * root.cell
    anchors.centerIn: parent
    opacity: root.leaving ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    Repeater {
      model: root.pixels
      Rectangle {
        id: pixel
        required property var modelData
        readonly property var from: root.effect(modelData)
        readonly property real across: modelData.column / root.columns
        x: modelData.column * root.cell
        y: modelData.row * root.cell
        width: root.cell
        height: root.cell
        color: Theme.strong
        opacity: 0
        transform: Translate { id: offset; x: pixel.from.x; y: pixel.from.y }

        SequentialAnimation {
          running: true
          PauseAnimation { duration: pixel.from.delay }
          ParallelAnimation {
            NumberAnimation { target: pixel; property: "opacity"; to: 1; duration: 160 }
            NumberAnimation { target: offset; properties: "x,y"; to: 0; duration: 520; easing.type: Easing.OutCubic }
          }
        }
        SequentialAnimation {
          running: true
          PauseAnimation { duration: 780 + pixel.across * 260 }
          ColorAnimation { target: pixel; property: "color"; to: Theme.blend(Theme.accent, Theme.accentEnd, pixel.across); duration: 220 }
        }
      }
    }
  }

  Timer { id: assembled; interval: 1450; running: true }
  readonly property bool done: !assembled.running && Store.ready
  onDoneChanged: if (done) leave()
  Timer { id: gone; interval: 370; onTriggered: root.finished() }
}
