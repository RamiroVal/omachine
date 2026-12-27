import QtQuick

Item {
  id: root

  property int cell: 3
  property color color: "white"
  readonly property var rows: [
    ".#############.",
    "#.............#",
    "#.............#",
    "#.............#",
    "#...##...##...#",
    "#..#########..#",
    "#.###.###.###.#",
    "#.##...#.#.##.#",
    "#.###.###.###.#",
    "#.####...####.#",
    "#..##.....##..#",
    "#.............#",
    "#.............#",
    "#.............#",
    ".#############."
  ]
  readonly property var runs: {
    var list = []
    rows.forEach(function(row, y) {
      for (var x = 0; x < row.length; x++) {
        var start = x
        while (row[x] === "#") x++
        if (x > start) list.push([start, y, x - start])
      }
    })
    return list
  }

  implicitWidth: cell * 15
  implicitHeight: cell * 15

  Repeater {
    model: root.runs
    Rectangle {
      required property var modelData
      x: modelData[0] * root.cell
      y: modelData[1] * root.cell
      width: modelData[2] * root.cell
      height: root.cell
      color: root.color
    }
  }
}
