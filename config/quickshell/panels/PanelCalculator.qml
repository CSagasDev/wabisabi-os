import QtQuick
import Wabi
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import "../services/calc.js" as Calc

// calculator: a window on the monitor with focus with the card at its center. The window covers the whole monitor (clear and
// with nothing drawn) only to catch the click outside, which closes it, and to hold the keyboard focus while it is open.
// Top to bottom: title · the last two accounts · the current account with its result · keypad · hint.
// Typing and clicking do the same (press / enter / backspace / clear): digits, + - * / x ( ) % . ^ and √ (a key), Backspace; no other letter gets in,
// Enter calculates, Ctrl+C copies the result, Esc closes. The parser is services/calc.js. Everything here lives only while
// it is open: the history (the last two accounts) is lost when closing.
PanelWindow {
    id: win
    signal dismissed()

    // the monitor is chosen once, when opening (Calculator.qml), and does not follow the mouse or the focus after that
    required property var openScreen
    screen: openScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "wabi-calculator"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // ---- state ----
    property string expr: ""                     // the current account, as typed (× ÷ − already normalized)
    property var history: []                     // [{ expr, result }], the last two, the oldest first
    property string lastResult: ""               // result of the last account: starting with an operator continues from it
    property bool fresh: false                   // the current line is the result of the last Enter: an operator continues from it,
                                                 // a digit, "(" or "." replaces it with a new account
    property string message: ""                  // what replaces the result: an error when pressing Enter, or "copied"
    property bool messageIsError: false
    readonly property int maxLength: 120

    // the Spanish and the chosen language are both accepted ("de" and "of", "raíz" and "sqrt"); the parser adds the English ones
    readonly property var words: ({
        sqrt: [I18n.base["calculator.fn_sqrt"], I18n.chosen["calculator.fn_sqrt"]],
        of: [I18n.base["calculator.word_of"], I18n.chosen["calculator.word_of"]]
    })
    readonly property var res: Calc.evaluate(expr, words)
    // what shows under the account: the message, or the result (not when the account is already that number), or a math error
    // (division by zero…) with its text; an unfinished or half-typed account shows nothing
    readonly property bool resultIsError: message !== "" ? messageIsError : res.status === "error" && res.error !== "syntax"
    readonly property string resultText: {
        if (message !== "") return message;
        if (res.status === "ok") return /^\u2212?[0-9.]+$/.test(expr) ? "" : "= " + show(res.text);   // not for a plain number
        if (res.status === "error" && res.error !== "syntax") return I18n.t("calculator.err_" + res.error);
        return "";
    }

    function show(s) { return Calc.display(s) }                  // for the screen: − and 1.2 × 10¹⁷
    function asExpr(s) { return s.replace(/-/g, "−") }           // as an account (the parser reads "1.2e17" and "−" both)
    function notice(text, isError) { message = text; messageIsError = isError; infoTimer.restart() }
    Timer { id: infoTimer; interval: 2500; onTriggered: win.message = "" }

    function endsWith(re) { return re.test(expr) }
    function append(s) { if (expr.length + s.length <= maxLength) expr += s }

    function press(raw) {
        message = "";
        const ch = ({ "-": "−", "*": "×", "/": "÷", "x": "×", "X": "×", ",": "." })[raw] || raw;
        if (ch === "√") { const f = fresh; fresh = false; addRoot(f); return }
        // after Enter the line holds the result: an operator (or "%", a space) goes on from it; anything else starts a new account
        if (fresh) {
            if (/[0-9.(]/.test(ch)) { fresh = false; expr = "" }
            else if (/[+−×÷^%]/.test(ch)) fresh = false;
            else return;                                   // anything else (a space, a letter…) is ignored and the result stays
        }
        if (/[0-9]/.test(ch)) append(ch);
        else if (ch === ".") addDot();
        else if (/[+−×÷^]/.test(ch)) addOperator(ch);
        else if (ch === "(") append(ch);
        else if (ch === ")") { if (openCount() > 0 && endsWith(/[0-9)%]$/)) append(ch) }
        else if (ch === "%") { if (endsWith(/[0-9)]\s*$/)) append(ch) }
        else if (ch === " ") { if (expr !== "" && !endsWith(/ $/)) append(ch) }
        // any other character (letters included) is ignored: only the x is a letter that counts, and it is mapped to × above
    }
    function openCount() { return (expr.match(/\(/g) || []).length - (expr.match(/\)/g) || []).length }
    function addDot() {
        const run = /[0-9.]*$/.exec(expr)[0];
        if (run.indexOf(".") >= 0) return;
        append(run === "" ? "0." : ".");
    }
    function addOperator(op) {
        const e = expr.replace(/\s+$/, "");
        if (e === "") {                                    // empty: it continues from the last result; "−" can also begin a negative number
            if (lastResult !== "") expr = asExpr(lastResult) + op;
            else if (op === "−") expr = op;
            return;
        }
        const last = e.charAt(e.length - 1);
        if (/[+−×÷^]/.test(last)) {
            if (op === "−" && /[×÷^]/.test(last)) { expr = e + op; return }   // 2×−3
            if (last === "−" && op === "−") return;
            const base = e.replace(/[+−×÷^]+$/, "");
            if (base === "") { if (op === "−") expr = op; return }
            expr = base + op;                              // another operator replaces the one just typed
        } else if (/[(√]/.test(last)) {
            if (op === "−") expr = e + op;            // after "(" or a root sign, only a negative sign makes sense
        } else append(op);
    }
    // √: applied to the number just typed (or to the result in the line after Enter: 81, √ → √81); otherwise it just goes in
    function addRoot(wasFresh) {
        if (expr !== "" && wasFresh) { expr = "√" + expr; return }
        const m = /[0-9.]+$/.exec(expr);
        if (m) expr = expr.slice(0, expr.length - m[0].length) + "√" + m[0];
        else append("√");
    }
    function backspace() { message = ""; fresh = false; expr = expr.slice(0, -1) }
    function clear() { message = ""; fresh = false; expr = "" }
    function clearHistory() { history = [] }                   // the current account and the result to continue from stay
    function enter() {
        const r = res;
        if (r.status === "empty" || fresh) return;               // fresh: the line is already a result
        if (r.status === "ok") {
            history = history.concat([{ expr: expr, result: r.text }]).slice(-2);
            lastResult = r.text;
            expr = asExpr(r.text); fresh = true; message = "";   // like a pocket calculator: the line stays with the result
        } else notice(I18n.t("calculator.err_" + (r.status === "incomplete" ? "incomplete" : r.error)), true);
    }
    function copy() {
        const text = res.status === "ok" ? res.text : lastResult;
        if (text === "") return;
        copier.running = false;
        copier.command = ["wl-copy", "--", text];              // "--": a negative result is not an option of wl-copy
        copier.running = true;
    }
    // "copied" only if wl-copy really exits with 0 (the Process lives with the window: closing it leaves nothing running)
    Process {
        id: copier
        onExited: (code, status) => code === 0 && status === 0 ? win.notice(I18n.t("calculator.copied"), false) : win.notice(I18n.t("calculator.err_copy"), true)
    }
    function key(ev) {
        const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
        ev.accepted = true;
        if (ev.key === Qt.Key_Escape) win.dismissed();
        else if (ctrl && ev.key === Qt.Key_C) copy();
        else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) enter();
        else if (ev.key === Qt.Key_Backspace) backspace();
        else if (ev.key === Qt.Key_Delete) clear();
        else if (!ctrl && !(ev.modifiers & Qt.AltModifier) && ev.text.length === 1) press(ev.text);
        else ev.accepted = false;
    }

    // ---- look: panels/CalculatorCard.qml (the measures are in Theme) ----
    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: ev => win.key(ev)

        MouseArea { anchors.fill: parent; onClicked: win.dismissed() }     // outside the card

        CalculatorCard {
            anchors.centerIn: parent
            expr: win.expr
            history: win.history
            resultText: win.resultText
            resultIsValue: win.message === "" && win.res.status === "ok"
            resultIsError: win.resultIsError
            onKeyPressed: key => win.press(key)
            onBackspace: win.backspace()
            onClear: win.clear()
            onEnter: win.enter()
            onClearHistory: win.clearHistory()
        }
    }
}
