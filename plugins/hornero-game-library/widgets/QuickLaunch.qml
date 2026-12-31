pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import ".." as Plugin
import "../LibraryLogic.js" as Logic

// Game Library desktop widget: scrollable grid of local games adapting
// columns to hostAvailableWidth with 1-click launching.
Item {
    id: root

    property int hostAvailableWidth: 440
    property int hostAvailableHeight: 260
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(200, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 440)
    readonly property int contentHeight: Math.max(120, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 260)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 280
    readonly property int gridColumns: root.contentWidth >= 480 ? 3 : root.contentWidth >= 300 ? 2 : 1

    readonly property var recentGames: Logic.filterAndSort(lib.games, "all", "", lib.maxResults)
    readonly property string widgetTitle: i18n.tr("Quick Launch")
    readonly property string widgetContext: lib.hasScanned ? i18n.formatNumber(lib.games.length) : ""

    implicitWidth: 440
    implicitHeight: 260

    Translations {
        id: i18n

        pluginId: "hornero-game-library"
    }

    Plugin.LibraryData {
        id: lib
    }

    onVisibleChanged: if (visible)
        lib.ensureLoaded()
    Component.onCompleted: if (visible)
        lib.ensureLoaded()

    Column {
        id: rootCol

        width: root.contentWidth
        height: root.contentHeight
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Quick Launch")

        RowLayout {
            id: headerRow

            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                Layout.fillWidth: true
                role: "caption"
                elide: Text.ElideRight
                text: lib.hasScanned ? i18n.tr("%1 games").arg(i18n.formatNumber(lib.games.length)) : i18n.tr("Game Library")
            }

            UiButton {
                variant: "quiet"
                glyph: "refresh"
                enabled: !lib.scanning
                tooltipText: i18n.tr("Rescan local game manifests")
                accessibleName: i18n.tr("Rescan game library")
                onClicked: lib.refresh()
            }
        }

        UiState {
            visible: lib.scanning && !lib.hasScanned
            width: parent.width
            kind: "loading"
            message: i18n.tr("Scanning local Steam, Heroic, Lutris, and Epic manifests…")
        }

        UiState {
            visible: lib.hasScanned && lib.games.length === 0
            width: parent.width
            kind: "empty"
            glyph: "device-gamepad-2"
            message: i18n.tr("No local games found. Install games via Steam, Heroic, Lutris, or Epic Games Launcher, then refresh.")
        }

        UiScrollArea {
            visible: root.recentGames.length > 0
            width: parent.width
            height: Math.max(48, root.contentHeight - headerRow.height - rootCol.spacing)
            accessibleName: i18n.tr("Installed games")

            Grid {
                id: gameGrid

                readonly property int scrollInnerWidth: Math.max(120, parent.width - 8)
                readonly property int tileWidth: Math.max(100, Math.floor((scrollInnerWidth - (root.gridColumns - 1) * Theme.spacing.small) / root.gridColumns))

                width: scrollInnerWidth
                columns: root.gridColumns
                columnSpacing: Theme.spacing.small
                rowSpacing: Theme.spacing.small

                Repeater {
                    model: root.recentGames

                    delegate: Rectangle {
                        id: tile

                        required property var modelData
                        readonly property bool launchable: Logic.launchUri(tile.modelData).length > 0

                        width: gameGrid.tileWidth
                        height: tileBody.implicitHeight + Theme.padding.small * 2
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule

                        RowLayout {
                            id: tileBody

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Theme.padding.normal
                            anchors.rightMargin: Theme.padding.small
                            spacing: Theme.spacing.small

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                UiText {
                                    Layout.fillWidth: true
                                    role: "body"
                                    text: tile.modelData.title
                                    elide: Text.ElideRight
                                }

                                Row {
                                    spacing: Theme.spacing.small

                                    UiChip {
                                        text: tile.modelData.storeLabel
                                        tone: tile.modelData.store === "steam" ? "signal" : (tile.modelData.store === "heroic" || tile.modelData.store === "epic") ? "cue" : "phosphor"
                                    }

                                    UiChip {
                                        visible: !root.compactLayout && (tile.modelData.runtime || "").length > 0
                                        text: tile.modelData.runtime
                                        tone: "neutral"
                                    }
                                }
                            }

                            UiButton {
                                visible: tile.launchable
                                variant: "primary"
                                glyph: "player-play"
                                text: root.gridColumns === 1 && !root.compactLayout ? i18n.tr("Launch") : ""
                                tooltipText: i18n.tr("Launch %1 via %2").arg(tile.modelData.title).arg(tile.modelData.storeLabel)
                                accessibleName: i18n.tr("Launch %1").arg(tile.modelData.title)
                                onClicked: lib.launchGame(tile.modelData)
                            }

                            UiChip {
                                visible: !tile.launchable
                                text: i18n.tr("Read-only")
                                tone: "neutral"
                            }
                        }
                    }
                }
            }
        }
    }
}
