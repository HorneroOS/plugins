import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Pomodoro Compact Pill widget: ultra-compact timer readout with quick toggle.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 220
    property int hostAvailableHeight: 100
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Pomodoro Pill")
    readonly property string widgetContext: root.phaseLabel(root.phase).toUpperCase()

    property int focusMinutes: 25
    property int shortMinutes: 5
    property int longMinutes: 15
    property int cycles: 4
    property bool autoStart: false

    property string phase: "focus"
    property int setCount: 0
    property int remainingSeconds: 25 * 60
    property real deadlineMs: 0
    property bool running: false
    property bool finished: false
    property bool _writingState: false

    readonly property int totalSeconds: phaseMinutes(phase) * 60
    readonly property bool onBreak: phase !== "focus"

    implicitWidth: Math.max(150, hostAvailableWidth)
    implicitHeight: Math.max(80, hostAvailableHeight)

    Settings {
        id: pluginSettings

        pluginId: "hornero-pomodoro"
    }

    Translations {
        id: i18n

        pluginId: "hornero-pomodoro"
    }

    function clampInt(value, lo, hi, fallback) {
        const n = Math.round(Number(value));
        return isFinite(n) ? Math.max(lo, Math.min(hi, n)) : fallback;
    }

    function fmt(s) {
        const m = Math.floor(s / 60);
        const r = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
    }

    function nextPhase(phase, setCount, cycles) {
        if (phase !== "focus")
            return {
                "phase": "focus",
                "setCount": phase === "long" ? 0 : setCount
            };
        const done = setCount + 1;
        return done >= cycles ? {
            "phase": "long",
            "setCount": done
        } : {
            "phase": "short",
            "setCount": done
        };
    }

    function phaseMinutes(p) {
        return p === "focus" ? focusMinutes : p === "short" ? shortMinutes : longMinutes;
    }

    function phaseLabel(p) {
        return p === "focus" ? i18n.tr("Focus") : p === "short" ? i18n.tr("Short break") : i18n.tr("Long break");
    }

    function persistState() {
        root._writingState = true;
        try {
            pluginSettings.setValue("deadlineEpochMs", Math.round(root.deadlineMs));
            pluginSettings.setValue("remainingSeconds", root.running || root.finished ? 0 : root.remainingSeconds);
            pluginSettings.setValue("phase", root.phase);
            pluginSettings.setValue("setCount", root.setCount);
        } finally {
            root._writingState = false;
        }
    }

    function syncFromDeadline() {
        root.remainingSeconds = Math.max(0, Math.ceil((root.deadlineMs - Date.now()) / 1000));
        return root.remainingSeconds;
    }

    function startRunning() {
        if (root.remainingSeconds <= 0)
            root.remainingSeconds = root.totalSeconds;
        root.deadlineMs = Date.now() + root.remainingSeconds * 1000;
        root.running = true;
        root.finished = false;
        root.persistState();
    }

    function pauseRunning() {
        root.syncFromDeadline();
        root.running = false;
        root.deadlineMs = 0;
        root.persistState();
    }

    function advance() {
        const n = root.nextPhase(root.phase, root.setCount, root.cycles);
        root.phase = n.phase;
        root.setCount = n.setCount;
        root.remainingSeconds = root.totalSeconds;
        root.deadlineMs = 0;
        root.running = false;
        root.finished = false;
        if (root.autoStart)
            root.startRunning();
        else
            root.persistState();
    }

    function complete() {
        root.running = false;
        root.finished = true;
        root.remainingSeconds = 0;
        root.deadlineMs = 0;
        root.persistState();
    }

    function toggleRunning() {
        if (root.finished)
            root.advance();
        else if (root.running)
            root.pauseRunning();
        else
            root.startRunning();
    }

    function loadSettings() {
        root.focusMinutes = root.clampInt(pluginSettings.value("focusMinutes", 25), 1, 180, 25);
        root.shortMinutes = root.clampInt(pluginSettings.value("shortBreakMinutes", 5), 1, 60, 5);
        root.longMinutes = root.clampInt(pluginSettings.value("longBreakMinutes", 15), 1, 120, 15);
        root.cycles = root.clampInt(pluginSettings.value("cyclesBeforeLongBreak", 4), 2, 8, 4);
        root.autoStart = pluginSettings.value("autoStartNext", false) === true;
    }

    function syncStateFromSettings() {
        const p = String(pluginSettings.value("phase", "focus"));
        root.phase = p === "short" || p === "long" ? p : "focus";
        root.setCount = root.clampInt(pluginSettings.value("setCount", 0), 0, 8, 0);
        const deadline = Number(pluginSettings.value("deadlineEpochMs", 0));
        const stored = Number(pluginSettings.value("remainingSeconds", 0));
        if (isFinite(deadline) && deadline > Date.now()) {
            root.deadlineMs = deadline;
            root.running = true;
            root.finished = false;
            root.syncFromDeadline();
        } else if (isFinite(deadline) && deadline > 0) {
            root.complete();
        } else {
            root.running = false;
            root.deadlineMs = 0;
            root.remainingSeconds = (isFinite(stored) && stored > 0) ? Math.min(Math.round(stored), root.totalSeconds) : root.totalSeconds;
        }
    }

    Component.onCompleted: {
        root.loadSettings();
        root.syncStateFromSettings();
    }

    Connections {
        target: pluginSettings

        function onChanged(key, value) {
            if (root._writingState)
                return;
            if (key === "deadlineEpochMs" || key === "remainingSeconds" || key === "phase" || key === "setCount") {
                root.syncStateFromSettings();
                return;
            }
            if (root.running)
                return;
            const before = root.totalSeconds;
            root.loadSettings();
            if (!root.finished && root.totalSeconds !== before)
                root.remainingSeconds = root.totalSeconds;
        }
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

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.spacing.small

            UiIcon {
                name: root.finished ? "bell" : root.onBreak ? "coffee" : "hourglass"
                size: Theme.font.size.large
                color: root.onBreak ? Theme.palette.cue : Theme.palette.signal
            }

            UiText {
                Layout.fillWidth: true
                role: "readout"
                text: root.finished ? i18n.tr("DONE") : root.fmt(root.remainingSeconds)
                color: root.running ? Theme.palette.ink : Theme.palette.inkMuted
                elide: Text.ElideRight
            }

            UiButton {
                variant: root.running || root.finished ? "primary" : "secondary"
                glyph: root.finished ? "arrow-forward" : root.running ? "player-pause" : "player-play"
                tooltipText: root.running ? i18n.tr("Pause the focus session") : i18n.tr("Start the focus session")
                accessibleName: root.running ? i18n.tr("Pause pomodoro") : i18n.tr("Start pomodoro")
                onClicked: root.toggleRunning()
            }
        }

        UiProgress {
            Layout.fillWidth: true
            value: root.totalSeconds > 0 ? Math.max(0, Math.min(1, root.remainingSeconds / root.totalSeconds)) : 0
            tone: root.onBreak ? "cue" : "signal"
            accessibleName: i18n.tr("Session progress")
        }
    }
}
