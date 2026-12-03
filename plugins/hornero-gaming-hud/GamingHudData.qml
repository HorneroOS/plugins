import QtQuick
import Quickshell.Io
import Hornero.PluginKit
import "GamingHudStore.js" as Store

// Shared data layer for hornero-gaming-hud.
// CRITICAL: Zero notifications, zero overlays, zero process/memory injection,
// zero fabricated FPS/latency metrics, and ZERO background polling when hidden
// or while Theme.experience === "gaming".
Item {
    id: root

    property bool active: false

    property bool loaded: false
    property bool gameModeAvailable: false
    property bool gameModeActive: false
    property string gamescopeVersion: ""
    property string mangohudVersion: ""
    property var controllers: []
    property string perfProfile: ""
    property string scxState: "unavailable"
    property string scxScheduler: ""
    property string kernelRelease: ""
    property string kernelId: ""
    property bool kernelEacSigned: false
    property bool kernelSchedExt: false
    property bool kernelNtsync: false
    property bool kernelRebootRequired: false
    property var doctor: Store.snapshot.doctor
    property double lastUpdatedMs: 0
    property bool switchingExperience: false

    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()
    property int _pending: 0
    property bool _gmPending: false
    property bool _gsPending: false
    property bool _mhPending: false
    property bool _upPending: false
    property bool _docPending: false
    property bool _perfPending: false
    property bool _kernPending: false
    property bool _expPending: false

    property bool _gmMissing: false
    property bool _gsMissing: false
    property bool _mhMissing: false
    property bool _upMissing: false
    property bool _hcMissing: false

    property string _gmBuf: ""
    property string _gsBuf: ""
    property string _mhBuf: ""
    property string _upBuf: ""
    property string _docBuf: ""
    property string _perfBuf: ""
    property string _kernBuf: ""

    property bool _nextGmAvail: false
    property bool _nextGmActive: false
    property string _nextGs: ""
    property string _nextMh: ""
    property var _nextCtrls: []
    property int _nextDocCode: -1
    property int _nextPerfCode: -1
    property int _nextKernCode: -1

    readonly property bool _allMissing: _gmMissing && _gsMissing && _mhMissing && _upMissing && _hcMissing

    Settings {
        id: pluginSettings

        pluginId: "hornero-gaming-hud"
    }

    readonly property bool showTools: pluginSettings.value("showTools", true) !== false
    readonly property bool showReadiness: pluginSettings.value("showReadiness", true) !== false
    readonly property bool showControllers: pluginSettings.value("showControllers", true) !== false
    readonly property int refreshSeconds: Math.max(15, Math.min(600, Number(pluginSettings.value("refreshSeconds", 60)) || 60))
    readonly property bool gamingExperience: Theme.experience === "gaming"

    function _sync(snap: var): void {
        if (!snap)
            return;
        root.loaded = snap.loaded;
        root.gameModeAvailable = snap.gameModeAvailable;
        root.gameModeActive = snap.gameModeActive;
        root.gamescopeVersion = snap.gamescopeVersion;
        root.mangohudVersion = snap.mangohudVersion;
        root.controllers = snap.controllers;
        root.perfProfile = snap.perfProfile || "";
        root.scxState = snap.scxState || "unavailable";
        root.scxScheduler = snap.scxScheduler || "";
        root.kernelRelease = snap.kernelRelease || "";
        root.kernelId = snap.kernelId || "";
        root.kernelEacSigned = !!snap.kernelEacSigned;
        root.kernelSchedExt = !!snap.kernelSchedExt;
        root.kernelNtsync = !!snap.kernelNtsync;
        root.kernelRebootRequired = !!snap.kernelRebootRequired;
        root.doctor = snap.doctor || Store.snapshot.doctor;
        root.lastUpdatedMs = snap.lastUpdatedMs;
    }

    function refresh(force: bool): void {
        if (!force && (!root.active || root.gamingExperience))
            return;
        if (force) {
            root._gmMissing = false;
            root._gsMissing = false;
            root._mhMissing = false;
            root._upMissing = false;
            root._hcMissing = false;
        }
        if (root._pending > 0)
            return;
        if (!Store.canStartFetch(root._ownerId, Date.now(), Math.max(15000, root.refreshSeconds * 1000), !!force)) {
            root._sync(Store.snapshot);
            return;
        }
        scxStateView.reload();
        scxOpsView.reload();
        osReleaseView.reload();

        root._gmBuf = "";
        root._gsBuf = "";
        root._mhBuf = "";
        root._upBuf = "";
        root._docBuf = "";
        root._perfBuf = "";
        root._kernBuf = "";
        root._nextGmAvail = false;
        root._nextGmActive = false;
        root._nextGs = "";
        root._nextMh = "";
        root._nextCtrls = [];
        root._nextDocCode = -1;
        root._nextPerfCode = -1;
        root._nextKernCode = -1;

        let count = 0;
        if (!root._gmMissing)
            count += 1;
        if (!root._gsMissing)
            count += 1;
        if (!root._mhMissing)
            count += 1;
        if (!root._upMissing)
            count += 1;
        if (!root._hcMissing)
            count += 3;

        if (count === 0) {
            root._pending = 1;
            root._finishPart();
            return;
        }

        root._pending = count;
        if (!root._gmMissing) {
            root._gmPending = true;
            gmProc.running = true;
        }
        if (!root._gsMissing) {
            root._gsPending = true;
            gsProc.running = true;
        }
        if (!root._mhMissing) {
            root._mhPending = true;
            mhProc.running = true;
        }
        if (!root._upMissing) {
            root._upPending = true;
            upowerProc.running = true;
        }
        if (!root._hcMissing) {
            root._docPending = true;
            root._perfPending = true;
            root._kernPending = true;
            docProc.running = true;
            perfProc.running = true;
            kernProc.running = true;
        }
    }

    function toggleGamingExperience(): void {
        if (root.switchingExperience || expProc.running)
            return;
        const target = root.gamingExperience ? "everyday" : "gaming";
        root.switchingExperience = true;
        root._expPending = true;
        expProc.command = ["horneroctl", "mode", "set", target];
        expProc.running = true;
    }

    function _finishPart(): void {
        root._pending -= 1;
        if (root._pending > 0)
            return;
        const perf = Store.parsePerfStatus(
            root._nextPerfCode,
            root._perfBuf,
            scxStateView.text(),
            scxOpsView.text(),
            Power.profile
        );
        const kern = Store.parseKernelStatus(
            root._nextKernCode,
            root._kernBuf,
            osReleaseView.text()
        );
        const doc = Store.parseGamingDoctor(root._nextDocCode, root._docBuf);
        const nextSnap = {
            loaded: true,
            gameModeAvailable: root._nextGmAvail,
            gameModeActive: root._nextGmActive,
            gamescopeVersion: root._nextGs,
            mangohudVersion: root._nextMh,
            controllers: root._nextCtrls,
            perfProfile: perf.profile,
            scxState: perf.scxState,
            scxScheduler: perf.scxScheduler,
            kernelRelease: kern.release,
            kernelId: kern.kernelId,
            kernelEacSigned: kern.eacSigned,
            kernelSchedExt: kern.schedExt || perf.scxState === "enabled" || perf.scxState === "disabled",
            kernelNtsync: kern.ntsyncAvailable,
            kernelRebootRequired: kern.rebootRequired,
            doctor: doc,
            lastUpdatedMs: Date.now()
        };
        root._sync(nextSnap);
        Store.finishFetch(root._ownerId, nextSnap);
    }

    FileView {
        id: scxStateView

        path: "/sys/kernel/sched_ext/state"
        printErrors: false
    }

    FileView {
        id: scxOpsView

        path: "/sys/kernel/sched_ext/root/ops"
        printErrors: false
    }

    FileView {
        id: osReleaseView

        path: "/proc/sys/kernel/osrelease"
        printErrors: false
    }

    Timer {
        id: lostExit

        interval: 450
        onTriggered: {
            if (root._gmPending && !gmProc.running) {
                root._gmPending = false;
                root._gmMissing = true;
                root._nextGmAvail = false;
                root._nextGmActive = false;
                root._finishPart();
            }
            if (root._gsPending && !gsProc.running) {
                root._gsPending = false;
                root._gsMissing = true;
                root._nextGs = "";
                root._finishPart();
            }
            if (root._mhPending && !mhProc.running) {
                root._mhPending = false;
                root._mhMissing = true;
                root._nextMh = "";
                root._finishPart();
            }
            if (root._upPending && !upowerProc.running) {
                root._upPending = false;
                root._upMissing = true;
                root._nextCtrls = [];
                root._finishPart();
            }
            if (root._docPending && !docProc.running) {
                root._docPending = false;
                root._hcMissing = true;
                root._nextDocCode = -1;
                root._finishPart();
            }
            if (root._perfPending && !perfProc.running) {
                root._perfPending = false;
                root._hcMissing = true;
                root._nextPerfCode = -1;
                root._finishPart();
            }
            if (root._kernPending && !kernProc.running) {
                root._kernPending = false;
                root._hcMissing = true;
                root._nextKernCode = -1;
                root._finishPart();
            }
            if (root._expPending && !expProc.running) {
                root._expPending = false;
                root.switchingExperience = false;
            }
        }
    }

    Process {
        id: gmProc

        command: ["gamemoded", "-s"]
        onRunningChanged: if (!running && root._gmPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._gmBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._gmPending)
                return;
            root._gmPending = false;
            const res = Store.parseGameModeStatus(code, root._gmBuf);
            root._nextGmAvail = res.available;
            root._nextGmActive = res.active;
            root._finishPart();
        }
    }

    Process {
        id: gsProc

        command: ["gamescope", "--version"]
        onRunningChanged: if (!running && root._gsPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._gsBuf += data + "\n";
            }
        }
        stderr: SplitParser {
            onRead: data => {
                root._gsBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._gsPending)
                return;
            root._gsPending = false;
            root._nextGs = Store.parseToolVersion(code, root._gsBuf);
            root._finishPart();
        }
    }

    Process {
        id: mhProc

        command: ["mangohud", "--version"]
        onRunningChanged: if (!running && root._mhPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._mhBuf += data + "\n";
            }
        }
        stderr: SplitParser {
            onRead: data => {
                root._mhBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._mhPending)
                return;
            root._mhPending = false;
            root._nextMh = Store.parseToolVersion(code, root._mhBuf);
            root._finishPart();
        }
    }

    Process {
        id: upowerProc

        command: ["upower", "-d"]
        onRunningChanged: if (!running && root._upPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._upBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._upPending)
                return;
            root._upPending = false;
            root._nextCtrls = code === 0 ? Store.parseControllers(root._upBuf) : [];
            root._finishPart();
        }
    }

    Process {
        id: docProc

        command: ["horneroctl", "--json", "gaming", "doctor"]
        onRunningChanged: if (!running && root._docPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._docBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._docPending)
                return;
            root._docPending = false;
            root._nextDocCode = code;
            root._finishPart();
        }
    }

    Process {
        id: perfProc

        command: ["horneroctl", "--json", "perf", "status"]
        onRunningChanged: if (!running && root._perfPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._perfBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._perfPending)
                return;
            root._perfPending = false;
            root._nextPerfCode = code;
            root._finishPart();
        }
    }

    Process {
        id: kernProc

        command: ["horneroctl", "--json", "kernel", "status"]
        onRunningChanged: if (!running && root._kernPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root._kernBuf += data + "\n";
            }
        }
        onExited: code => {
            if (!root._kernPending)
                return;
            root._kernPending = false;
            root._nextKernCode = code;
            root._finishPart();
        }
    }

    Process {
        id: expProc

        command: ["horneroctl", "mode", "set", "gaming"]
        onRunningChanged: if (!running && root._expPending)
            lostExit.restart()
        onExited: {
            if (!root._expPending)
                return;
            root._expPending = false;
            root.switchingExperience = false;
        }
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.active && !root.gamingExperience && !root._allMissing
        onTriggered: root.refresh(false)
    }

    onActiveChanged: {
        if (root.active && !root.gamingExperience)
            root.refresh(false);
    }

    Component.onCompleted: {
        root._storeCb = snap => root._sync(snap);
        root._sync(Store.subscribe(root._storeCb));
        if (root.active && !root.gamingExperience)
            root.refresh(false);
    }

    Component.onDestruction: {
        if (root._storeCb)
            Store.unsubscribe(root._storeCb);
        Store.releaseOwner(root._ownerId);
    }
}
