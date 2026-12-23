import QtQuick
import qs.components

// the audio panel of the bar: its view (components/SoundView.qml) inside the panel frame.
// The Hub ▸ Settings shows the same view as a page.
PanelFrame {
    id: frame
    SoundView { host: frame.host; compact: true }
}
