pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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

    readonly property string widgetTitle: i18n.tr("Port Table")
    readonly property string widgetContext: poller.loaded && !poller.failed ? i18n.tr("%1 LISTENING").arg(allMatching.length) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 380
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 300
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(140, scrollArea.contentHeight)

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
    readonly property string scopeMode: String(pluginSettings.value("scope", "all"))
    readonly property int maxRows: Math.max(3, Math.min(30, Number(pluginSettings.value("maxRows", 10)) || 10))
    readonly property int refreshSeconds: Math.max(2, Math.min(120, Number(pluginSettings.value("refreshSeconds", 10)) || 10))
    readonly property string watchSetting: String(pluginSettings.value("watchedPorts", ""))
    readonly property bool showProcess: pluginSettings.value("showProcess", true) !== false

    readonly property var watched: Store.parseWatch(watchSetting)
    readonly property var allMatching: Store.compose(poller.sockets, [], protocolMode, scopeMode, 9999)
    readonly property var shownRows: Store.compose(poller.sockets, watched, protocolMode, scopeMode, maxRows)

    PortPoller {
        id: poller

        visible: false
        refreshSeconds: root.refreshSeconds
        active: root.visible && Theme.experience !== "gaming"
    }

    function reachText(r) {
        return r.reach === 2 ? i18n.tr("EXPOSED") : r.reach === 1 ? i18n.tr("LAN") : i18n.tr("LOCAL");
    }

    function reachTone(r) {
        return r.reach === 2 ? "signal" : r.reach === 1 ? "cue" : "phosphor";
    }

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("Port Table")

        Column {
            id: column

            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: poller.failed
                width: parent.width
                kind: "error"
                message: i18n.tr("The socket table could not be read (is `ss` installed?).")
            }

            UiState {
                visible: !poller.failed && !poller.loaded
                width: parent.width
                kind: "loading"
                message: i18n.tr("Reading the socket table…")
            }

            UiState {
                visible: !poller.failed && poller.loaded && root.shownRows.length === 0
                width: parent.width
                kind: "empty"
                glyph: "plug-off"
                message: i18n.tr("Nothing is listening with these filters.")
            }

            Repeater {
                model: poller.failed ? [] : root.shownRows

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    readonly property var s: modelData

                    width: column.width
                    height: line.implicitHeight + Theme.padding.normal * 2
                    radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                    color: Theme.palette.sunken
                    border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
                    Accessible.name: s.listening ? i18n.tr("Port %1 %2, %3").arg(s.port).arg(s.proto).arg(root.reachText(s)) : i18n.tr("Port %1 is free").arg(s.port)

                    RowLayout {
                        id: line

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: Theme.padding.normal
                            rightMargin: Theme.padding.normal
                        }
                        spacing: Theme.spacing.normal

                        UiText {
                            Layout.preferredWidth: root.compactMode ? 48 : 64
                            role: "value"
                            text: String(row.s.port)
                            color: row.s.listening ? Theme.palette.ink : Theme.palette.inkMuted
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            UiText {
                                Layout.fillWidth: true
                                role: "body"
                                elide: Text.ElideRight
                                text: !row.s.listening ? i18n.tr("free") : (root.showProcess ? (row.s.process.length > 0 ? row.s.process : i18n.tr("owner not visible")) : row.s.proto.toUpperCase())
                                color: row.s.listening ? Theme.palette.ink : Theme.palette.inkMuted
                            }

                            UiText {
                                visible: row.s.listening && !root.compactMode
                                Layout.fillWidth: true
                                role: "caption"
                                text: row.s.proto + (root.showProcess && row.s.pid > 0 ? " · pid " + row.s.pid : "")
                                color: Theme.palette.inkMuted
                            }
                        }

                        UiChip {
                            visible: row.s.listening
                            text: root.reachText(row.s)
                            tone: root.reachTone(row.s)
                        }
                    }
                }
            }

            UiText {
                visible: !poller.failed && root.allMatching.length > root.shownRows.length
                width: parent.width
                role: "caption"
                horizontalAlignment: Text.AlignHCenter
                text: i18n.tr("%1 more not shown").arg(root.allMatching.length - root.shownRows.length)
                color: Theme.palette.inkMuted
            }
        }
    }
}
