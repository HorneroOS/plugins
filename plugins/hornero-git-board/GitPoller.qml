pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "GitBoardStore.js" as Store

Item {
    id: root

    property string repoSetting: ""
    property int maxRepos: 5
    property int refreshSeconds: 30
    property bool showLastCommit: true
    property bool active: true

    readonly property var rows: _snapshot.rows
    readonly property bool loaded: _snapshot.loaded
    readonly property bool scanning: _localScanning || _snapshot.scanning
    readonly property string requestKey: Store.makeKey(repoSetting, maxRepos, showLastCommit)

    property var _snapshot: Store.emptySnapshot()
    readonly property int _ownerId: Store.nextOwnerId()
    property bool _localScanning: false
    property var _queue: []
    property var _collected: []
    property var _current: null
    property var _pending: null
    property string _buffer: ""
    property bool _statusPending: false
    property bool _logPending: false
    property var _listener: null

    function _applySnapshot(key, snap) {
        if (key === root.requestKey)
            root._snapshot = snap;
    }

    function refresh(force) {
        if (!root.active || root._localScanning)
            return;
        const repos = Store.splitRepos(root.repoSetting, root.maxRepos);
        if (repos.length === 0) {
            root._snapshot = { rows: [], loaded: true, scanning: false };
            return;
        }
        if (!Store.tryStartFetch(root._ownerId, root.requestKey, Date.now(), root.refreshSeconds * 1000, !!force))
            return;
        root._localScanning = true;
        root._queue = repos;
        root._collected = [];
        root._next();
    }

    function _next() {
        if (root._queue.length === 0) {
            root._localScanning = false;
            Store.finishFetch(root._ownerId, root.requestKey, {
                rows: root._collected,
                loaded: true,
                scanning: false
            });
            return;
        }
        root._current = { path: root._queue[0] };
        root._queue = root._queue.slice(1);
        root._buffer = "";
        root._statusPending = true;
        statusProc.running = true;
    }

    function _finishEntry(entry) {
        root._collected = root._collected.concat([entry]);
        root._next();
    }

    function _failCurrentStatus() {
        if (!root._current) {
            root._next();
            return;
        }
        const path = root._current.path;
        const failedEntry = Store.parseStatus("");
        failedEntry.path = path;
        failedEntry.name = Store.baseName(path);
        failedEntry.error = true;
        failedEntry.commit = "";
        failedEntry.when = "";
        root._finishEntry(failedEntry);
    }

    Timer {
        id: lostExit

        interval: 1000
        onTriggered: {
            if (root._statusPending && !statusProc.running) {
                root._statusPending = false;
                Store.markBinaryMissing();
                root._failCurrentStatus();
            }
            if (root._logPending && !logProc.running) {
                root._logPending = false;
                Store.markBinaryMissing();
                const entry = root._pending;
                root._pending = null;
                if (!entry)
                    root._next();
                else
                    root._finishEntry(entry);
            }
        }
    }

    Process {
        id: statusProc

        command: ["git", "-c", "core.fsmonitor=false", "--no-optional-locks", "-C", root._current ? root._current.path : "/", "status", "--porcelain=v2", "--branch", "--untracked-files=normal"]
        onRunningChanged: if (!running && root._statusPending)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => {
            if (!root._statusPending)
                return;
            root._statusPending = false;
            if (!root._current) {
                root._next();
                return;
            }
            const path = root._current.path;
            if (code !== 0) {
                root._failCurrentStatus();
                return;
            }
            const entry = Store.parseStatus(root._buffer);
            entry.path = path;
            entry.name = Store.baseName(path);
            entry.error = false;
            entry.commit = "";
            entry.when = "";
            if (root.showLastCommit) {
                root._pending = entry;
                root._buffer = "";
                root._logPending = true;
                logProc.running = true;
            } else {
                root._finishEntry(entry);
            }
        }
    }

    Process {
        id: logProc

        command: ["git", "-c", "core.fsmonitor=false", "--no-optional-locks", "-C", root._current ? root._current.path : "/", "log", "-1", "--format=%s%x09%cr"]
        onRunningChanged: if (!running && root._logPending)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => {
            if (!root._logPending)
                return;
            root._logPending = false;
            const entry = root._pending;
            root._pending = null;
            if (!entry) {
                root._next();
                return;
            }
            if (code === 0) {
                const parts = root._buffer.trim().split("\t");
                entry.commit = parts[0] || "";
                entry.when = parts[1] || "";
            }
            root._finishEntry(entry);
        }
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.active && root.repoSetting.length > 0 && !Store.isBinaryMissing()
        onTriggered: root.refresh(false)
    }

    Timer {
        id: refreshDelay

        interval: 1000
        onTriggered: if (root.active) {
            Store.resetBinaryMissing();
            root.refresh(true);
        }
    }

    onActiveChanged: if (active && repoSetting.length > 0)
        refresh(false)
    onRequestKeyChanged: {
        root._snapshot = Store.subscribe(root._listener, root.requestKey);
        if (root.active)
            refreshDelay.restart();
    }

    Component.onCompleted: {
        root._listener = function (key, snap) {
            root._applySnapshot(key, snap);
        };
        root._snapshot = Store.subscribe(root._listener, root.requestKey);
        if (root.active)
            refresh(false);
    }

    Component.onDestruction: {
        if (root._listener)
            Store.unsubscribe(root._listener);
        Store.releaseOwner(root._ownerId);
    }
}
