import QtQuick
import Wabi
import QtQuick.Layouts
import qs.components
import qs.services

// calendar: long date, progress of the year and the month (‹ › to move; click on the month or "Today" goes back;
// the month title answers the mouse like every piece that is touched: soft fill, smile and the text in the primary)
PanelFrame {
    id: cal
    panelWidth: Theme.panelWidthWide
    property int offset: 0
    // the week starts on the day of "week_start=" in wabi.conf (Sunday by default); as getDay(): 0 = Sunday
    readonly property int startDay: Config.weekStart
    function dayOfColumn(c) { return (startDay + c) % 7 }
    readonly property var month: {
        const today = Clock.now, first = new Date(today.getFullYear(), today.getMonth() + offset, 1);
        const total = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate(), gap = (first.getDay() - startDay + 7) % 7;
        const cells = [];
        for (let i = 0; i < 42; i++) { const n = i - gap + 1; cells.push(n >= 1 && n <= total ? n : 0); }
        return { title: Clock.monthName(first.getMonth()) + " " + first.getFullYear(), cells: cells, today: offset === 0 ? today.getDate() : -1 };
    }
    Title {        // the date is the panel title: a bit bigger than the others (18)
        readonly property var d: Clock.now
        text: { const s = Clock.weekdayName(d.getDay()); return I18n.t("calendar.long_date", s.charAt(0).toUpperCase() + s.slice(1), d.getDate(), Clock.monthName(d.getMonth())); }
        font.pixelSize: Theme.fontBig
    }
    Note {
        readonly property var d: Clock.now
        readonly property int day: Math.floor((d - new Date(d.getFullYear(), 0, 0)) / 86400000)
        readonly property int total: (new Date(d.getFullYear(), 11, 31) - new Date(d.getFullYear(), 0, 0)) / 86400000
        text: I18n.tn("calendar.year_progress", total - day, Math.round(day * 100 / total), total - day)
        Layout.bottomMargin: Theme.gap
    }
    RowLayout {
        Layout.fillWidth: true
        Bubble { text: "‹"; family: Theme.fontFamily; size: Theme.iconSizeBig; inPanel: true; onClicked: cal.offset-- }
        Item {          // month title: click goes back to the current month
            id: monthTitle
            Layout.fillWidth: true; implicitHeight: Theme.bubble
            Rectangle { anchors.fill: parent; radius: Theme.radiusControl; visible: titleArea.containsMouse; color: Theme.fillHover }
            Centered {
                box: monthTitle; asText: true
                text: cal.month.title; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSub; font.bold: true
                color: Theme.c.primary
            }
            Smile { visible: titleArea.containsMouse; radius: Theme.radiusControl }
            MouseArea { id: titleArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cal.offset = 0 }
        }
        Button { visible: cal.offset !== 0; text: I18n.t("calendar.today"); onClicked: cal.offset = 0 }
        Bubble { text: "›"; family: Theme.fontFamily; size: Theme.iconSizeBig; inPanel: true; onClicked: cal.offset++ }
    }
    // changing month: the days slide in from the side it goes to (‹ from the left, › from the right) and appear
    property int lastOffset: 0
    onOffsetChanged: {
        days.slide = (offset > lastOffset ? 1 : -1) * Theme.gapLarge * 3; days.opacity = 0;
        lastOffset = offset;
        Qt.callLater(() => { days.slide = 0; days.opacity = 1 });
    }
    Grid {
        id: days
        property real slide: 0
        transform: Translate { x: days.slide }
        Behavior on slide { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        Behavior on opacity { NumberAnimation { duration: Theme.timeFade; easing.type: Theme.easing } }
        columns: 7; columnSpacing: Theme.calendarGap; rowSpacing: Theme.gapTiny
        Layout.alignment: Qt.AlignHCenter
        Repeater {
            model: [0, 1, 2, 3, 4, 5, 6].map(c => Clock.weekdayMin(cal.dayOfColumn(c)))
            Note { required property var modelData; width: Theme.calendarCell; horizontalAlignment: Text.AlignHCenter
                   text: modelData; color: Theme.c.outline }
        }
        Repeater {
            model: cal.month.cells
            Item {
                required property var modelData
                required property int index
                width: Theme.calendarCell; height: Theme.calendarCell
                Rectangle { anchors.fill: parent; radius: Theme.calendarCell / 2; visible: modelData === cal.month.today; color: Theme.c.primary }
                Centered {
                    text: modelData > 0 ? modelData : ""
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontText; font.bold: modelData === cal.month.today   // 12: digit 6×10, even in the 30 cell
                    color: modelData === cal.month.today ? Theme.c.on_primary
                           : ([0, 6].indexOf(cal.dayOfColumn(index % 7)) >= 0 ? Qt.alpha(Theme.c.text_dim, 0.65) : Theme.c.text)   // Sat and Sun, wherever they fall
                }
            }
        }
    }
}
