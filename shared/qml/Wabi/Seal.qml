import QtQuick

// Wabi's seal: 侘 (wabi) in a rounded square of the primary, like the hanko that signs a Japanese print
Rectangle {
    property int size: Theme.sealSize
    implicitWidth: size; implicitHeight: size
    radius: Theme.radiusControl
    color: Theme.c.primary
    Text {
        anchors.centerIn: parent
        text: "侘"
        color: Theme.c.on_primary
        font.family: Theme.sealFont; font.pixelSize: Math.round(parent.size * 0.6); font.bold: true
        renderType: Text.NativeRendering
    }
}
