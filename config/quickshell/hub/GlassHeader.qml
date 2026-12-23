import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// the column titles of the transparency card, over the sliders and the blur switches of GlassRow
RowLayout {
    property bool showBlur: true
    Layout.fillWidth: true
    spacing: Theme.gapLarge
    Item { Layout.fillWidth: true }
    Note { text: I18n.t("hub.glass.column_opacity"); Layout.preferredWidth: Theme.sliderWidth + Theme.gapMedium + Theme.valueWidth }
    Note {
        text: parent.showBlur ? I18n.t("hub.glass.column_blur") : ""
        Layout.preferredWidth: Theme.blurColumn; horizontalAlignment: Text.AlignHCenter
    }
}
