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

    readonly property string widgetTitle: i18n.tr("Upcoming Events")
    readonly property string widgetContext: root.upcomingEvents.length > 0 ? i18n.tr("%1 UPCOMING").arg(root.upcomingEvents.length) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 320
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 240
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(120, scrollArea.contentHeight)

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-calendar"
    }

    readonly property var sharedEvents: CalUtils.toEventArray(root.hostCalendarEvents)

    readonly property var upcomingEvents: {
        const todayIso = CalUtils.isoDateForDay(Time.date, Time.date.getDate());
        return root.sharedEvents.filter(ev => {
            const k = CalUtils.eventDateKey(ev);
            return k === "" || k >= todayIso;
        });
    }

    function eventLabel(ev) {
        return String((ev && (ev.title || ev.summary || ev.name)) || i18n.tr("Event"));
    }

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("Upcoming Events")

        Column {
            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: root.sharedEvents.length === 0
                width: parent.width
                kind: "empty"
                glyph: "calendar"
                message: i18n.tr("Dates-only view — no shared events configured.")
            }

            UiState {
                visible: root.sharedEvents.length > 0 && root.upcomingEvents.length === 0
                width: parent.width
                kind: "empty"
                glyph: "calendar"
                message: i18n.tr("No upcoming shared events.")
            }

            Repeater {
                model: root.upcomingEvents

                delegate: UiDetailRow {
                    required property var modelData

                    width: scrollArea.width
                    glyph: "calendar"
                    label: root.eventLabel(modelData)
                    value: CalUtils.eventWhen(modelData)
                }
            }
        }
    }
}
