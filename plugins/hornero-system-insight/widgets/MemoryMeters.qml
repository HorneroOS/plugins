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

    readonly property string widgetTitle: i18n.tr("Memory & Disk")
    readonly property string widgetContext: System.memTotal > 0 ? Utils.gib(System.memUsed) + " / " + Utils.gib(System.memTotal) + " GiB" : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 340
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 220
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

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

    readonly property bool showDisk: pluginSettings.value("showDisk", true) !== false
    readonly property int warnPercent: Utils.clampWarnPercent(pluginSettings.value("warnPercent", 85))

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Memory & Disk")

        UiMeterRow {
            width: parent.width
            label: i18n.tr("MEM")
            value: System.memPerc
            valueText: Utils.pct(System.memPerc)
            available: System.memTotal > 0
            threshold: root.warnPercent / 100
        }

        UiPartition {
            visible: System.memTotal > 0 && root.contentHeight >= 155 && !root.compactMode
            width: parent.width
            total: System.memTotal
            used: System.memUsed
            usedLabel: Utils.gib(System.memUsed) + " GiB"
            available: System.memTotal > 0
        }

        UiMeterRow {
            visible: root.showDisk
            width: parent.width
            label: i18n.tr("DISK")
            value: System.storagePerc
            valueText: Utils.pct(System.storagePerc)
            available: System.storageAvailable
            threshold: root.warnPercent / 100
        }

        UiMetric {
            visible: root.contentHeight >= 180
            width: parent.width
            size: "value"
            label: i18n.tr("MEMORY")
            value: System.memTotal > 0 ? Utils.gib(System.memUsed) + " / " + Utils.gib(System.memTotal) : ""
            unit: "GiB"
            available: System.memTotal > 0
        }
    }
}
