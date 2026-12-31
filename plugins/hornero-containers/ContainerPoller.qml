pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "ContainersStore.js" as Store

Item {
    id: root

    property string runtimeMode: "auto"
    property int refreshSeconds: 15
    property bool active: true

    readonly property var all: _snapshot.all
    readonly property bool loaded: _snapshot.loaded
    readonly property bool failed: _snapshot.failed
    readonly property bool podmanMissing: Store.isRuntimeMissing("podman")
    readonly property bool dockerMissing: Store.isRuntimeMissing("docker")

    property var _snapshot: Store.emptySnapshot()
    readonly property int _ownerId: Store.nextOwnerId()
    property string _buffer: ""
    property var _collected: []
    property int _stage: 0
    property bool _podmanOk: false
    property bool _dockerOk: false
    property string _pendingRuntime: ""
    property var _listener: null

    function _applySnapshot(key, snap) {
        if (key === Store.makeKey(root.runtimeMode))
            root._snapshot = snap;
    }

    function refresh(force) {
        if (!root.active)
            return;
        if (podmanProc.running || dockerProc.running)
            return;
        if (!Store.tryStartFetch(root._ownerId, root.runtimeMode, Date.now(), root.refreshSeconds * 1000, !!force))
            return;
        root._collected = [];
        root._podmanOk = false;
        root._dockerOk = false;
        root._stage = 0;
        root._runStage();
    }

    function _runStage() {
        if (root._stage === 0 && root.runtimeMode !== "docker" && !Store.isRuntimeMissing("podman")) {
            root._buffer = "";
            root._pendingRuntime = "podman";
            podmanProc.running = true;
            return;
        }
        if (root._stage <= 1 && !Store.isRuntimeMissing("docker") && (root.runtimeMode === "docker" || root.runtimeMode === "both" || (root.runtimeMode === "auto" && !root._podmanOk))) {
            root._stage = 1;
            root._buffer = "";
            root._pendingRuntime = "docker";
            dockerProc.running = true;
            return;
        }
        root._stage = 2;
        Store.finishFetch(root._ownerId, root.runtimeMode, {
            all: root._collected,
            loaded: true,
            failed: !(root._podmanOk || root._dockerOk),
            podmanOk: root._podmanOk,
            dockerOk: root._dockerOk
        });
    }

    function _consume(runtime, code) {
        root._pendingRuntime = "";
        if (code === 0) {
            try {
                root._collected = root._collected.concat(Store.parseList(root._buffer, runtime));
                if (runtime === "podman")
                    root._podmanOk = true;
                else
                    root._dockerOk = true;
            } catch (e) {
            }
        }
        root._stage = runtime === "podman" ? 1 : 2;
        root._runStage();
    }

    Timer {
        id: lostExit

        interval: 1000
        onTriggered: {
            if (root._pendingRuntime.length > 0) {
                Store.markRuntimeMissing(root._pendingRuntime);
                root._consume(root._pendingRuntime, -1);
            }
        }
    }

    Process {
        id: podmanProc

        command: ["podman", "ps", "--all", "--format", "json"]
        onRunningChanged: if (!running && root._pendingRuntime === "podman")
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => root._consume("podman", code)
    }

    Process {
        id: dockerProc

        command: ["docker", "ps", "--all", "--format", "{{json .}}"]
        onRunningChanged: if (!running && root._pendingRuntime === "docker")
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => root._consume("docker", code)
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.active && !Store.isAllMissing(root.runtimeMode)
        onTriggered: root.refresh(false)
    }

    onActiveChanged: if (active)
        refresh(false)
    onRuntimeModeChanged: {
        Store.resetMissing();
        root._snapshot = Store.subscribe(root._listener, root.runtimeMode);
        if (root.active)
            refresh(true);
    }

    Component.onCompleted: {
        root._listener = function (key, snap) {
            root._applySnapshot(key, snap);
        };
        root._snapshot = Store.subscribe(root._listener, root.runtimeMode);
        if (root.active)
            refresh(false);
    }

    Component.onDestruction: {
        if (root._listener)
            Store.unsubscribe(root._listener);
        Store.releaseOwner(root._ownerId);
    }
}
