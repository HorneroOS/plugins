pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit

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

    readonly property string widgetTitle: i18n.tr("Today")
    readonly property string widgetContext: i18n.formatDateTime(Time.date, "dddd")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 280
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 130
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210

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
    readonly property string dateStyle: {
        const value = String(pluginSettings.value("dateStyle", "long"));
        return value === "short" || value === "iso" ? value : "long";
    }
    readonly property string dateFormat: dateStyle === "iso" ? "yyyy-MM-dd" : dateStyle === "short" ? "d MMM yyyy" : "d MMMM yyyy"

    Column {
        id: column

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Calendar: %1").arg(i18n.formatDateTime(Time.date, "dddd, d MMMM yyyy"))

        UiText {
            width: parent.width
            role: root.compactMode ? "readout" : "display"
            text: i18n.formatDateTime(Time.date, root.twentyFourHour ? "HH:mm" : "h:mm ap")
        }

        UiText {
            width: parent.width
            role: "body"
            text: i18n.formatDateTime(Time.date, "dddd")
            elide: Text.ElideRight
        }

        UiText {
            width: parent.width
            role: "caption"
            text: i18n.formatDateTime(Time.date, root.dateFormat)
            elide: Text.ElideRight
        }

        UiText {
            visible: root.showShellTime
            width: parent.width
            role: "caption"
            text: Time.timeStr
            elide: Text.ElideRight
        }
    }
}
