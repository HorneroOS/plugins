import QtQuick
import Quickshell.Io
import Hornero.PluginKit
import "GamingHudStore.js" as Store

// Shared data layer for hornero-gaming-hud.
// CRITICAL: Zero notifications, zero overlays, and ZERO background polling
// when hidden or while Theme.experience === "gaming".
Item {
    id: root

    property bool active: false

    property bool loaded: false
    property bool gameModeAvailable: false
    property bool gameModeActive: false
    property string gamescopeVersion: ""
    property string mangohudVersion: ""
    property var controllers: []
    property double lastUpdatedMs: 0
    property bool switchingExperience: false

    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()
    property int _pending: 0
    property bool _gmPending: false
    property bool _gsPending: false
    property bool _mhPending: false
    property bool _upPending: false
    property bool _expPending: false
    property string _gmBuf: ""
    property string _gsBuf: ""
    property string _mhBuf: ""
    property string _upBuf: ""
    property bool _nextGmAvail: false
    property bool _nextGmActive: false
    property string _nextGs: ""
    property string _nextMh: ""
    property var _nextCtrls: []

    Settings {
        id: pluginSettings

        pluginId: "hornero-gaming-hud"
    }

    readonly property bool showTools: pluginSettings.value("showTools", true) !== false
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
        root.lastUpdatedMs = snap.lastUpdatedMs;
    }

    function refresh(force: bool): void {
        if (!force && (!root.active || root.gamingExperience))
            return;
        if (root._pending > 0)
            return;
        if (!Store.canStartFetch(root._ownerId, Date.now(), Math.max(15000, root.refreshSeconds * 1000), !!force)) {
            root._sync(Store.snapshot);
            return;
        }
        root._gmBuf = "";
        root._gsBuf = "";
        root._mhBuf = "";
        root._upBuf = "";
        root._nextGmAvail = false;
        root._nextGmActive = false;
        root._nextGs = "";
        root._nextMh = "";
        root._nextCtrls = [];
        root._pending = 4;
        root._gmPending = true;
        root._gsPending = true;
        root._mhPending = true;
        root._upPending = true;
        gmProc.running = true;
        gsProc.running = true;
        mhProc.running = true;
        upowerProc.running = true;
    }

    function toggleGamingExperience(): void {
        if (root.switchingExperience || expProc.running)
            return;
        const target = root.gamingExperience ? "everyday" : "gaming";
        root.switchingExperience = true;
        root._expPending = true;
        expProc.command = ["horneroctl", "experience", "set", target];
        expProc.running = true;
    }

    function _finishPart(): void {
        root._pending -= 1;
        if (root._pending > 0)
            return;
        const nextSnap = {
            loaded: true,
            gameModeAvailable: root._nextGmAvail,
            gameModeActive: root._nextGmActive,
            gamescopeVersion: root._nextGs,
            mangohudVersion: root._nextMh,
            controllers: root._nextCtrls,
            lastUpdatedMs: Date.now()
        };
        root._sync(nextSnap);
        Store.finishFetch(root._ownerId, nextSnap);
    }

    Timer {
        id: lostExit

        interval: 450
        onTriggered: {
            if (root._gmPending && !gmProc.running) {
                root._gmPending = false;
                root._nextGmAvail = false;
                root._nextGmActive = false;
                root._finishPart();
            }
            if (root._gsPending && !gsProc.running) {
                root._gsPending = false;
                root._nextGs = "";
                root._finishPart();
            }
            if (root._mhPending && !mhProc.running) {
                root._mhPending = false;
                root._nextMh = "";
                root._finishPart();
            }
            if (root._upPending && !upowerProc.running) {
                root._upPending = false;
                root._nextCtrls = [];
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
        id: expProc

        command: ["horneroctl", "experience", "set", "gaming"]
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
        running: root.active && !root.gamingExperience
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
