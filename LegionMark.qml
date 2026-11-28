import QtQuick
import QtQuick.Shapes

// An original "cut O" mark: a ring split by two diagonal gaps with square
// ends. Drawn natively so its color can follow the performance mode.
Item {
  id: root

  property real iconSize: 16
  property color color: "white"

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  readonly property real stroke: Math.max(1.5, iconSize * 0.2)
  readonly property real radius: (iconSize - stroke) / 2
  readonly property real gap: 38

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeColor: root.color
      strokeWidth: root.stroke
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      PathAngleArc {
        centerX: root.iconSize / 2; centerY: root.iconSize / 2
        radiusX: root.radius; radiusY: root.radius
        startAngle: -45 + root.gap / 2
        sweepAngle: 180 - root.gap
      }
    }

    ShapePath {
      strokeColor: root.color
      strokeWidth: root.stroke
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      PathAngleArc {
        centerX: root.iconSize / 2; centerY: root.iconSize / 2
        radiusX: root.radius; radiusY: root.radius
        startAngle: 135 + root.gap / 2
        sweepAngle: 180 - root.gap
      }
    }
  }
}
