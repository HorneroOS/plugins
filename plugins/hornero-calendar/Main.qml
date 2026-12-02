import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Calendar 3.0 (PluginKit 3, Hornero Signal): desktop widget over
// the shared `time` provider. The host owns the module frame, header,
// position, size and edit mode; this entrypoint lays out content in the
// host's content box: a display clock, the full locale date and the current
// month as a square-celled grid with today in `signal`. Cells come from the
// local calendar fields of Time.date with UTC day math (DATE-LOGIC), so DST
// transitions cannot shift a cell. PluginKit has no calendar or events
// source, so the widget shows the calendar itself and nothing else: no
// fabricated events. Month and weekday names come from
// Translations.formatDateTime in the resolved locale; the locale's
// first-weekday is not exposed by the facade, so the week start is a typed
// setting rather than a guess.
Item {
    id: root

    // Host context: the desktop host injects the content box.
    property string hostSurface: "desktop"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property string hostScreenName: ""
    property var hostCalendarEvents: null

    // Host frame header (shell docs/PLUGINS.md "Desktop widgets").
    readonly property string widgetTitle: i18n.tr("Calendar")
    readonly property string widgetContext: i18n.formatDateTime(Time.date, "MMMM yyyy")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 300

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-calendar"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-calendar"
    }

    readonly property bool twentyFourHour: pluginSettings.value("twentyFourHour", true) !== false
    readonly property bool showShellTime: pluginSettings.value("showShellTime", false) === true
    readonly property bool showMonthGrid: pluginSettings.value("showMonthGrid", true) !== false
    readonly property string dateStyle: {
        const value = String(pluginSettings.value("dateStyle", "long"));
        return value === "short" || value === "iso" ? value : "long";
    }
    readonly property string dateFormat: dateStyle === "iso" ? "yyyy-MM-dd" : dateStyle === "short" ? "d MMM yyyy" : "d MMMM yyyy"
    readonly property string weekStart: {
        const value = pluginSettings.value("weekStart", "monday");
        return value === "sunday" ? "sunday" : "monday";
    }

    // DATE-LOGIC-BEGIN (pure JS on calendar fields, UTC day math)
    function daysInMonth(year, month) {
        return new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
    }
    function firstWeekday(year, month) {
        return new Date(Date.UTC(year, month, 1)).getUTCDay();
    }
    function monthCells(year, month, weekStartDay) {
        const blanks = (firstWeekday(year, month) - weekStartDay + 7) % 7;
        const total = blanks + daysInMonth(year, month);
        const cells = [];
        for (let i = 0; i < blanks; i++)
            cells.push(0);
        for (let day = 1; day <= daysInMonth(year, month); day++)
            cells.push(day);
        while (cells.length % 7 !== 0)
            cells.push(0);
        return cells;
    }
    // DATE-LOGIC-END

    readonly property int weekStartDay: weekStart === "sunday" ? 0 : 1
    readonly property var cells: monthCells(Time.date.getFullYear(), Time.date.getMonth(), weekStartDay)
    readonly property int gap: 2
    readonly property int cellWidth: Math.max(18, Math.floor((contentWidth - gap * 6) / 7))
    readonly property int cellHeight: 26

    function weekdayHeaders() {
        // 1 January 2024 was a Monday; noon local dates that week
        // format to the resolved locale's weekday abbreviations.
        const names = [];
        for (let i = 0; i < 7; i++) {
            const offset = (weekStartDay + i + 6) % 7;
            names.push(i18n.formatDateTime(new Date(2024, 0, 1 + offset, 12, 0, 0), "ddd"));
        }
        return names;
    }
    readonly property var headers: weekdayHeaders()

    // Column index (0 = first column) of Saturday and Sunday for muting.
    function isWeekend(column) {
        const day = (weekStartDay + column) % 7;
        return day === 0 || day === 6;
    }

    function _toEventArray(raw) {
        if (!raw || typeof raw.length !== "number")
            return [];
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const ev = raw[i];
            if (ev && typeof ev === "object")
                out.push(ev);
        }
        return out;
    }

    function _pad2(n) {
        return n < 10 ? "0" + String(n) : String(n);
    }

    function isoDateForDay(day) {
        if (day <= 0)
            return "";
        return String(Time.date.getFullYear()) + "-" + _pad2(Time.date.getMonth() + 1) + "-" + _pad2(day);
    }

    function eventDateKey(ev) {
        if (!ev)
            return "";
        if (typeof ev.date === "string" && ev.date.length >= 10)
            return ev.date.slice(0, 10);
        if (typeof ev.start === "string" && ev.start.length >= 10)
            return ev.start.slice(0, 10);
        if (typeof ev.startMs === "number" && isFinite(ev.startMs)) {
            const d = new Date(ev.startMs);
            return String(d.getFullYear()) + "-" + _pad2(d.getMonth() + 1) + "-" + _pad2(d.getDate());
        }
        return "";
    }

    readonly property var sharedEvents: {
        const fromHost = _toEventArray(root.hostCalendarEvents);
        if (fromHost.length > 0)
            return fromHost;
        return _toEventArray(typeof Time.events !== "undefined" ? Time.events : null);
    }

    readonly property var eventDayMap: {
        const map = {};
        for (let i = 0; i < root.sharedEvents.length; i++) {
            const k = root.eventDateKey(root.sharedEvents[i]);
            if (k)
                map[k] = true;
        }
        return map;
    }

    readonly property var upcomingEvents: {
        const todayIso = root.isoDateForDay(Time.date.getDate());
        return root.sharedEvents.filter(ev => {
            const k = root.eventDateKey(ev);
            return k === "" || k >= todayIso;
        }).slice(0, 3);
    }

    function eventLabel(ev) {
        return String((ev && (ev.title || ev.summary || ev.name)) || i18n.tr("Event"));
    }

    function eventWhen(ev) {
        if (!ev)
            return "";
        const time = typeof ev.time === "string" ? ev.time : (typeof ev.startTime === "string" ? ev.startTime : "");
        const day = root.eventDateKey(ev);
        if (day && time)
            return day + " " + time;
        return time || day || "";
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: Theme.spacing.smaller
        Accessible.name: i18n.tr("Calendar: %1").arg(i18n.formatDateTime(Time.date, "dddd, d MMMM yyyy"))

        Row {
            spacing: Theme.spacing.normal

            UiText {
                anchors.verticalCenter: parent.verticalCenter
                role: "display"
                text: i18n.formatDateTime(Time.date, root.twentyFourHour ? "HH:mm" : "h:mm ap")
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                UiText {
                    role: "body"
                    text: i18n.formatDateTime(Time.date, "dddd")
                }

                UiText {
                    role: "caption"
                    text: i18n.formatDateTime(Time.date, root.dateFormat)
                }

                UiText {
                    visible: root.showShellTime
                    role: "caption"
                    text: Time.timeStr
                }
            }
        }

        Grid {
            visible: root.showMonthGrid
            columns: 7
            columnSpacing: root.gap
            rowSpacing: root.gap

            Repeater {
                model: root.headers

                delegate: UiText {
                    required property string modelData
                    required property int index

                    width: root.cellWidth
                    horizontalAlignment: Text.AlignHCenter
                    role: "eyebrow"
                    color: Theme.palette.inkMuted
                    text: modelData
                }
            }

            Repeater {
                model: root.cells

                delegate: Rectangle {
                    id: cell

                    required property int modelData
                    required property int index
                    readonly property bool today: modelData > 0 && modelData === Time.date.getDate()

                    width: root.cellWidth
                    height: root.cellHeight
                    radius: Theme.personalityMeta ? Theme.personalityMeta.chipRadius : Theme.rounding.small
                    color: today ? Theme.palette.signal : modelData > 0 ? Theme.palette.sunken : "transparent"
                    border.width: modelData > 0 && !today ? (Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1) : 0
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule

                    UiText {
                        anchors.centerIn: parent
                        role: "value"
                        font.pointSize: Theme.font.size.small
                        font.weight: cell.today ? Font.DemiBold : Font.Normal
                        color: cell.today ? Theme.palette.onSignal : root.isWeekend(cell.index % 7) ? Theme.palette.inkMuted : Theme.palette.ink
                        text: cell.modelData > 0 ? i18n.formatNumber(cell.modelData) : ""
                    }

                    Rectangle {
                        visible: cell.modelData > 0 && !!root.eventDayMap[root.isoDateForDay(cell.modelData)]
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 4
                        height: 4
                        radius: width / 2
                        color: cell.today ? Theme.palette.onSignal : Theme.palette.signal
                    }
                }
            }
        }

        Column {
            visible: root.upcomingEvents.length > 0
            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                role: "eyebrow"
                text: i18n.tr("UPCOMING EVENTS")
            }

            Repeater {
                model: root.upcomingEvents

                delegate: UiDetailRow {
                    required property var modelData

                    width: parent.width
                    label: root.eventLabel(modelData)
                    value: root.eventWhen(modelData)
                }
            }
        }

        UiText {
            visible: root.sharedEvents.length === 0
            width: parent.width
            role: "caption"
            color: Theme.palette.inkMuted
            text: i18n.tr("Dates-only view — no shared events configured.")
        }
    }
}
