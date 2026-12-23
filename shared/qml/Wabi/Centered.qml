import QtQuick
import QtQuick.Window

// text centered by its DRAWING (not by its box) and aligned to real screen pixels.
// asText: for words, the height is centered by the capital ("H") and not by the drawing of the phrase, so that
// letters with a tail (p, g) or an accent do not move it and neighbor buttons stay on the same line.
// alignment: Qt.AlignLeft / Qt.AlignRight sticks it to that side of the box by its drawing (e.g. a percentage).
Text {
    id: t
    renderType: Text.NativeRendering    // explicit: sharp and gray (see Label.qml)
    property Item box: parent
    property bool asText: false
    property int alignment: Qt.AlignHCenter
    readonly property real dpr: Screen.devicePixelRatio || 1
    function px(v) { return Math.round(v * dpr) / dpr }
    TextMetrics { id: tm; font: t.font; text: t.text }
    TextMetrics { id: tmH; font: t.font; text: "H" }
    readonly property rect drawing: tm.tightBoundingRect
    readonly property rect heightRect: asText ? tmH.tightBoundingRect : tm.tightBoundingRect
    x: px(alignment === Qt.AlignLeft ? -drawing.x
          : alignment === Qt.AlignRight ? box.width - drawing.width - drawing.x
          : (box.width - drawing.width) / 2 - drawing.x)
    y: px((box.height - heightRect.height) / 2 - t.baselineOffset - heightRect.y)
}
