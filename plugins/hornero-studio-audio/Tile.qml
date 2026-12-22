import QtQuick
import Quickshell.Io
import Hornero.PluginKit
import "StudioAudioStore.js" as Store

// Quick-setting tile (PluginKit 4/7): reports Studio audio mode and toggles
// Temporary Performance through horneroctl studio mode, synchronized with
// Bar and Dashboard via StudioAudioStore.
Item {
    id: root

    readonly property bool checked: available && performance
    readonly property string subtitle: !loaded ? "" : !available ? i18n.tr("Unavailable") : modeName(mode)
    property bool busy: false

    property string mode: ""
    property bool performance: false
    property bool loaded: false
    property bool available: false
    property string buffer: ""
    property string actionBuffer: ""
    property bool _modePending: false
    property bool _actionPending: false
    property bool _waitingFollowUp: false
    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()

    Translations {
        id: i18n

        pluginId: "hornero-studio-audio"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-studio-audio"
    }

    readonly property int refreshSeconds: {
        const value = Number(pluginSettings.value("refreshSeconds", 60));
        return isFinite(value) && value >= 15 ? Math.min(3600, Math.floor(value)) : 60;
    }

    function modeName(value: string): string {
        if (value === "low-latency")
            return i18n.tr("Low Latency");
        if (value === "advanced")
            return i18n.tr("Advanced");
        if (value === "balanced")
            return i18n.tr("Balanced");
        return i18n.tr("Unknown mode");
    }

    function _applySnap(snap: var, followUp: bool, act: var): void {
        if (snap && !root._waitingFollowUp) {
            root.loaded = snap.loaded;
            root.available = snap.available;
            root.mode = snap.mode;
            root.performance = snap.performance;
        }
        if (act && !root._actionPending)
            root.busy = !!act.inFlight;
        if (followUp && root._waitingFollowUp) {
            root._waitingFollowUp = false;
            root.refresh(true);
        }
    }

    property bool binaryMissing: false

    function refresh(force: bool): void {
        if (modeProc.running || actionProc.running)
            return;
        if (force)
            binaryMissing = false;
        if (binaryMissing)
            return;
        const gate = Store.tryStartFetch(root._ownerId, Date.now(), Math.max(15000, root.refreshSeconds * 1000), !!force);
        if (gate === "queued") {
            root._waitingFollowUp = true;
            return;
        }
        if (gate !== "start") {
            if (Store.snapshot)
                root._applySnap(Store.snapshot, false, Store.currentActionState());
            return;
        }
        root._waitingFollowUp = false;
        root.buffer = "";
        root._modePending = true;
        modeProc.running = true;
    }

    function toggle(): void {
        if (!root.available || root.busy || modeProc.running || actionProc.running)
            return;
        if (!Store.tryStartAction(root._ownerId, root.performance ? "perf:off" : "perf:on"))
            return;
        root.busy = true;
        root._actionPending = true;
        root.actionBuffer = "";
        actionProc.command = root.performance ? ["horneroctl", "--json", "studio", "mode", "restore"] : ["horneroctl", "--json", "studio", "mode", "performance", "--yes"];
        actionProc.running = true;
    }

    function finishMode(code: int): void {
        if (!root._modePending)
            return;
        root._modePending = false;
        root.loaded = true;
        root.busy = Store.currentActionState().inFlight;
        if (code !== 0) {
            root.available = false;
            root.mode = "";
            root.performance = false;
            Store.finishFetch(root._ownerId, { loaded: true, available: false, mode: "", performance: false });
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
    }

    function finishAction(code: int): void {
        if (!root._actionPending)
            return;
        root._actionPending = false;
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
            } else {
                errMsg = (env && env.message) ? String(env.message) : i18n.tr("Could not change Studio mode.");
            }
        } catch (e) {
            errMsg = i18n.tr("Could not change Studio mode.");
        }
        Store.finishAction(root._ownerId, nextSnap, errMsg);
        root.refresh(true);
        if (!root._modePending && !root._waitingFollowUp)
            root.busy = Store.currentActionState().inFlight;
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

    Process {
        id: modeProc

        command: ["horneroctl", "--json", "studio", "mode"]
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

        command: ["horneroctl", "--json", "studio", "mode", "restore"]
        onRunningChanged: if (!running && root._actionPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root.actionBuffer += data;
            }
        }
        onExited: (code, status) => root.finishAction(code)
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.visible && Theme.experience !== "gaming" && !root.binaryMissing
        onTriggered: root.refresh(false)
    }

    onVisibleChanged: if (visible && Theme.experience !== "gaming")
        refresh(false)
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
}
