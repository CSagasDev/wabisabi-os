import QtQuick
import QtQuick.Layouts
import Wabi
import qs.components

// Hub ▸ Settings: the same view as the bar's panel (WifiView), as a page, with its own host for the actions' answers
ColumnLayout {
    spacing: Theme.gapLarge
    WifiView { host: actions }
    ActionHost { id: actions }
}
