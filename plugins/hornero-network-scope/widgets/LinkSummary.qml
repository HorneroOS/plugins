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

    readonly property string widgetTitle: i18n.tr("Link & Totals")
    readonly property string widgetContext: Network.connected ? (Network.wifi ? i18n.tr("WI-FI") : i18n.tr("WIRED")) : i18n.tr("OFFLINE")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 300
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 200
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 230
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

    readonly property bool showTotals: pluginSettings.value("showSessionTotals", true) !== false
    readonly property bool showNetworkName: pluginSettings.value("showNetworkName", false) === true
    readonly property bool totalsAvailable: NetUtils.valid(Network.downloadTotal) && NetUtils.valid(Network.uploadTotal) && Number(Network.downloadTotal) >= 0 && Number(Network.uploadTotal) >= 0

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Link & Totals")

        UiDetailRow {
            width: parent.width
            glyph: Network.wifi ? "wifi" : Network.connected ? "plug-connected" : "wifi-off"
            label: i18n.tr("Link")
            value: Network.connected ? (Network.wifi ? i18n.tr("WI-FI") : i18n.tr("WIRED")) : i18n.tr("OFFLINE")
        }

        UiMeterRow {
            visible: Network.wifi
            width: parent.width
            label: i18n.tr("WI-FI")
            labelWidth: 52
            value: Network.signalStrength / 100
            valueText: Network.signalStrength >= 0 ? Network.signalStrength + " %" : ""
            available: Network.signalStrength >= 0
            threshold: 1.01
        }

        UiDetailRow {
            visible: root.showNetworkName && Network.wifi && Network.ssid.length > 0
            width: parent.width
            glyph: "wifi"
            label: i18n.tr("Network")
            value: Network.ssid
        }

        UiStack {
            visible: root.showTotals
            width: parent.width
            compact: root.compactMode

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("SESSION DOWN")
                value: NetUtils.fmt(Network.downloadTotal)
                available: root.totalsAvailable
            }

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("SESSION UP")
                value: NetUtils.fmt(Network.uploadTotal)
                available: root.totalsAvailable
            }
        }
    }
}
