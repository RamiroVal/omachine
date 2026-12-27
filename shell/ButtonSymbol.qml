import QtQuick
import QtQuick.Shapes

Shape {
  id: root

  property string symbol: ""
  property color color: "white"
  // Drawn on a 24-unit grid around its center, unlike a font's, which sit where each font wants.
  readonly property var paths: ({
    "✕": "M6 6L18 18M18 6L6 18",
    "○": "M5 12A7 7 0 1 1 19 12A7 7 0 1 1 5 12Z",
    "□": "M6 6H18V18H6Z",
    "△": "M12 4.5L19.5 17.5H4.5Z",
    "≡": "M5 7H19M5 12H19M5 17H19",
    "⧉": "M5 5H14.5V14.5H5ZM18.5 9.5H19V19H9.5V18.5",
    "+": "M12 5V19M5 12H19",
    "−": "M5 12H19"
  })
  readonly property bool known: paths[symbol] !== undefined

  implicitWidth: 24
  implicitHeight: 24
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    scale: Qt.size(root.width / 24, root.height / 24)
    strokeColor: root.color
    strokeWidth: 2.6 * root.width / 24
    fillColor: "transparent"
    capStyle: ShapePath.RoundCap
    joinStyle: ShapePath.RoundJoin
    PathSvg { path: root.paths[root.symbol] || "" }
  }
}
