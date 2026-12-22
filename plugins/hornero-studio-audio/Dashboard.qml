import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Hornero.PluginKit
import "StudioAudioStore.js" as Store

// Studio Audio 3.2 dashboard surface: direct interactive controls for
// Studio audio mode, Temporary Performance, and output volume/mute over
// `horneroctl --json studio mode` and PluginKit Audio, synchronized with
// the Bar popover and QuickSetting tile via StudioAudioStore.
Item {
    id: root

    // Host context (opt-in): defaults keep a roomy dashboard card.
    property string hostOrientation: "horizontal"
    property string hostEdge: "none"
    property string hostSurface: "dashboard"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    property string mode: ""
    property bool performance: false
    property bool loaded: false
    property bool available: false
    property bool busy: false
    property string actionError: ""
    property string buffer: ""
    property string actionBuffer: ""
    property bool _modePending: false
    property bool _actionPending: false
    property bool _queuedForceRefresh: false
    property bool _discardFetch: false
    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()

    readonly property int refreshSeconds: {
        const value = Number(pluginSettings.value("refreshSeconds", 60));
        return isFinite(value) && value >= 15 ? Math.min(3600, Math.floor(value)) : 60;
    }
    readonly property var modeOptions: [
        { "id": "balanced", "label": i18n.tr("Balanced"), "glyph": "wave-sine" },
        { "id": "low-latency", "label": i18n.tr("Low Latency"), "glyph": "gauge" },
        { "id": "advanced", "label": i18n.tr("Advanced"), "glyph": "adjustments" }
    ]

    implicitWidth: hostAvailableWidth > 0 ? Math.min(360, hostAvailableWidth) : 320
    implicitHeight: card.implicitHeight

    function modeName(value: string): string {
        if (value === "low-latency")
            return i18n.tr("Low Latency");
        if (value === "advanced")
            return i18n.tr("Advanced");
        if (value === "balanced")
            return i18n.tr("Balanced");
        return i18n.tr("Unknown mode");
    }

    function modeIndex(value: string): int {
        if (value === "balanced")
            return 0;
        if (value === "low-latency")
            return 1;
        if (value === "advanced")
            return 2;
        return -1;
    }

    function _applySnap(snap: var, followUp: bool, act: var): void {
        if (snap) {
            root.loaded = snap.loaded;
            root.available = snap.available;
            root.mode = snap.mode;
            root.performance = snap.performance;
        }
        if (act) {
            root.busy = !!act.inFlight;
            if (!act.inFlight)
                root.actionError = String(act.message || "");
            else
                root.actionError = "";
        }
        if (followUp && root.visible && Theme.experience !== "gaming")
            root.refresh(true);
    }

    property bool binaryMissing: false

    function refresh(force: bool): void {
        if (modeProc.running) {
            if (force) {
                root._queuedForceRefresh = true;
                root._discardFetch = true;
            }
            return;
        }
        if (force)
            binaryMissing = false;
        if (binaryMissing)
            return;
        const gate = Store.tryStartFetch(root._ownerId, Date.now(), Math.max(15000, root.refreshSeconds * 1000), !!force);
        if (gate !== "start") {
            if (gate === "queued" && force)
                root._queuedForceRefresh = true;
            if (Store.snapshot)
                root._applySnap(Store.snapshot, false, Store.currentActionState());
            return;
        }
        root._queuedForceRefresh = false;
        root._discardFetch = false;
        root.buffer = "";
        root._modePending = true;
        modeProc.running = true;
    }

    function _startAction(kind: string, argv: var): void {
        if (!root.available || root.busy || root.binaryMissing || actionProc.running)
            return;
        if (!Store.tryStartAction(root._ownerId, kind))
            return;
        root.actionBuffer = "";
        root._actionPending = true;
        actionProc.command = argv;
        actionProc.running = true;
    }

    function setAudioMode(modeId: string): void {
        if (!modeId || modeId === root.mode)
            return;
        const argv = ["horneroctl", "--json", "studio", "mode", "audio", modeId];
        if (modeId === "low-latency" || modeId === "advanced")
            argv.push("--yes");
        root._startAction("audio:" + modeId, argv);
    }

    function setPerformance(enabled: bool): void {
        if (enabled === root.performance)
            return;
        const argv = enabled ? ["horneroctl", "--json", "studio", "mode", "performance", "--yes"] : ["horneroctl", "--json", "studio", "mode", "restore"];
        root._startAction("perf:" + (enabled ? "on" : "off"), argv);
    }

    function finishMode(code: int): void {
        if (!root._modePending)
            return;
        root._modePending = false;
        if (!root._actionPending)
            lostExit.stop();
        if (root._discardFetch) {
            root._discardFetch = false;
            Store.finishFetch(root._ownerId, null);
            if (root._queuedForceRefresh && !root.binaryMissing) {
                root._queuedForceRefresh = false;
                root.refresh(true);
            }
            return;
        }
        root.loaded = true;
        if (code !== 0) {
            root.available = false;
            root.mode = "";
            root.performance = false;
            Store.finishFetch(root._ownerId, { loaded: true, available: false, mode: "", performance: false });
            if (root._queuedForceRefresh && !root.binaryMissing) {
                root._queuedForceRefresh = false;
                root.refresh(true);
            }
            return;
        }
        try {
            const env = JSON.parse(root.buffer.trim());
            const data = (env && env.data) || {};
            root.mode = String(data.audio_mode || "");
            root.performance = data.performance_active === "true" || data.performance_active === true;
            root.available = env.ok === true && root.mode.length > 0;
        } catch (e) {
            root.available = false;
            root.mode = "";
            root.performance = false;
        }
        Store.finishFetch(root._ownerId, { loaded: root.loaded, available: root.available, mode: root.mode, performance: root.performance });
        if (root._queuedForceRefresh && !root.binaryMissing) {
            root._queuedForceRefresh = false;
            root.refresh(true);
        }
    }

    function finishAction(code: int): void {
        if (!root._actionPending)
            return;
        root._actionPending = false;
        if (!root._modePending)
            lostExit.stop();
        let nextSnap = null;
        let errMsg = "";
        try {
            const env = JSON.parse(root.actionBuffer.trim());
            const data = (env && env.data) || {};
            if (code === 0 && env && env.ok === true) {
                const nextMode = String(data.audio_mode || root.mode);
                const nextPerf = data.performance_active === "true" || data.performance_active === true;
                nextSnap = {
                    loaded: true,
                    available: nextMode.length > 0,
                    mode: nextMode,
                    performance: nextPerf
                };
                if (modeProc.running)
                    root._discardFetch = true;
            } else {
                errMsg = (env && env.message) ? String(env.message) : i18n.tr("Could not change Studio mode.");
            }
        } catch (e) {
            errMsg = i18n.tr("Could not change Studio mode.");
        }
        Store.finishAction(root._ownerId, nextSnap, errMsg);
        if (!root.binaryMissing)
            root.refresh(true);
    }

    Component.onCompleted: {
        root._storeCb = (snap, followUp, act) => root._applySnap(snap, followUp, act);
        const existing = Store.subscribe(root._storeCb);
        if (existing)
            root._applySnap(existing, false, Store.currentActionState());
        else
            root._applySnap(null, false, Store.currentActionState());
        if (root.visible && Theme.experience !== "gaming")
            refresh(false);
    }

    Component.onDestruction: {
        if (root._storeCb)
            Store.unsubscribe(root._storeCb);
        Store.releaseOwner(root._ownerId);
    }

    Subscription {
        domain: "audio"
    }

    Translations {
        id: i18n

        pluginId: "hornero-studio-audio"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-studio-audio"
    }

    Timer {
        id: lostExit

        interval: 400
        onTriggered: {
            if (root._modePending && !modeProc.running) {
                root.binaryMissing = true;
                root.finishMode(-1);
            }
            if (root._actionPending && !actionProc.running) {
                root.binaryMissing = true;
                root.finishAction(-1);
            }
        }
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.visible && Theme.experience !== "gaming" && !root.binaryMissing
        onTriggered: root.refresh(false)
    }

    onVisibleChanged: if (visible && Theme.experience !== "gaming")
        refresh(false)

    Process {
        id: modeProc

        command: ["horneroctl", "--json", "studio", "mode"]

        // A missing executable never reports an exit: degrade cleanly to unavailable.
        onRunningChanged: if (!running && root._modePending)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root.buffer += data;
            }
        }
        onExited: (code, status) => root.finishMode(code)
    }

    Process {
        id: actionProc

        command: ["horneroctl", "--json", "studio", "mode"]

        onRunningChanged: if (!running && root._actionPending)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root.actionBuffer += data;
            }
        }
        onExited: (code, status) => root.finishAction(code)
    }

    UiCard {
        id: card

        anchors.fill: parent
        Accessible.name: i18n.tr("Studio Audio")
        title: i18n.tr("Studio Audio")
        glyph: "wave-sine"
        channel: 13

        Column {
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiChip {
                    visible: root.available
                    text: root.performance ? i18n.tr("Temporary Performance on") : i18n.tr("Temporary Performance off")
                    tone: root.performance ? "signal" : "neutral"
                }

                Item {
                    Layout.fillWidth: true
                }

                UiButton {
                    variant: "quiet"
                    glyph: "refresh"
                    enabled: !root.busy
                    tooltipText: i18n.tr("Reload studio mode")
                    accessibleName: i18n.tr("Refresh studio mode")
                    onClicked: root.refresh(true)
                }
            }

            UiState {
                visible: !root.loaded
                width: parent.width
                kind: "loading"
                message: i18n.tr("Checking Studio mode…")
            }

            UiState {
                visible: root.loaded && !root.available
                width: parent.width
                kind: "error"
                message: i18n.tr("Studio mode is unavailable.")
            }

            UiState {
                visible: root.actionError.length > 0
                width: parent.width
                kind: "error"
                message: root.actionError
            }

            Column {
                visible: root.available
                width: parent.width
                spacing: Theme.spacing.small

                UiSegmentedControl {
                    width: parent.width
                    model: root.modeOptions
                    currentIndex: root.modeIndex(root.mode)
                    enabled: root.available && !root.busy && !root.binaryMissing
                    busy: root.busy
                    accessibleName: i18n.tr("Studio audio mode")
                    onActivated: index => {
                        const item = root.modeOptions[index];
                        if (item)
                            root.setAudioMode(item.id);
                    }
                }

                UiToggle {
                    id: perfToggle

                    width: parent.width
                    text: i18n.tr("Temporary Performance")
                    value: root.performance
                    enabled: root.available && !root.busy && !root.binaryMissing
                    tooltipText: i18n.tr("Temporarily switch power profile to Performance")
                    accessibleName: i18n.tr("Temporary Performance")
                    onToggled: {
                        const wanted = checked;
                        perfToggle.value = Qt.binding(() => root.performance);
                        root.setPerformance(wanted);
                    }
                }

                UiMeterRow {
                    visible: Audio.hasSink
                    width: parent.width
                    label: i18n.tr("OUT")
                    value: Audio.muted ? 0 : Audio.volume
                    valueText: Audio.muted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(Math.round(Audio.volume * 100))
                    valueWidth: 72
                    threshold: 1.01
                }

                RowLayout {
                    visible: Audio.hasSink
                    width: parent.width
                    spacing: Theme.spacing.small

                    UiSlider {
                        Layout.fillWidth: true
                        from: 0
                        to: 1
                        value: Audio.volume
                        enabled: Audio.hasSink
                        tooltipText: i18n.tr("Output volume")
                        accessibleName: i18n.tr("Output volume")
                        onMoved: Audio.setVolume(value)
                    }

                    UiButton {
                        variant: "quiet"
                        glyph: Audio.muted ? "volume-off" : "volume"
                        enabled: Audio.hasSink
                        tooltipText: Audio.muted ? i18n.tr("Unmute output") : i18n.tr("Mute output")
                        accessibleName: Audio.muted ? i18n.tr("Unmute output") : i18n.tr("Mute output")
                        onClicked: Audio.toggleMute()
                    }
                }

                UiText {
                    visible: !Audio.hasSink
                    width: parent.width
                    role: "caption"
                    text: i18n.tr("No output device is available.")
                }
            }
        }
    }
}
