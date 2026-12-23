import QtQuick
import QtQuick.Layouts
import Wabi
import qs.services

// the password: the field (or, without a password, "Enter to come in"), and under it the message (wrong password…)
ColumnLayout {
    id: box
    property bool needsPassword: true
    property string message: ""
    property bool error: false
    signal submitted(string password)
    function focusIt() { field.focusIt() }
    spacing: Theme.gapMedium
    SearchField {
        id: field
        visible: box.needsPassword
        Layout.preferredWidth: Theme.lockFieldWidth; Layout.alignment: Qt.AlignHCenter
        icon: "󰌾"; password: true; hint: I18n.t("lock.password")
        onAccepted: { box.submitted(field.text); field.clear() }
        // Esc clears what was typed and goes on up: the preview closes with it; the real lock has nothing above
        passEscape: true
        onEscaped: field.clear()
    }
    Label {
        Layout.alignment: Qt.AlignHCenter
        text: box.message !== "" ? box.message : (box.needsPassword ? "" : I18n.t("lock.press_enter"))
        color: box.error ? Theme.fixedRed : Theme.c.text_dim
        strong: box.error
    }
}
