pragma ComponentBehavior: Bound
import QtQuick
import Wabi
import QtQuick.Layouts
import qs.components
import qs.services
import "../services/calc.js" as Calc

// card of the calculator (only the look; the state and the work are in PanelCalculator.qml, which fills these properties
// and listens to the signals). Top to bottom: title · the last two accounts (small, dim, centered) · the current account
// (left) · its result (right, big, the protagonist) · keypad · hint.
// Keys: digits are neutral; operators ( ) % ÷ × − + carry a primary tint; erase (⌫ C) is danger red; "=" is the active one.
// Errors and messages replace the result: red the errors (Theme.fixedRed, never matugen's error), primary the rest.
Rectangle {
    id: card
    property string expr: ""                  // the current account as typed
    property var history: []                  // [{ expr, result }], the last two, the oldest first
    property string resultText: ""            // "= 51", or a message (error, "copied") that takes its place
    property bool resultIsValue: false        // true: resultText is a result; false: it is a message
    property bool resultIsError: false
    signal keyPressed(string key)
    signal backspace()
    signal clear()
    signal enter()
    signal clearHistory()

    readonly property int inner: 4 * Theme.keyWidth + 3 * Theme.gap
    // k = what the key shows (the backspace is the Nerd icon: the ⌫ of the font comes out tiny) · v = what it types, if it is not k
    // · type: digit / operator / erase / equals · act: what a key does apart from typing · wide: two columns
    readonly property var keys: [
        { k: "C", type: "erase", act: "clear" }, { k: "\udb80\udc6e", type: "erase", act: "backspace" }, { k: "√", type: "operator" }, { k: "xʸ", v: "^", type: "operator" },
        { k: "(", type: "operator" }, { k: ")", type: "operator" }, { k: "%", type: "operator" }, { k: "÷", type: "operator" },
        { k: "7", type: "digit" }, { k: "8", type: "digit" }, { k: "9", type: "digit" }, { k: "×", type: "operator" },
        { k: "4", type: "digit" }, { k: "5", type: "digit" }, { k: "6", type: "digit" }, { k: "−", type: "operator" },
        { k: "1", type: "digit" }, { k: "2", type: "digit" }, { k: "3", type: "digit" }, { k: "+", type: "operator" },
        { k: "0", type: "digit" }, { k: ".", type: "digit" }, { k: "=", type: "equals", act: "enter", wide: true }
    ]

    width: inner + 2 * Theme.panelPadding
    height: Math.ceil((col.implicitHeight + 2 * Theme.panelPadding) / 2) * 2     // even height
    radius: Theme.radiusPanel
    color: Qt.alpha(Theme.c.surface, Theme.surfaceAlpha("panels")); border.width: Theme.borderWidth; border.color: Theme.lineIsland
    MouseArea { anchors.fill: parent }                                             // a click on the card does not close it
    // it comes in: grows a little and appears
    opacity: 0; scale: 0.96
    Component.onCompleted: { opacity = 1; scale = 1 }
    Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
    Behavior on scale { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }

    // size of the result: the biggest that fits (the font is monospaced, so the width grows with the size)
    TextMetrics { id: fit; font.family: Theme.fontFamily; font.pixelSize: Theme.fontDisplay; font.bold: true; text: card.resultText }
    readonly property int resultSize: {
        if (!resultIsValue) return Theme.fontSub;
        const sizes = [Theme.fontDisplay, Theme.fontBig, Theme.fontSub, Theme.fontText];
        for (let i = 0; i < sizes.length; i++)
            if (fit.advanceWidth * sizes[i] / Theme.fontDisplay <= inner) return sizes[i];
        return Theme.fontText;
    }

    ColumnLayout {
        id: col
        x: Theme.panelPadding; y: Theme.panelPadding; width: card.inner
        spacing: Theme.panelSpacing

        Item {                                 // title row; the trash can sits over its right end and does not change its height
            Layout.fillWidth: true; implicitHeight: heading.implicitHeight
            Heading { id: heading; icon: "󰃬"; text: I18n.t("calculator.title") }
            Bubble {                           // clear the history (only while there is one): it does not touch the current account
                visible: card.history.length > 0
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: "\udb82\udde7"         // nf-md-delete_outline
                size: Theme.iconSizeBig; background: false; tint: Theme.c.text_dim
                onClicked: card.clearHistory()
            }
        }

        ColumnLayout {                         // the display: old accounts, current account and result, close together
            Layout.fillWidth: true; Layout.maximumWidth: card.inner; spacing: Theme.gapTiny
            ColumnLayout {                     // the last two accounts: two fixed lines, so the card does not jump
                Layout.fillWidth: true; Layout.maximumWidth: card.inner; Layout.bottomMargin: Theme.gapSmall; spacing: Theme.gapTiny
                Repeater {
                    model: [0, 1]
                    RowLayout {
                        id: line
                        required property int modelData
                        readonly property var entry: card.history[card.history.length - 2 + line.modelData] || null
                        Layout.fillWidth: true; Layout.maximumWidth: card.inner; Layout.preferredHeight: Theme.calcHistoryHeight
                        opacity: line.modelData === 0 ? Theme.alphaDisabled : 1      // the older one fades a bit more
                        spacing: 0
                        Item { Layout.fillWidth: true }
                        // a long account is cut on its left ("…") so that its result stays in view and the card never grows
                        Label {
                            Layout.maximumWidth: Math.max(0, card.inner - answer.implicitWidth)
                            text: line.entry ? line.entry.expr + " " : ""; color: Theme.c.text_dim; elide: Text.ElideLeft
                        }
                        Label {
                            id: answer
                            Layout.maximumWidth: card.inner
                            text: line.entry ? "= " + card.show(line.entry.result) : ""; color: Theme.c.text_dim; strong: true; elide: Text.ElideRight
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }
            RowLayout {                        // the current account, after the prompt
                Layout.fillWidth: true; Layout.preferredHeight: Theme.calcAccountHeight
                spacing: Theme.gapMedium
                Label { text: Theme.promptSymbol; color: Theme.c.primary; strong: true; font.pixelSize: Theme.fontBig }
                Label {
                    Layout.fillWidth: true
                    verticalAlignment: Text.AlignVCenter; elide: Text.ElideLeft
                    font.pixelSize: Theme.fontBig
                    color: card.expr === "" ? Theme.c.text_dim : Theme.c.text
                    text: card.expr === "" ? "0" : card.expr
                }
            }
            Label {                            // its result, or the message
                Layout.fillWidth: true; Layout.preferredHeight: Theme.calcResultHeight
                horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                font.pixelSize: card.resultSize
                strong: card.resultIsValue || card.resultIsError
                color: card.resultIsError ? Theme.fixedRed : Theme.c.primary
                text: card.resultText
            }
        }

        GridLayout {                           // a layout, not a Grid: "=" takes two columns and a Grid would widen the third one
            columns: 4; columnSpacing: Theme.gap; rowSpacing: Theme.gap
            Repeater {
                model: card.keys
                Button {
                    id: key
                    required property var modelData
                    Layout.columnSpan: key.modelData.wide ? 2 : 1
                    Layout.preferredWidth: key.modelData.wide ? 2 * Theme.keyWidth + Theme.gap : Theme.keyWidth; Layout.preferredHeight: Theme.keyHeight
                    text: key.modelData.k
                    fontSize: "÷×−+=√󰁮".indexOf(key.modelData.k) >= 0 ? Theme.fontKeySymbol : Theme.fontKey   // the math symbols are small in the font
                    tinted: key.modelData.type === "operator"
                    danger: key.modelData.type === "erase"
                    active: key.modelData.type === "equals"
                    byInk: key.modelData.type !== "digit" && key.modelData.k !== "C"     // symbols by their drawing; digits and letters by the capital
                    onClicked: {
                        const a = key.modelData.act;
                        if (a === "backspace") card.backspace(); else if (a === "clear") card.clear(); else if (a === "enter") card.enter();
                        else card.keyPressed(key.modelData.v || key.modelData.k);
                    }
                }
            }
        }

        Row {                                  // the keys, drawn as keys
            Layout.alignment: Qt.AlignHCenter
            spacing: Theme.gapSmall
            Keycap { text: "Enter" }
            Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("calculator.key_calc") + "   " }
            Keycap { text: "Ctrl+C" }
            Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("calculator.key_copy") + "   " }
            Keycap { text: "Esc" }
            Note { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("launcher.key_close") }
        }
    }

    function show(s) { return Calc.display(s) }
}
