pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../PortWatchStore.js" as Store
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
    property string hostInstanceId: ""
    property string hostScreenName: ""

    readonly property string widgetTitle: i18n.tr("Watched Ports")
    readonly property string widgetContext: watchedRows.length > 0 ? i18n.tr("%1 WATCHED").arg(watchedRows.length) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 320
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 120
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-port-watch"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-port-watch"
        instanceId: root.hostInstanceId
    }

    readonly property string protocolMode: String(pluginSettings.value("protocols", "tcp"))
    readonly property int refreshSeconds: Math.max(2, Math.min(120, Number(pluginSettings.value("refreshSeconds", 10)) || 10))
    readonly property string watchSetting: String(pluginSettings.value("watchedPorts", ""))
    readonly property var watched: Store.parseWatch(watchSetting)
    readonly property var watchedRows: Store.watchedStatuses(poller.sockets, watched, protocolMode)

    PortPoller {
        id: poller

        visible: false
        refreshSeconds: root.refreshSeconds
        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Watched Ports")

        UiState {
            visible: poller.failed
            width: parent.width
            kind: "error"
            message: i18n.tr("The socket table could not be read (is `ss` installed?).")
        }

        UiState {
            visible: !poller.failed && root.watched.length === 0
            width: parent.width
            kind: "empty"
            glyph: "plug-connected"
            message: i18n.tr("Add ports to watchedPorts in Settings (for example 3000, 5173).")
        }

        UiState {
            visible: !poller.failed && root.watched.length > 0 && !poller.loaded
            width: parent.width
            kind: "loading"
            message: i18n.tr("Reading the socket table…")
        }

        Flow {
            visible: !poller.failed && poller.loaded && root.watchedRows.length > 0
            width: parent.width
            spacing: root.compactMode ? Theme.spacing.small : Theme.spacing.smaller

            Repeater {
                model: root.watchedRows

                delegate: UiChip {
                    required property var modelData
                    readonly property var item: modelData

                    glyph: item.listening ? "plug-connected" : "circle"
                    text: ":" + item.port + " " + (item.listening ? (item.process.length > 0 && !root.compactMode ? item.process : i18n.tr("LISTENING")) : i18n.tr("FREE"))
                    tone: !item.listening ? "neutral" : item.reach === 2 ? "signal" : item.reach === 1 ? "cue" : "phosphor"
                }
            }
        }
    }
}
