import QtQuick
import QtQuick.Layouts
import "../History.js" as History
import Hornero.PluginKit

// Hornero Clipboard Pinboard widget: scrollable list of recent in-memory
// clips with 1-click copy, pause/resume toggle, and clear.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 280
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Clipboard")
    readonly property string widgetContext: root.copiedFeedback !== "" ? root.copiedFeedback : (root.recording ? i18n.tr("%1 items").arg(root.clips.length) : i18n.tr("PAUSED"))

    readonly property bool recording: pluginSettings.value("recording", false) === true
    readonly property int maxEntries: Math.max(5, Math.min(100, Math.floor(Number(pluginSettings.value("maxEntries", 25))) || 25))
    readonly property int retentionMinutes: Math.max(0, Math.min(1440, Math.floor(Number(pluginSettings.value("retentionMinutes", 60))) || 0))

    property var clips: []
    property string copiedFeedback: ""

    implicitWidth: Math.max(200, hostAvailableWidth)
    implicitHeight: Math.max(150, hostAvailableHeight)

    Translations {
        id: i18n

        pluginId: "hornero-clipboard"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-clipboard"
    }

    TextEdit {
        id: clipboardHelper

        visible: false
    }

    Timer {
        id: feedbackTimer

        interval: 1800
        repeat: false
        onTriggered: root.copiedFeedback = ""
    }

    function refreshClips(): void {
        History.purge(Date.now(), root.retentionMinutes);
        root.clips = History.search("", root.maxEntries);
    }

    function copyClip(text: string): void {
        clipboardHelper.text = text;
        clipboardHelper.selectAll();
        clipboardHelper.copy();
        root.copiedFeedback = i18n.tr("COPIED");
        feedbackTimer.restart();
    }

    function ageText(atMs: real): string {
        const age = History.ageLabelParts(Date.now(), atMs);
        if (age.unit === "now")
            return i18n.tr("just now");
        if (age.unit === "min")
            return i18n.tr("%1 min ago").arg(age.n);
        return i18n.tr("%1 h ago").arg(age.n);
    }

    Component.onCompleted: root.refreshClips()

    Timer {
        interval: 1500
        repeat: true
        running: root.visible && Theme.experience !== "gaming"
        triggeredOnStart: true
        onTriggered: root.refreshClips()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.smaller

            UiChip {
                glyph: "clipboard"
                text: root.recording ? i18n.tr("Recording") : i18n.tr("Paused")
                tone: root.recording ? "live" : "neutral"
            }

            Item {
                Layout.fillWidth: true
            }

            UiButton {
                glyph: root.recording ? "player-pause" : "player-play"
                text: root.hostCompact ? "" : (root.recording ? i18n.tr("Pause") : i18n.tr("Start recording"))
                tooltipText: root.recording ? i18n.tr("Stop recording the clipboard") : i18n.tr("Opt in to record copied text in local memory")
                accessibleName: root.recording ? i18n.tr("Pause clipboard recording") : i18n.tr("Enable opt-in clipboard recording")
                onClicked: pluginSettings.setValue("recording", !root.recording)
            }

            UiButton {
                variant: "danger"
                glyph: "trash"
                enabled: root.clips.length > 0
                tooltipText: i18n.tr("Erase the held clipboard history now")
                accessibleName: i18n.tr("Clear clipboard history")
                onClicked: {
                    History.clear();
                    root.refreshClips();
                }
            }
        }

        UiState {
            visible: root.clips.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            kind: "empty"
            glyph: "clipboard"
            message: root.recording ? i18n.tr("No clips recorded yet. Copy text to see it here.") : i18n.tr("Recording is paused. Enable it above to pin copied clips.")
        }

        UiScrollArea {
            id: scroll

            visible: root.clips.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            accessibleName: i18n.tr("Clipboard history")

            Column {
                width: scroll.width
                spacing: Theme.spacing.small

                Repeater {
                    model: root.clips

                    delegate: UiWell {
                        required property var modelData

                        width: scroll.width
                        padding: Theme.padding.smaller

                        RowLayout {
                            width: parent.width
                            spacing: Theme.spacing.small

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                UiText {
                                    Layout.fillWidth: true
                                    role: "body"
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    text: String(modelData.text || "").replace(/\s+/g, " ").trim()
                                }

                                UiText {
                                    Layout.fillWidth: true
                                    role: "caption"
                                    elide: Text.ElideRight
                                    text: root.ageText(modelData.at) + " · " + i18n.tr("%1 chars").arg(String(modelData.text || "").length)
                                }
                            }

                            UiButton {
                                variant: "quiet"
                                glyph: "copy"
                                tooltipText: i18n.tr("Copy clip to clipboard")
                                accessibleName: i18n.tr("Copy clip")
                                onClicked: root.copyClip(String(modelData.text || ""))
                            }
                        }
                    }
                }
            }
        }
    }
}
