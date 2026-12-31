pragma ComponentBehavior: Bound

import QtQuick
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

    readonly property string widgetTitle: i18n.tr("Down & Up Scope")
    readonly property string widgetContext: Network.connected ? (Network.wifi ? i18n.tr("WI-FI") : i18n.tr("WIRED")) : i18n.tr("OFFLINE")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 420
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 260
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
    readonly property int scopeHeight: Math.max(48, Math.floor((contentHeight - itemSpacing) / 2))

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
    readonly property real downScale: fixedScale > 0 ? fixedScale : NetUtils.niceMax(Math.max(NetUtils.peakOf(downWindow) || 0, NetUtils.peakOf(Telemetry.previousWindow("netDown")) || 0))
    readonly property real upScale: fixedScale > 0 ? fixedScale : NetUtils.niceMax(Math.max(NetUtils.peakOf(upWindow) || 0, NetUtils.peakOf(Telemetry.previousWindow("netUp")) || 0))
    readonly property bool downRateAvailable: NetUtils.valid(Network.downloadSpeed) && Number(Network.downloadSpeed) >= 0
    readonly property bool upRateAvailable: NetUtils.valid(Network.uploadSpeed) && Number(Network.uploadSpeed) >= 0

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Down & Up Scope")

        UiScope {
            width: parent.width
            height: root.scopeHeight
            label: root.compactMode ? i18n.tr("DOWN") : i18n.tr("DOWN") + " · " + NetUtils.fmt(root.downScale / 4) + "/s/DIV"
            context: root.downRateAvailable ? Network.formatRate(Network.downloadSpeed) : ""
            available: root.downRateAvailable
            samples: root.downWindow
            previous: Telemetry.previousWindow("netDown")
            maximum: root.downScale
            tone: "cue"
            unavailableText: i18n.tr("Collecting samples from the shared network provider.")
        }

        UiScope {
            width: parent.width
            height: root.scopeHeight
            label: root.compactMode ? i18n.tr("UP") : i18n.tr("UP") + " · " + NetUtils.fmt(root.upScale / 4) + "/s/DIV"
            context: root.upRateAvailable ? Network.formatRate(Network.uploadSpeed) : ""
            available: root.upRateAvailable
            samples: root.upWindow
            previous: Telemetry.previousWindow("netUp")
            maximum: root.upScale
            tone: "cue"
            unavailableText: i18n.tr("Collecting samples from the shared network provider.")
        }
    }
}
