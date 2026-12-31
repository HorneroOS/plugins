import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Countdown desktop widget: per-instance named countdown & stopwatch
// persisted through Settings with instanceId: root.hostInstanceId.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 260
    property int hostAvailableHeight: 230
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: root.timerLabel.trim().length > 0 ? root.timerLabel.trim() : i18n.tr("Countdown")
    readonly property string widgetContext: root.mode === "stopwatch" ? (root.swRunning ? i18n.tr("RUNNING") : i18n.tr("STOPWATCH")) : (root.finished ? i18n.tr("DONE") : root.running ? i18n.tr("RUNNING") : i18n.tr("PAUSED"))

    property string timerLabel: ""
    property int defaultMinutes: 5
    property int totalSeconds: 5 * 60
    property int remainingSeconds: 5 * 60
    property real deadlineMs: 0
    property bool running: false
    property bool finished: false
    property bool loading: true

    property string mode: "countdown"
    property bool showTenths: true
    property real swAccumulatedMs: 0
    property real swStartedMs: 0
    property real swElapsedMs: 0
    property bool swRunning: false

    implicitWidth: Math.max(170, hostAvailableWidth)
    implicitHeight: Math.max(150, hostAvailableHeight)

    Settings {
        id: pluginSettings

        pluginId: "hornero-countdown"
        instanceId: root.hostInstanceId
    }

    Translations {
        id: i18n

        pluginId: "hornero-countdown"
    }

    function fmt(s) {
        const m = Math.floor(s / 60);
        const r = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
    }

    function clampMinutes(value) {
        const n = Math.round(Number(value));
        return isFinite(n) ? Math.max(1, Math.min(180, n)) : 5;
    }

    function swFmt(ms, tenths) {
        const totalTenths = Math.floor(ms / 100);
        const tenth = totalTenths % 10;
        const totalSeconds = Math.floor(totalTenths / 10);
        const seconds = totalSeconds % 60;
        const minutes = Math.floor(totalSeconds / 60);
        const base = (minutes < 10 ? "0" : "") + minutes + ":" + (seconds < 10 ? "0" : "") + seconds;
        return tenths ? base + "." + tenth : base;
    }

    function swSync() {
        root.swElapsedMs = root.swAccumulatedMs + (root.swStartedMs > 0 ? Math.max(0, Date.now() - root.swStartedMs) : 0);
    }

    function swPersist() {
        pluginSettings.setValue("accumulatedMs", Math.round(root.swAccumulatedMs));
        pluginSettings.setValue("startedEpochMs", Math.round(root.swStartedMs));
    }

    function swToggle() {
        if (root.swRunning) {
            root.swSync();
            root.swAccumulatedMs = root.swElapsedMs;
            root.swStartedMs = 0;
            root.swRunning = false;
        } else {
            root.swStartedMs = Date.now();
            root.swRunning = true;
            root.swSync();
        }
        root.swPersist();
    }

    function swReset() {
        root.swRunning = false;
        root.swStartedMs = 0;
        root.swAccumulatedMs = 0;
        root.swElapsedMs = 0;
        root.swPersist();
    }

    function persistState() {
        pluginSettings.setValue("deadlineEpochMs", Math.round(root.deadlineMs));
        pluginSettings.setValue("totalSeconds", root.totalSeconds);
        pluginSettings.setValue("remainingSeconds", root.running || root.finished ? 0 : root.remainingSeconds);
    }

    function syncFromDeadline() {
        root.remainingSeconds = Math.max(0, Math.ceil((root.deadlineMs - Date.now()) / 1000));
        return root.remainingSeconds;
    }

    function complete() {
        root.running = false;
        root.finished = true;
        root.remainingSeconds = 0;
        root.deadlineMs = 0;
        root.persistState();
        const label = root.timerLabel.trim().length > 0 ? root.timerLabel.trim() : i18n.tr("Countdown");
        Notifications.toast(label, i18n.tr("Countdown finished."), "hourglass");
    }

    function setPreset(minutes) {
        root.running = false;
        root.finished = false;
        root.deadlineMs = 0;
        root.totalSeconds = minutes * 60;
        root.remainingSeconds = root.totalSeconds;
        root.persistState();
    }

    function toggleRunning() {
        if (root.finished || root.remainingSeconds <= 0)
            root.setPreset(Math.max(1, Math.round(root.totalSeconds / 60)));
        if (root.running) {
            root.syncFromDeadline();
            root.running = false;
            root.deadlineMs = 0;
        } else {
            root.deadlineMs = Date.now() + root.remainingSeconds * 1000;
            root.running = true;
        }
        root.persistState();
    }

    Component.onCompleted: {
        root.loading = true;
        root.timerLabel = String(pluginSettings.value("timerLabel", "") || "");
        labelField.text = root.timerLabel;
        root.defaultMinutes = root.clampMinutes(pluginSettings.value("defaultMinutes", 5));
        root.showTenths = pluginSettings.value("showTenths", true) !== false;
        root.mode = String(pluginSettings.value("defaultMode", "countdown")) === "stopwatch" ? "stopwatch" : "countdown";
        const swAcc = Number(pluginSettings.value("accumulatedMs", 0));
        const swStart = Number(pluginSettings.value("startedEpochMs", 0));
        root.swAccumulatedMs = isFinite(swAcc) && swAcc > 0 ? swAcc : 0;
        root.swStartedMs = isFinite(swStart) && swStart > 0 ? swStart : 0;
        root.swRunning = root.swStartedMs > 0;
        root.swSync();
        const deadline = Number(pluginSettings.value("deadlineEpochMs", 0));
        const total = Number(pluginSettings.value("totalSeconds", 0));
        const stored = Number(pluginSettings.value("remainingSeconds", 0));
        root.totalSeconds = isFinite(total) && Math.round(total) > 0 ? Math.min(10800, Math.round(total)) : root.defaultMinutes * 60;
        if (isFinite(deadline) && deadline > Date.now()) {
            root.deadlineMs = deadline;
            root.running = true;
            root.syncFromDeadline();
        } else if (isFinite(deadline) && deadline > 0) {
            root.complete();
        } else if (isFinite(stored) && stored > 0) {
            root.remainingSeconds = Math.min(Math.round(stored), root.totalSeconds);
        } else {
            root.remainingSeconds = root.totalSeconds;
        }
        root.loading = false;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.running
        onTriggered: {
            if (root.syncFromDeadline() <= 0)
                root.complete();
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: root.swRunning && root.visible
        onTriggered: root.swSync()
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Countdown")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiTextField {
                id: labelField

                width: parent.width
                placeholderText: i18n.tr("Timer name...")
                tooltipText: i18n.tr("Label for this timer instance")
                accessibleName: i18n.tr("Timer name")
                onTextChanged: {
                    if (!root.loading) {
                        root.timerLabel = text.substring(0, 48);
                        pluginSettings.setValue("timerLabel", root.timerLabel);
                    }
                }
            }

            UiSegmentedControl {
                width: parent.width
                model: [
                    { "id": "countdown", "label": root.hostCompact ? i18n.tr("Timer") : i18n.tr("Countdown") },
                    { "id": "stopwatch", "label": root.hostCompact ? i18n.tr("Watch") : i18n.tr("Stopwatch") }
                ]
                currentIndex: root.mode === "stopwatch" ? 1 : 0
                accessibleName: i18n.tr("Timer mode")
                onActivated: index => root.mode = index === 1 ? "stopwatch" : "countdown"
            }

            Column {
                visible: root.mode === "countdown"
                width: parent.width
                spacing: Theme.spacing.small

                UiMetric {
                    width: parent.width
                    size: root.hostCompact ? "readout" : "display"
                    label: i18n.tr("Remaining")
                    value: root.finished ? i18n.tr("DONE") : root.fmt(root.remainingSeconds)
                    tone: root.finished ? "alert" : root.running ? "signal" : ""
                }

                UiProgress {
                    width: parent.width
                    value: root.totalSeconds > 0 ? Math.max(0, Math.min(1, root.remainingSeconds / root.totalSeconds)) : 0
                    tone: root.finished ? "alert" : "signal"
                    accessibleName: i18n.tr("Countdown progress")
                }

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.smaller

                    Repeater {
                        model: [5, 10, 25]

                        UiButton {
                            required property var modelData

                            Layout.fillWidth: true
                            variant: "quiet"
                            text: i18n.tr("%1m").arg(i18n.formatNumber(Number(modelData)))
                            tooltipText: i18n.tr("Set countdown to %1 minutes").arg(i18n.formatNumber(Number(modelData)))
                            accessibleName: i18n.tr("Set countdown to %1 minutes").arg(i18n.formatNumber(Number(modelData)))
                            onClicked: root.setPreset(Number(modelData))
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.smaller

                    UiButton {
                        Layout.fillWidth: true
                        variant: "primary"
                        glyph: root.running ? "player-pause" : "player-play"
                        text: root.hostCompact ? "" : (root.running ? i18n.tr("Pause") : i18n.tr("Start"))
                        tooltipText: root.running ? i18n.tr("Pause the countdown") : i18n.tr("Start the countdown")
                        accessibleName: root.running ? i18n.tr("Pause countdown") : i18n.tr("Start countdown")
                        onClicked: root.toggleRunning()
                    }

                    UiButton {
                        variant: "secondary"
                        glyph: "rotate"
                        text: root.hostCompact ? "" : i18n.tr("Reset")
                        tooltipText: i18n.tr("Reset the countdown")
                        accessibleName: i18n.tr("Reset countdown")
                        onClicked: root.setPreset(Math.max(1, Math.round(root.totalSeconds / 60)))
                    }
                }
            }

            Column {
                visible: root.mode === "stopwatch"
                width: parent.width
                spacing: Theme.spacing.small

                UiMetric {
                    width: parent.width
                    size: root.hostCompact ? "readout" : "display"
                    label: i18n.tr("Elapsed")
                    value: root.swFmt(root.swElapsedMs, root.showTenths)
                    tone: root.swRunning ? "signal" : ""
                }

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.smaller

                    UiButton {
                        Layout.fillWidth: true
                        variant: "primary"
                        glyph: root.swRunning ? "player-pause" : "player-play"
                        text: root.hostCompact ? "" : (root.swRunning ? i18n.tr("Pause") : root.swElapsedMs > 0 ? i18n.tr("Resume") : i18n.tr("Start"))
                        tooltipText: root.swRunning ? i18n.tr("Pause the stopwatch") : i18n.tr("Start the stopwatch")
                        accessibleName: root.swRunning ? i18n.tr("Pause stopwatch") : i18n.tr("Start stopwatch")
                        onClicked: root.swToggle()
                    }

                    UiButton {
                        variant: "secondary"
                        glyph: "rotate"
                        enabled: root.swElapsedMs > 0 || root.swRunning
                        text: root.hostCompact ? "" : i18n.tr("Reset")
                        tooltipText: i18n.tr("Reset the stopwatch")
                        accessibleName: i18n.tr("Reset stopwatch")
                        onClicked: root.swReset()
                    }
                }
            }
        }
    }
}
