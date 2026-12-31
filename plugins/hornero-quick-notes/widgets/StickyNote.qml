import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Quick Notes desktop widget: per-instance sticky note with
// editable title, scrollable note body, accent tone switcher, and
// debounced/Ctrl+S persistence scoped to hostInstanceId.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: root.noteTitle.trim().length > 0 ? root.noteTitle.trim() : i18n.tr("Sticky Note")
    readonly property string widgetContext: root.saveState === "error" ? i18n.tr("SAVE ERROR") : root.saveState === "dirty" ? i18n.tr("UNSAVED") : (root.showCounts ? i18n.tr("%1 chars").arg(noteArea.text.length) : "")

    property string saveState: "clean"
    property bool truncated: false
    property bool confirmingClear: false
    property bool loading: false
    property string noteTitle: ""
    property string noteTone: "signal"

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(140, hostAvailableHeight)

    Settings {
        id: pluginSettings

        pluginId: "hornero-quick-notes"
        instanceId: root.hostInstanceId
    }

    Translations {
        id: i18n

        pluginId: "hornero-quick-notes"
    }

    readonly property int autoSaveDelayMs: {
        const n = Math.round(Number(pluginSettings.value("autoSaveDelayMs", 600)));
        return isFinite(n) ? Math.max(200, Math.min(5000, n)) : 600;
    }
    readonly property bool showCounts: pluginSettings.value("showCounts", true) !== false

    function clampedNote(text, maxLen) {
        const value = text === undefined || text === null ? "" : String(text);
        return value.length > maxLen ? value.substring(0, maxLen) : value;
    }

    function noteTruncated(text, maxLen) {
        const value = text === undefined || text === null ? "" : String(text);
        return value.length > maxLen;
    }

    function wordCount(text) {
        const value = (text === undefined || text === null ? "" : String(text)).trim();
        return value === "" ? 0 : value.split(/\s+/).length;
    }

    function saveNote() {
        if (saveTimer)
            saveTimer.stop();
        const raw = noteArea ? noteArea.text : "";
        root.truncated = root.noteTruncated(raw, 4096);
        const okNote = pluginSettings.setValue("note", root.clampedNote(raw, 4096));
        const okTitle = pluginSettings.setValue("noteTitle", root.clampedNote(root.noteTitle, 80));
        root.saveState = (okNote === true && okTitle === true) ? "clean" : "error";
    }

    function setTone(tone: string): void {
        root.noteTone = tone;
        pluginSettings.setValue("noteTone", tone);
    }

    function markDirty() {
        if (root.loading)
            return;
        root.confirmingClear = false;
        root.saveState = "dirty";
        root.truncated = root.noteTruncated(noteArea.text, 4096);
        saveTimer.restart();
    }

    Component.onCompleted: {
        root.loading = true;
        const stored = pluginSettings.value("note", "");
        noteArea.text = stored ? String(stored) : "";
        const storedTitle = pluginSettings.value("noteTitle", "");
        root.noteTitle = storedTitle ? String(storedTitle) : "";
        titleField.text = root.noteTitle;
        const storedTone = String(pluginSettings.value("noteTone", "signal"));
        root.noteTone = (storedTone === "cue" || storedTone === "phosphor" || storedTone === "neutral") ? storedTone : "signal";
        root.loading = false;
        root.saveState = "clean";
        root.truncated = false;
    }

    Component.onDestruction: {
        if (root.saveState === "dirty" || root.saveState === "error")
            root.saveNote();
    }

    Timer {
        id: saveTimer

        interval: root.autoSaveDelayMs
        repeat: false
        onTriggered: root.saveNote()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 2
            radius: Theme.personalityMeta ? Math.min(height / 2, Theme.personalityMeta.chipRadius) : Math.min(height / 2, Theme.rounding.small)
            color: root.noteTone === "cue" ? Theme.palette.cue : root.noteTone === "phosphor" ? Theme.palette.phosphor : root.noteTone === "neutral" ? Theme.palette.inkMuted : Theme.palette.signal
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            UiTextField {
                id: titleField

                Layout.fillWidth: true
                placeholderText: i18n.tr("Note title...")
                tooltipText: i18n.tr("Title for this sticky note")
                accessibleName: i18n.tr("Sticky note title")
                onTextChanged: {
                    if (!root.loading) {
                        root.noteTitle = text;
                        root.markDirty();
                    }
                }
                onAccepted: root.saveNote()
            }

            Row {
                spacing: 3

                Repeater {
                    model: ["signal", "cue", "phosphor", "neutral"]

                    delegate: UiButton {
                        required property string modelData

                        variant: root.noteTone === modelData ? "primary" : "quiet"
                        glyph: root.noteTone === modelData ? "circle-dot" : "circle"
                        tooltipText: i18n.tr("Tone: %1").arg(modelData)
                        accessibleName: i18n.tr("Accent tone %1").arg(modelData)
                        onClicked: root.setTone(modelData)
                    }
                }
            }
        }

        UiScrollArea {
            id: scroll

            Layout.fillWidth: true
            Layout.fillHeight: true
            accessibleName: i18n.tr("Sticky note body")

            UiTextArea {
                id: noteArea

                width: scroll.width
                height: Math.max(scroll.height, implicitHeight)
                placeholderText: i18n.tr("Write a note...")
                wrapMode: TextArea.Wrap
                color: Theme.palette.ink
                Accessible.name: i18n.tr("Quick note")
                tooltipText: i18n.tr("Quick note (Ctrl+S to save)")
                onTextChanged: root.markDirty()
                Keys.onPressed: event => {
                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                        root.saveNote();
                        event.accepted = true;
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            UiButton {
                glyph: "check"
                text: root.hostCompact ? "" : i18n.tr("Save now")
                tooltipText: i18n.tr("Save the note now (Ctrl+S in the editor)")
                accessibleName: i18n.tr("Save note now")
                enabled: root.saveState !== "clean"
                onClicked: root.saveNote()
            }

            UiButton {
                visible: !root.confirmingClear
                variant: "quiet"
                glyph: "trash"
                text: root.hostCompact ? "" : i18n.tr("Clear")
                tooltipText: i18n.tr("Clear the note (asks for confirmation first)")
                accessibleName: i18n.tr("Clear note")
                enabled: noteArea.text.length > 0
                onClicked: root.confirmingClear = true
            }

            UiButton {
                visible: root.confirmingClear
                variant: "danger"
                text: i18n.tr("Confirm clear")
                tooltipText: i18n.tr("Erase the stored note permanently")
                accessibleName: i18n.tr("Confirm clear note")
                onClicked: {
                    root.confirmingClear = false;
                    noteArea.text = "";
                    root.saveNote();
                    noteArea.forceActiveFocus();
                }
            }

            UiButton {
                visible: root.confirmingClear
                variant: "quiet"
                text: i18n.tr("Cancel")
                tooltipText: i18n.tr("Keep the note")
                accessibleName: i18n.tr("Cancel clear")
                onClicked: root.confirmingClear = false
            }

            Item {
                Layout.fillWidth: true
            }

            UiText {
                visible: root.showCounts && !root.hostCompact && !root.confirmingClear
                role: "caption"
                Accessible.name: i18n.tr("Character count %1 of %2").arg(i18n.formatNumber(noteArea.text.length)).arg(i18n.formatNumber(4096))
                text: i18n.tr("%1w").arg(i18n.formatNumber(root.wordCount(noteArea.text)))
            }
        }
    }
}
