pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "../NetworkUtils.js" as NetUtils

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

    readonly property string widgetTitle: i18n.tr("Throughput")
    readonly property string widgetContext: Network.connected ? (Network.wifi ? i18n.tr("WI-FI") : i18n.tr("WIRED")) : i18n.tr("OFFLINE")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 280
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 150
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "network"
    }

    Translations {
        id: i18n

        pluginId: "hornero-network-scope"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-network-scope"
    }

    readonly property string scaleSetting: String(pluginSettings.value("scale", "auto"))
    readonly property real fixedScale: NetUtils.fixedScaleBytes(scaleSetting)
    readonly property var downWindow: Telemetry.window("netDown")
    readonly property var upWindow: Telemetry.window("netUp")
    readonly property real downMax: fixedScale > 0 ? fixedScale : 0
    readonly property real upMax: fixedScale > 0 ? fixedScale : 0
    readonly property bool downRateAvailable: NetUtils.valid(Network.downloadSpeed) && Number(Network.downloadSpeed) >= 0
    readonly property bool upRateAvailable: NetUtils.valid(Network.uploadSpeed) && Number(Network.uploadSpeed) >= 0

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Throughput")

        RowLayout {
            width: parent.width
            spacing: Theme.spacing.normal

            UiMetric {
                Layout.fillWidth: true
                size: "value"
                well: !root.compactMode
                label: i18n.tr("DOWN")
                value: root.downRateAvailable ? Network.formatRate(Network.downloadSpeed) : ""
                available: root.downRateAvailable
            }

            UiSparkline {
                visible: !root.compactMode && root.downRateAvailable
                Layout.preferredWidth: Math.max(72, Math.round(root.contentWidth * 0.38))
                Layout.preferredHeight: Math.round(22 * Math.max(0.85, Math.min(1.4, root.hostScale)))
                values: root.downWindow
                minimum: 0
                maximum: root.downMax
                tone: "cue"
                accessibleName: i18n.tr("Download sparkline")
            }
        }

        RowLayout {
            width: parent.width
            spacing: Theme.spacing.normal

            UiMetric {
                Layout.fillWidth: true
                size: "value"
                well: !root.compactMode
                label: i18n.tr("UP")
                value: root.upRateAvailable ? Network.formatRate(Network.uploadSpeed) : ""
                available: root.upRateAvailable
            }

            UiSparkline {
                visible: !root.compactMode && root.upRateAvailable
                Layout.preferredWidth: Math.max(72, Math.round(root.contentWidth * 0.38))
                Layout.preferredHeight: Math.round(22 * Math.max(0.85, Math.min(1.4, root.hostScale)))
                values: root.upWindow
                minimum: 0
                maximum: root.upMax
                tone: "cue"
                accessibleName: i18n.tr("Upload sparkline")
            }
        }
    }
}
