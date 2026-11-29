import QtQuick
import Hornero.PluginKit

// Quick-setting tile (PluginKit 4): reports Pomodoro timer state and toggles
// running/paused via the shared persisted Settings state.
Item {
    id: root

    readonly property bool checked: running
    readonly property string subtitle: i18n.tr("%1 · %2").arg(phaseLabel(phase)).arg(fmt(remainingSeconds))
    property bool busy: false

    property int focusMinutes: 25
    property int shortMinutes: 5
    property int longMinutes: 15
    property string phase: "focus"
    property int remainingSeconds: 25 * 60
    property real deadlineMs: 0
    property bool running: false
    property bool _writingState: false

    readonly property int totalSeconds: (phase === "focus" ? focusMinutes : phase === "short" ? shortMinutes : longMinutes) * 60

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

    function phaseLabel(p) {
        return p === "focus" ? i18n.tr("Focus") : p === "short" ? i18n.tr("Short break") : i18n.tr("Long break");
    }

    function syncFromSettings() {
        root.focusMinutes = root.clampInt(pluginSettings.value("focusMinutes", 25), 1, 180, 25);
        root.shortMinutes = root.clampInt(pluginSettings.value("shortBreakMinutes", 5), 1, 60, 5);
        root.longMinutes = root.clampInt(pluginSettings.value("longBreakMinutes", 15), 1, 120, 15);
        const p = String(pluginSettings.value("phase", "focus"));
        root.phase = p === "short" || p === "long" ? p : "focus";
        const deadline = Number(pluginSettings.value("deadlineEpochMs", 0));
        const stored = Number(pluginSettings.value("remainingSeconds", 0));
        if (isFinite(deadline) && deadline > Date.now()) {
            root.deadlineMs = deadline;
            root.running = true;
            root.remainingSeconds = Math.max(0, Math.ceil((deadline - Date.now()) / 1000));
        } else {
            root.deadlineMs = 0;
            root.running = false;
            root.remainingSeconds = isFinite(stored) && stored > 0 ? Math.min(Math.round(stored), root.totalSeconds) : root.totalSeconds;
        }
    }

    function toggle() {
        root._writingState = true;
        try {
            if (root.running) {
                const rem = Math.max(0, Math.ceil((root.deadlineMs - Date.now()) / 1000));
                root.running = false;
                root.deadlineMs = 0;
                root.remainingSeconds = rem > 0 ? rem : root.totalSeconds;
                pluginSettings.setValue("deadlineEpochMs", 0);
                pluginSettings.setValue("remainingSeconds", root.remainingSeconds);
            } else {
                const rem = root.remainingSeconds > 0 ? root.remainingSeconds : root.totalSeconds;
                const deadline = Date.now() + rem * 1000;
                root.deadlineMs = deadline;
                root.remainingSeconds = rem;
                root.running = true;
                pluginSettings.setValue("deadlineEpochMs", Math.round(deadline));
                pluginSettings.setValue("remainingSeconds", 0);
            }
        } finally {
            root._writingState = false;
        }
    }

    Component.onCompleted: syncFromSettings()

    Connections {
        target: pluginSettings

        function onChanged(key, value) {
            if (!root._writingState)
                root.syncFromSettings();
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.running && root.visible
        onTriggered: {
            const rem = Math.max(0, Math.ceil((root.deadlineMs - Date.now()) / 1000));
            root.remainingSeconds = rem;
            if (rem <= 0)
                root.running = false;
        }
    }
}
