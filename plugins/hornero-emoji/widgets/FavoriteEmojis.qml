import QtQuick
import QtQuick.Layouts
import "../EmojiSearch.js" as Search
import Quickshell.Io
import Hornero.PluginKit

// Hornero Emoji desktop widget: clickable emoji quick-copy grid whose
// columns adapt dynamically to hostAvailableWidth.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 280
    property int hostAvailableHeight: 220
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Emoji")
    readonly property string widgetContext: root.copyError !== "" ? root.copyError : (root.copied !== "" ? i18n.tr("Copied %1").arg(root.copied) : "")

    readonly property string skinTone: String(pluginSettings.value("skinTone", "default"))
    readonly property int maxResults: Math.max(6, Math.min(24, Number(pluginSettings.value("maxResults", 18)) || 18))
    readonly property bool showGroup: pluginSettings.value("showGroup", true) !== false
    readonly property var emojiObj: dataLoader.item
    readonly property string rawData: emojiObj ? String(emojiObj.raw || "") : ""
    readonly property var table: root.rawData.length > 0 ? Search.parse(root.rawData) : []
    readonly property var matches: Search.search(root.table, field.text, root.maxResults)
    readonly property int gridColumns: Math.max(3, Math.floor((root.hostAvailableWidth - Theme.spacing.small) / 40))

    property string copied: ""
    property string pending: ""
    property string copyError: ""

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(120, hostAvailableHeight)

    Translations {
        id: i18n

        pluginId: "hornero-emoji"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-emoji"
    }

    Loader {
        id: dataLoader

        source: "../EmojiData.qml"
    }

    function copy(text: string): void {
        root.pending = text;
        root.copyError = "";
        copyProcess.running = false;
        copyProcess.running = true;
    }

    function groupName(group: string): string {
        const known = {
            "smileys": i18n.tr("Smileys & emotion"),
            "people": i18n.tr("People & body"),
            "nature": i18n.tr("Animals & nature"),
            "food": i18n.tr("Food & drink"),
            "travel": i18n.tr("Travel & places"),
            "activities": i18n.tr("Activities"),
            "objects": i18n.tr("Objects"),
            "symbols": i18n.tr("Symbols"),
            "flags": i18n.tr("Flags")
        };
        return known[group] || group;
    }

    Process {
        id: copyProcess

        command: ["wl-copy", root.pending]
        onExited: function (exitCode) {
            if (exitCode === 0) {
                root.copied = root.pending;
                root.copyError = "";
            } else {
                root.copied = "";
                root.copyError = i18n.tr("Could not copy (install wl-clipboard)");
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        UiTextField {
            id: field

            Layout.fillWidth: true
            placeholderText: i18n.tr("Search emoji")
            tooltipText: i18n.tr("Filter emoji by name or group")
            accessibleName: i18n.tr("Search emoji")
        }

        UiState {
            visible: root.matches.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            kind: "empty"
            message: i18n.tr("No emoji match that search")
            glyph: "mood-smile"
        }

        UiScrollArea {
            id: scroll

            visible: root.matches.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            accessibleName: i18n.tr("Emoji grid")

            Grid {
                width: scroll.width
                columns: root.gridColumns
                spacing: Theme.spacing.small

                Repeater {
                    model: root.matches

                    delegate: UiButton {
                        required property var modelData

                        width: Math.max(32, Math.floor((scroll.width - (root.gridColumns - 1) * Theme.spacing.small) / root.gridColumns))
                        text: Search.glyphFor(modelData, root.skinTone)
                        variant: "quiet"
                        tooltipText: root.showGroup ? modelData.name + " · " + root.groupName(modelData.group) : modelData.name
                        accessibleName: modelData.name
                        onClicked: root.copy(Search.glyphFor(modelData, root.skinTone))
                    }
                }
            }
        }
    }
}
