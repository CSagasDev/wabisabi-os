import QtQuick

// normal text of the panels (12, text color). Every letter and icon of the desktop comes from here or from
// Centered, always with an EXPLICIT renderType NativeRendering: measured at scale 1.25, the default mode (and
// QtRendering) comes out with green and orange edges (subpixel; it bent the power icon) and CurveRendering is gray
// but jagged. Explicit native stays sharp and gray. "strong" = bold, for what is chosen or active.
// Plain text by default: no formatting or images coming from outside (notifications, network names…).
Text {
    property bool strong: false
    renderType: Text.NativeRendering
    textFormat: Text.PlainText
    font.family: Theme.fontFamily; font.pixelSize: Theme.fontText; font.bold: strong
    color: Theme.c.text
}
