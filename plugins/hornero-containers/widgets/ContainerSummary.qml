pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import ".."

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

    readonly property string widgetTitle: i18n.tr("Container Summary")
    readonly property string widgetContext: poller.loaded && !poller.failed ? i18n.tr("%1 TOTAL").arg(poller.all.length) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 280
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 140
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 220

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-containers"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-containers"
    }

    readonly property string runtimeMode: String(pluginSettings.value("runtime", "auto"))
    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 15)) || 15))

    readonly property int runningCount: poller.all.filter(c => c.state === "running").length
    readonly property int pausedCount: poller.all.filter(c => c.state === "paused" || c.state === "restarting").length
    readonly property int stoppedCount: Math.max(0, poller.all.length - runningCount - pausedCount)

    ContainerPoller {
        id: poller

        visible: false
        runtimeMode: root.runtimeMode
        refreshSeconds: root.refreshSeconds
        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Container Summary")

        UiState {
            visible: poller.loaded && poller.failed
            width: parent.width
            kind: "error"
            message: i18n.tr("No container runtime answered.")
        }

        UiState {
            visible: !poller.loaded
            width: parent.width
            kind: "loading"
            message: i18n.tr("Asking the container runtime…")
        }

        UiStack {
            visible: poller.loaded && !poller.failed
            width: parent.width
            compact: root.compactMode

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("RUNNING")
                value: String(root.runningCount)
                tone: root.runningCount > 0 ? "phosphor" : ""
            }

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("STOPPED")
                value: String(root.stoppedCount)
            }

            UiMetric {
                visible: !root.compactMode
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("PAUSED")
                value: String(root.pausedCount)
                tone: root.pausedCount > 0 ? "cue" : ""
            }
        }
    }
}
