pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../CalendarUtils.js" as CalUtils

Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""
    property string hostScreenName: ""
    property var hostCalendarEvents: null

    readonly property string widgetTitle: i18n.tr("Month Grid")
    readonly property string widgetContext: i18n.formatDateTime(Time.date, "MMMM yyyy")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 300
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 270
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 230
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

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

    readonly property bool showMonthGrid: pluginSettings.value("showMonthGrid", true) !== false
    readonly property string weekStart: String(pluginSettings.value("weekStart", "monday")) === "sunday" ? "sunday" : "monday"
    readonly property int weekStartDay: weekStart === "sunday" ? 0 : 1
    readonly property var cells: CalUtils.monthCells(Time.date.getFullYear(), Time.date.getMonth(), weekStartDay)
    readonly property int rowCount: Math.max(4, Math.ceil(cells.length / 7))
    readonly property int gap: root.compactMode ? 1 : 2
    readonly property int cellWidth: Math.max(18, Math.floor((contentWidth - gap * 6) / 7))
    readonly property int cellHeight: Math.max(20, Math.min(36, Math.floor((contentHeight - headerLabel.implicitHeight - weekdayRow.implicitHeight - itemSpacing * 2 - gap * rowCount) / rowCount)))

    readonly property var headers: {
        const names = [];
        for (let i = 0; i < 7; i++) {
            const offset = (weekStartDay + i + 6) % 7;
            names.push(i18n.formatDateTime(new Date(2024, 0, 1 + offset, 12, 0, 0), "ddd"));
        }
        return names;
    }

    readonly property var sharedEvents: CalUtils.toEventArray(root.hostCalendarEvents)

    readonly property var eventDayMap: {
        const map = {};
        for (let i = 0; i < root.sharedEvents.length; i++) {
            const k = CalUtils.eventDateKey(root.sharedEvents[i]);
            if (k)
                map[k] = true;
        }
        return map;
    }

    function isWeekend(col) {
        const day = (weekStartDay + col) % 7;
        return day === 0 || day === 6;
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Calendar: %1").arg(i18n.formatDateTime(Time.date, "dddd, d MMMM yyyy"))

        UiState {
            visible: !root.showMonthGrid
            width: parent.width
            kind: "empty"
            glyph: "calendar-month"
            message: i18n.tr("Month grid is hidden in Settings.")
        }

        UiText {
            id: headerLabel

            visible: root.showMonthGrid
            role: "eyebrow"
            text: i18n.formatDateTime(Time.date, "MMMM yyyy")
        }

        Row {
            id: weekdayRow

            visible: root.showMonthGrid
            spacing: root.gap

            Repeater {
                model: root.headers

                delegate: UiText {
                    required property string modelData

                    width: root.cellWidth
                    horizontalAlignment: Text.AlignHCenter
                    role: "eyebrow"
                    color: Theme.palette.inkMuted
                    text: modelData
                }
            }
        }

        Grid {
            visible: root.showMonthGrid
            columns: 7
            columnSpacing: root.gap
            rowSpacing: root.gap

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
                        visible: cell.modelData > 0 && !!root.eventDayMap[CalUtils.isoDateForDay(Time.date, cell.modelData)]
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
    }
}
