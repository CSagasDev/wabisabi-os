import QtQuick
import QtQuick.Shapes

// one mark drawn on the picture, in the picture's own pixels (so it is saved at full size):
//   pen · highlight: a free line (pts) · arrow: from (x1, y1) to (x2, y2) · rect: a frame (x, y, w, h)
//   text: words at (x, y) · pixel: that part of the picture in big squares (to hide data in a screenshot)
// m: {type, color, width, pts, x1, y1, x2, y2, x, y, w, h, text}; base: the picture's item (pixel reads it)
Item {
    id: mk
    required property var m
    property Item base: null
    anchors.fill: parent

    readonly property string type: m.type
    readonly property real stroke: m.width || 6

    // pen and highlighter
    Shape {
        anchors.fill: parent
        visible: mk.type === "pen" || mk.type === "highlight"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: mk.type === "highlight" ? Qt.alpha(mk.m.color, 0.4) : mk.m.color
            strokeWidth: mk.type === "highlight" ? mk.stroke * 4 : mk.stroke
            fillColor: "transparent"
            capStyle: mk.type === "highlight" ? ShapePath.FlatCap : ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: (mk.m.pts || []).map(p => Qt.point(p.x, p.y)) }
        }
    }
    // arrow: the line and its head
    Shape {
        id: arrow
        anchors.fill: parent
        visible: mk.type === "arrow"
        preferredRendererType: Shape.CurveRenderer
        readonly property real x1: mk.m.x1 || 0
        readonly property real y1: mk.m.y1 || 0
        readonly property real x2: mk.m.x2 || 0
        readonly property real y2: mk.m.y2 || 0
        readonly property real angle: Math.atan2(y2 - y1, x2 - x1)
        readonly property real head: mk.stroke * 4
        readonly property var headPts: [Qt.point(x2 - head * Math.cos(angle - 0.45), y2 - head * Math.sin(angle - 0.45)),
                                        Qt.point(x2, y2),
                                        Qt.point(x2 - head * Math.cos(angle + 0.45), y2 - head * Math.sin(angle + 0.45))]
        ShapePath {
            strokeColor: mk.m.color; strokeWidth: mk.stroke; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathPolyline { path: [Qt.point(arrow.x1, arrow.y1), Qt.point(arrow.x2, arrow.y2)] }
        }
        ShapePath {
            strokeColor: mk.m.color; strokeWidth: mk.stroke; fillColor: mk.m.color
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathPolyline { path: arrow.headPts }
        }
    }
    // frame
    Rectangle {
        visible: mk.type === "rect"
        x: mk.m.x || 0; y: mk.m.y || 0; width: mk.m.w || 0; height: mk.m.h || 0
        color: "transparent"; radius: mk.stroke
        border.width: mk.stroke; border.color: mk.m.color
    }
    // words, with a dark edge so they read over anything
    Text {
        visible: mk.type === "text"
        x: mk.m.x || 0; y: mk.m.y || 0
        text: mk.m.text || ""
        color: mk.m.color
        font.pixelSize: mk.stroke * 7; font.bold: true
        style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.6)
    }
    // pixelated: that part of the picture, drawn tiny and stretched back without smoothing
    ShaderEffectSource {
        visible: mk.type === "pixel" && mk.base !== null
        x: mk.m.x || 0; y: mk.m.y || 0; width: mk.m.w || 0; height: mk.m.h || 0
        sourceItem: mk.type === "pixel" ? mk.base : null
        sourceRect: Qt.rect(mk.m.x || 0, mk.m.y || 0, mk.m.w || 1, mk.m.h || 1)
        readonly property real block: Math.max(6, mk.base ? mk.base.width / 90 : 12)
        textureSize: Qt.size(Math.max(1, Math.round(width / block)), Math.max(1, Math.round(height / block)))
        smooth: false
        live: true                       // it follows the picture (it is static: no cost); a single shot could come before it loaded
    }
}
