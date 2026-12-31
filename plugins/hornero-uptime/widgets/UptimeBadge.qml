pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Uptime desktop widget: compact uptime and derived boot-time readout
// over the shared PluginKit System.uptimeSeconds provider.
Item {
    id: root

    property int hostAvailableWidth: 240
    property int hostAvailableHeight: 116
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(140, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 240)
    readonly property int contentHeight: Math.max(76, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 116)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 220

    function fmt(totalSeconds: int): string {
        const d = Math.floor(totalSeconds / 86400);
        const h = Math.floor((totalSeconds % 86400) / 3600);
        const m = Math.floor((totalSeconds % 3600) / 60);
        if (d > 0)
            return d + "d " + h + "h " + m + "m";
        if (h > 0)
            return h + "h " + m + "m";
        return m + "m";
    }

    function bootEpochMs(nowMs: double, uptimeSeconds: int): double {
        return nowMs - uptimeSeconds * 1000;
    }

    readonly property int uptimeSeconds: {
        const value = Number(System.uptimeSeconds);
        return isFinite(value) && value > 0 ? Math.floor(value) : 0;
    }
    readonly property bool hasData: uptimeSeconds > 0

    function bootText(): string {
        if (!hasData)
            return i18n.tr("Unavailable");
        return i18n.formatDateTime(new Date(bootEpochMs(Date.now(), uptimeSeconds)), "yyyy-MM-dd HH:mm");
    }

    readonly property string widgetTitle: i18n.tr("Uptime Badge")
    readonly property string widgetContext: root.hasData ? root.fmt(root.uptimeSeconds) : ""

    implicitWidth: 240
    implicitHeight: Math.max(96, mainCol.implicitHeight)

    Subscription {
        domain: "system"
    }

    Translations {
        id: i18n

        pluginId: "hornero-uptime"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Uptime Badge")

        UiState {
            visible: !root.hasData
            width: parent.width
            kind: "loading"
            message: i18n.tr("Waiting for uptime from the system provider. No value is fabricated.")
        }

        Column {
            visible: root.hasData
            width: parent.width
            spacing: Theme.spacing.small

            GridLayout {
                width: parent.width
                columns: root.compactLayout ? 1 : 2
                columnSpacing: Theme.spacing.small
                rowSpacing: Theme.spacing.small

                UiMetric {
                    Layout.fillWidth: true
                    size: root.compactLayout ? "readout" : "value"
                    label: i18n.tr("Uptime")
                    value: root.fmt(root.uptimeSeconds)
                }

                UiMetric {
                    visible: !root.compactLayout
                    Layout.fillWidth: true
                    size: "value"
                    label: i18n.tr("Booted at")
                    value: root.bootText()
                }
            }

            UiText {
                visible: root.compactLayout
                width: parent.width
                role: "caption"
                elide: Text.ElideRight
                text: i18n.tr("Booted %1").arg(root.bootText())
            }
        }
    }
}
