import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "LibraryLogic.js" as Logic

// Hornero Game Library (dashboard surface): local-only, read-only discovery
// of installed Steam, Heroic, Lutris, and Epic Games Launcher titles with
// instant search and safe launcher URI activation. Scans only on demand; zero
// background polling, never reads auth tokens or credentials.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "none"
    property string hostSurface: "dashboard"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? Math.min(720, hostAvailableWidth) : 520

    property string storeFilter: "all"
    property string searchQuery: ""

    implicitWidth: contentWidth
    implicitHeight: card.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-game-library"
    }

    LibraryData {
        id: lib
    }

    readonly property var visibleGames: Logic.filterAndSort(lib.games, root.storeFilter, root.searchQuery, lib.maxResults)

    onVisibleChanged: if (visible)
        lib.ensureLoaded()
    Component.onCompleted: if (visible)
        lib.ensureLoaded()

    UiCard {
        id: card

        anchors.fill: parent
        title: i18n.tr("Game Library")
        glyph: "device-gamepad-2"
        channel: 14
        Accessible.name: i18n.tr("Game Library")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiTextField {
                    id: searchBox

                    Layout.fillWidth: true
                    placeholderText: i18n.tr("Filter installed games…")
                    accessibleName: i18n.tr("Filter installed games")
                    onTextChanged: root.searchQuery = text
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

            Flow {
                width: parent.width
                spacing: Theme.spacing.smaller

                Repeater {
                    model: [
                        { id: "all", label: i18n.tr("All") },
                        { id: "steam", label: "Steam" },
                        { id: "heroic", label: "Heroic" },
                        { id: "lutris", label: "Lutris" },
                        { id: "epic", label: "Epic" }
                    ]

                    UiButton {
                        required property var modelData

                        variant: root.storeFilter === modelData.id ? "primary" : "quiet"
                        text: modelData.label
                        tooltipText: i18n.tr("Filter by %1").arg(modelData.label)
                        accessibleName: i18n.tr("Filter by %1").arg(modelData.label)
                        onClicked: root.storeFilter = modelData.id
                    }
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

            UiState {
                visible: lib.hasScanned && lib.games.length > 0 && root.visibleGames.length === 0
                width: parent.width
                kind: "empty"
                glyph: "search"
                message: i18n.tr("No installed games match your filter.")
            }

            UiScrollArea {
                visible: root.visibleGames.length > 0
                width: parent.width
                height: Math.min(340, Math.max(88, gameCol.implicitHeight))
                accessibleName: i18n.tr("Installed games")

                Column {
                    id: gameCol

                    width: parent.width - 8
                    spacing: Theme.spacing.smaller

                    Repeater {
                        model: root.visibleGames

                        delegate: Rectangle {
                            id: row

                            required property var modelData
                            readonly property string sizeText: Logic.formatSizeGib(modelData.sizeBytes)
                            readonly property bool launchable: Logic.launchUri(modelData).length > 0

                            width: gameCol.width
                            height: body.implicitHeight + Theme.padding.normal * 2
                            radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                            color: Theme.palette.sunken
                            border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                            border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule

                            RowLayout {
                                id: body

                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: Theme.padding.normal
                                    rightMargin: Theme.padding.normal
                                }
                                spacing: Theme.spacing.small

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    UiText {
                                        Layout.fillWidth: true
                                        role: "subtitle"
                                        text: row.modelData.title
                                        elide: Text.ElideRight
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: Theme.spacing.smaller

                                        UiChip {
                                            text: row.modelData.storeLabel
                                            tone: row.modelData.store === "steam" ? "signal" : (row.modelData.store === "heroic" || row.modelData.store === "epic") ? "cue" : "phosphor"
                                        }

                                        UiChip {
                                            visible: (row.modelData.runtime || "").length > 0
                                            text: row.modelData.runtime
                                            tone: "neutral"
                                        }

                                        UiText {
                                            visible: row.sizeText.length > 0
                                            role: "caption"
                                            color: Theme.palette.inkMuted
                                            text: row.sizeText
                                        }
                                    }
                                }

                                UiButton {
                                    visible: row.launchable
                                    variant: "primary"
                                    glyph: "player-play"
                                    text: i18n.tr("Launch")
                                    tooltipText: i18n.tr("Launch %1 via %2").arg(row.modelData.title).arg(row.modelData.storeLabel)
                                    accessibleName: i18n.tr("Launch %1").arg(row.modelData.title)
                                    onClicked: lib.launchGame(row.modelData)
                                }

                                UiChip {
                                    visible: !row.launchable
                                    text: i18n.tr("Read-only")
                                    tone: "neutral"
                                }
                            }
                        }
                    }
                }
            }

            UiText {
                width: parent.width
                role: "caption"
                wrapMode: Text.WordWrap
                color: Theme.palette.inkMuted
                text: lib.hasScanned
                    ? (lib.truncated
                        ? i18n.tr("%1 installed locally (manifest scan cap reached) · on-demand scan only, no network.").arg(i18n.formatNumber(lib.games.length))
                        : i18n.tr("%1 installed locally · on-demand scan only, no network.").arg(i18n.formatNumber(lib.games.length)))
                    : i18n.tr("Reads local Steam, Heroic, Lutris, and Epic files on demand only.")
            }
        }
    }
}
