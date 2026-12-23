import QtQuick
import QtQuick.Effects
import Wabi
import qs.services

// the background of the lock screen: the current wallpaper, blurred and a bit darker, so the clock and the text
// always read well over any picture
Item {
    property real detail: 1          // the picture's resolution (the Hub's thumbnails use a quarter: less memory)
    Image {
        id: wall
        anchors.fill: parent
        source: Wallpaper.url
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(width * parent.detail, height * parent.detail)
        cache: false; asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true; blur: 1.0; blurMax: 64
        autoPaddingEnabled: false
    }
    Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.c.surface, 0.35) }
}
