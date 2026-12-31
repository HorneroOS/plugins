pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../AgendaUtils.js" as AgendaUtils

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

    readonly property string widgetTitle: i18n.tr("Day Focus")
    readonly property string widgetContext: i18n.formatDateTime(Time.date, "dddd")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 280
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 160
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-agenda"
    }

    readonly property int localYear: Time.date.getFullYear()
    readonly property int localMonth: Time.date.getMonth()
    readonly property int localDay: Time.date.getDate()

    readonly property var sharedEvents: AgendaUtils.toEventArray(root.hostCalendarEvents)

    readonly property var upcomingEvents: {
        const todayIso = String(root.localYear) + "-" + AgendaUtils.pad2(root.localMonth + 1) + "-" + AgendaUtils.pad2(root.localDay);
        return root.sharedEvents.filter(ev => {
            const k = AgendaUtils.eventDateKey(ev);
            return k === "" || k >= todayIso;
        }).slice(0, 2);
    }

    function eventLabel(ev) {
        return String((ev && (ev.title || ev.summary || ev.name)) || i18n.tr("Event"));
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Agenda: %1").arg(i18n.formatDateTime(Time.date, "dddd, d MMMM yyyy"))

        Row {
            spacing: Theme.spacing.normal

            UiText {
                anchors.verticalCenter: parent.verticalCenter
                role: root.compactMode ? "readout" : "display"
                text: i18n.formatNumber(root.localDay)
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                UiText {
                    role: "body"
                    text: i18n.formatDateTime(Time.date, "dddd")
                }

                UiText {
                    role: "caption"
                    text: i18n.formatDateTime(Time.date, "MMMM yyyy")
                }
            }
        }

        Repeater {
            model: root.upcomingEvents

            delegate: UiDetailRow {
                required property var modelData

                width: column.width
                label: root.eventLabel(modelData)
                value: AgendaUtils.eventWhen(modelData)
            }
        }

        UiText {
            visible: root.sharedEvents.length === 0 && root.contentHeight >= 115
            width: parent.width
            role: "caption"
            color: Theme.palette.inkMuted
            text: i18n.tr("Dates-only view — no shared events configured.")
        }
    }
}
