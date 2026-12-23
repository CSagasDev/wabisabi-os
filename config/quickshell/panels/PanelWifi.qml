import QtQuick
import qs.components

// the wifi panel of the bar: its view (components/WifiView.qml) inside the panel frame.
// The Hub ▸ Settings shows the same view as a page.
PanelFrame {
    id: frame
    WifiView { host: frame.host }
}
