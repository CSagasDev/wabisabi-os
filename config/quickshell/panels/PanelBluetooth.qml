import QtQuick
import qs.components

// the bluetooth panel of the bar: its view (components/BluetoothView.qml) inside the panel frame.
// The Hub ▸ Settings shows the same view as a page.
PanelFrame {
    id: frame
    BluetoothView { host: frame.host }
}
