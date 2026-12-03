import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "LibraryLogic.js" as Logic

// Hornero Game Library (bar surface): compact trigger with a quick-launch popover.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "top"
    property string hostSurface: "bar"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    property string searchQuery: ""

    implicitWidth: indicator.implicitWidth
    implicitHeight: indicator.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-game-library"
    }

    LibraryData {
        id: lib
    }

    readonly property var matches: Logic.filterAndSort(lib.games, "all", root.searchQuery, 6)

    UiButton {
        id: indicator

        variant: "quiet"
        glyph: "device-gamepad-2"
        text: root.hostCompact || root.hostOrientation === "vertical" ? "" : (lib.hasScanned && lib.games.length > 0 ? i18n.formatNumber(lib.games.length) : "")
        tooltipText: (popover.hostOpen || popover.opened) ? "" : i18n.tr("Game Library: quick launch installed games")
        accessibleName: i18n.tr("Game Library")
        onClicked: {
            lib.ensureLoaded();
            popover.toggle();
        }
    }

    UiPopover {
        id: popover

        target: indicator
        accessibleName: i18n.tr("Game Library")

        Column {
            width: 320
            spacing: Theme.spacing.small

            UiStack {
                width: parent.width
                orientation: "horizontal"

                UiText {
                    Layout.fillWidth: true
                    role: "subtitle"
                    text: i18n.tr("Game Library")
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

            UiTextField {
                width: parent.width
                placeholderText: i18n.tr("Filter installed games…")
                accessibleName: i18n.tr("Filter installed games")
                onTextChanged: root.searchQuery = text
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

            Repeater {
                model: root.matches

                UiActionRow {
                    required property var modelData
                    readonly property bool launchable: Logic.launchUri(modelData).length > 0

                    width: parent.width
                    glyph: launchable ? "player-play" : "device-gamepad-2"
                    enabled: launchable
                    text: modelData.title + " · " + modelData.storeLabel + (modelData.runtime ? " (" + modelData.runtime + ")" : "")
                    tooltipText: launchable ? i18n.tr("Launch %1 via %2").arg(modelData.title).arg(modelData.storeLabel) : i18n.tr("Discovered from local manifest; launch from %1").arg(modelData.storeLabel)
                    accessibleName: launchable ? i18n.tr("Launch %1").arg(modelData.title) : modelData.title
                    onClicked: {
                        if (lib.launchGame(modelData))
                            popover.dismiss();
                    }
                }
            }
        }
    }
}
