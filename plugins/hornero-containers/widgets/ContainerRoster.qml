pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "../ContainersStore.js" as Store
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

    readonly property string widgetTitle: i18n.tr("Container Roster")
    readonly property string widgetContext: poller.loaded && !poller.failed ? i18n.tr("%1 RUNNING").arg(runningCount) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 380
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 300
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 260
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(140, scrollArea.contentHeight)

    Translations {
        id: i18n

        pluginId: "hornero-containers"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-containers"
        instanceId: root.hostInstanceId
    }

    readonly property string runtimeMode: String(pluginSettings.value("runtime", "auto"))
    readonly property bool showStopped: pluginSettings.value("showStopped", true) !== false
    readonly property bool showPorts: pluginSettings.value("showPorts", true) !== false
    readonly property int maxRows: Math.max(3, Math.min(20, Number(pluginSettings.value("maxRows", 8)) || 8))
    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 15)) || 15))

    readonly property int runningCount: poller.all.filter(c => c.state === "running").length
    readonly property var shownRows: Store.arrange(poller.all, showStopped, maxRows)

    ContainerPoller {
        id: poller

        visible: false
        runtimeMode: root.runtimeMode
        refreshSeconds: root.refreshSeconds
        active: root.visible && Theme.experience !== "gaming"
    }

    function chipTone(s) {
        return s === "running" ? "phosphor" : (s === "paused" || s === "restarting") ? "cue" : s === "dead" ? "alert" : "neutral";
    }

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("Container Roster")

        Column {
            id: column

            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: poller.loaded && poller.failed
                width: parent.width
                kind: "error"
                message: i18n.tr("No container runtime answered. Install Podman or Docker, or start its service, then pick it in Settings.")
            }

            UiState {
                visible: !poller.loaded
                width: parent.width
                kind: "loading"
                message: i18n.tr("Asking the container runtime…")
            }

            UiState {
                visible: poller.loaded && !poller.failed && root.shownRows.length === 0
                width: parent.width
                kind: "empty"
                glyph: "server"
                message: poller.all.length === 0 ? i18n.tr("No containers on this machine.") : i18n.tr("Nothing is running. Stopped containers are hidden.")
            }

            Repeater {
                model: poller.failed ? [] : root.shownRows

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    readonly property var c: modelData

                    width: column.width
                    height: body.implicitHeight + Theme.padding.normal * 2
                    radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                    color: Theme.palette.sunken
                    border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
                    Accessible.name: i18n.tr("%1, %2").arg(c.name).arg(c.state)

                    ColumnLayout {
                        id: body

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: Theme.padding.normal
                            rightMargin: Theme.padding.normal
                        }
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spacing.small

                            UiText {
                                Layout.fillWidth: true
                                role: "subtitle"
                                text: row.c.name
                                elide: Text.ElideRight
                                color: row.c.state === "running" ? Theme.palette.ink : Theme.palette.inkMuted
                            }

                            UiChip {
                                text: (row.c.state || "?").toUpperCase()
                                tone: root.chipTone(row.c.state)
                            }
                        }

                        UiText {
                            Layout.fillWidth: true
                            role: "caption"
                            text: row.c.image + (row.c.status.length > 0 && !root.compactMode ? " · " + row.c.status : "")
                            elide: Text.ElideRight
                            color: Theme.palette.inkMuted
                        }

                        UiText {
                            Layout.fillWidth: true
                            visible: root.showPorts && !root.compactMode && row.c.ports.length > 0
                            role: "value"
                            text: row.c.ports
                            elide: Text.ElideRight
                            color: Theme.palette.inkMuted
                        }
                    }
                }
            }

            UiText {
                visible: poller.loaded && !poller.failed && poller.all.length > root.shownRows.length
                width: parent.width
                role: "caption"
                horizontalAlignment: Text.AlignHCenter
                text: i18n.tr("%1 more not shown").arg(poller.all.length - root.shownRows.length)
                color: Theme.palette.inkMuted
            }
        }
    }
}
