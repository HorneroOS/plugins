pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../MoonUtils.js" as MoonUtils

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

    readonly property string widgetTitle: i18n.tr("Lunar Almanac")
    readonly property string widgetContext: i18n.tr("Approximate")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 300
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 180
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 220
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-moon-phase"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-moon-phase"
    }

    readonly property bool showAge: pluginSettings.value("showAge", true) !== false
    readonly property bool showNextPhases: pluginSettings.value("showNextPhases", true) !== false
    readonly property string dataDensity: {
        const value = String(pluginSettings.value("dataDensity", "standard"));
        return (value === "compact" || value === "detailed") ? value : "standard";
    }
    readonly property bool detailedDensity: dataDensity === "detailed" && !root.compactMode

    property real ageDays: MoonUtils.computeAgeDays(Time.date)
    readonly property int phaseIndex: MoonUtils.phaseIndex(ageDays)
    readonly property real daysToNew: MoonUtils.daysToNew(ageDays)
    readonly property real daysToFull: MoonUtils.daysToFull(ageDays)

    function phaseName() {
        switch (phaseIndex) {
        case 0:
            return i18n.tr("New Moon");
        case 1:
            return i18n.tr("Waxing Crescent");
        case 2:
            return i18n.tr("First Quarter");
        case 3:
            return i18n.tr("Waxing Gibbous");
        case 4:
            return i18n.tr("Full Moon");
        case 5:
            return i18n.tr("Waning Gibbous");
        case 6:
            return i18n.tr("Last Quarter");
        default:
            return i18n.tr("Waning Crescent");
        }
    }

    function refresh() {
        ageDays = MoonUtils.computeAgeDays(Time.date);
    }

    Component.onCompleted: refresh()
    onVisibleChanged: if (visible)
        refresh()

    Connections {
        target: Time

        function onHoursChanged() {
            root.refresh();
        }
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Lunar Almanac")

        UiText {
            width: parent.width
            role: "subtitle"
            elide: Text.ElideRight
            text: root.phaseName()
        }

        UiDetailRow {
            visible: root.showAge
            width: parent.width
            label: i18n.tr("Age")
            value: i18n.tr("~%1 days").arg(root.ageDays.toFixed(1))
        }

        UiDetailRow {
            visible: root.showNextPhases
            width: parent.width
            label: i18n.tr("Next full")
            value: i18n.tr("in ~%1 days").arg(root.daysToFull.toFixed(1))
        }

        UiDetailRow {
            visible: root.showNextPhases
            width: parent.width
            label: i18n.tr("Next new")
            value: i18n.tr("in ~%1 days").arg(root.daysToNew.toFixed(1))
        }

        UiText {
            visible: root.detailedDensity && root.contentHeight >= 145
            width: parent.width
            role: "caption"
            text: i18n.tr("Approximate: a simple model of the lunar cycle, not an ephemeris.")
        }
    }
}
