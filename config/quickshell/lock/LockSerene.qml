import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// style "serene": only what is needed, at the center. The time, the date and the password.
Item {
    id: style
    property alias box: password
    ColumnLayout {
        anchors.centerIn: parent
        spacing: Theme.gapLarge
        Label { Layout.alignment: Qt.AlignHCenter; text: Clock.time; font.pixelSize: Theme.lockTimeSize; strong: true }
        Label { Layout.alignment: Qt.AlignHCenter; text: Clock.date; font.pixelSize: Theme.fontSub; color: Theme.c.text_dim }
        Item { implicitHeight: Theme.lockMargin }
        PasswordBox { id: password; Layout.alignment: Qt.AlignHCenter }
    }
}
