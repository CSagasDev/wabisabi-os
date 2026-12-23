import QtQuick
import QtQuick.Shapes

// smile: crescent at the bottom that follows the shape's outline (its two bottom corners and the straight edge between
// them): 2 px in the middle and thin at the tips. It is the space between the edge and the same edge raised "thickness";
// the tips are where the two cross. "radius" = the shape's: circle or pill = height/2 (default),
// buttons and rows = Theme.radiusControl (8), cards = Theme.radiusCard (10).
Shape {
    id: s
    property color tint: Theme.c.primary
    property real radius: height / 2 * Theme.round
    property real thickness: Theme.smileThickness
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    // it comes in: grows from the bottom and appears (every time it shows, in every piece)
    transformOrigin: Item.Bottom
    onVisibleChanged: if (visible) appear.restart()
    ParallelAnimation {
        id: appear
        NumberAnimation { target: s; property: "opacity"; from: 0; to: 1; duration: Theme.timeSwitch; easing.type: Theme.easing }
        NumberAnimation { target: s; property: "scale"; from: 0.6; to: 1; duration: Theme.timeSwitch; easing.type: Theme.easing }
    }
    readonly property real r: Math.max(thickness, Math.min(radius, height / 2, width / 2))
    readonly property real cy: height - r                                // center of the bottom corners
    readonly property real dx: Math.sqrt(r * r - thickness * thickness / 4)    // tip: where the two edges cross
    ShapePath {
        fillColor: s.tint; strokeWidth: -1
        startX: s.r - s.dx; startY: s.cy - s.thickness / 2
        PathArc { x: s.r; y: s.height; radiusX: s.r; radiusY: s.r; direction: PathArc.Counterclockwise }
        PathLine { x: s.width - s.r; y: s.height }
        PathArc { x: s.width - s.r + s.dx; y: s.cy - s.thickness / 2; radiusX: s.r; radiusY: s.r; direction: PathArc.Counterclockwise }
        PathArc { x: s.width - s.r; y: s.height - s.thickness; radiusX: s.r; radiusY: s.r; direction: PathArc.Clockwise }
        PathLine { x: s.r; y: s.height - s.thickness }
        PathArc { x: s.r - s.dx; y: s.cy - s.thickness / 2; radiusX: s.r; radiusY: s.r; direction: PathArc.Clockwise }
    }
}
