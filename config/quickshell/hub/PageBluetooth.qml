import QtQuick
import QtQuick.Layouts
import Wabi
import qs.components

// Hub ▸ Settings: the same view as the bar's panel (BluetoothView), as a page, with its own host for the actions' answers
ColumnLayout {
    spacing: Theme.gapLarge
    BluetoothView { host: actions }
    ActionHost { id: actions }
}
