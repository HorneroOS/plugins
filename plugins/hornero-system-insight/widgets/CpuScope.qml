pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../SystemInsightUtils.js" as Utils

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

    readonly property string widgetTitle: i18n.tr("CPU Scope")
    readonly property string widgetContext: Utils.pct(System.cpuPerc)

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 380
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 200
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
    readonly property bool showMeterRow: contentHeight >= 150
    readonly property int scopeHeight: Math.max(56, contentHeight - (showMeterRow ? meterRow.implicitHeight + itemSpacing : 0))

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "system"
    }

    Translations {
        id: i18n

        pluginId: "hornero-system-insight"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-system-insight"
    }

    readonly property int warnPercent: Utils.clampWarnPercent(pluginSettings.value("warnPercent", 85))

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("CPU Scope")

        UiScope {
            width: parent.width
            height: root.scopeHeight
            label: root.compactMode ? i18n.tr("CPU") : i18n.tr("CPU") + " · 25 %/DIV"
            context: Utils.pct(System.cpuPerc)
            samples: Telemetry.window("cpu")
            previous: Telemetry.previousWindow("cpu")
            unavailableText: i18n.tr("Collecting samples from the shared system provider.")
        }

        UiMeterRow {
            id: meterRow

            visible: root.showMeterRow
            width: parent.width
            label: i18n.tr("CPU")
            value: System.cpuPerc
            valueText: Utils.pct(System.cpuPerc)
            threshold: root.warnPercent / 100
        }
    }
}
