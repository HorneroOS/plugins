pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "ForgeBoardStore.js" as Store

Item {
    id: root

    property string repoSetting: ""
    property int maxRepos: 4
    property int refreshMinutes: 5
    property bool showPullRequests: true
    property int maxPullRequests: 3
    property bool active: true

    readonly property var rows: _snapshot.rows
    readonly property bool loaded: _snapshot.loaded
    readonly property bool authProblem: _snapshot.authProblem
    readonly property bool missingGh: _snapshot.missingGh
    readonly property string requestKey: Store.makeKey(repoSetting, maxRepos, showPullRequests, maxPullRequests)

    property var _snapshot: Store.emptySnapshot()
    readonly property int _ownerId: Store.nextOwnerId()
    property var _collected: []
    property var _queue: []
    property var _current: null
    property string _buffer: ""
    property string _pendingStep: ""
    property bool _authProblem: false
    property bool _missingGh: false
    property var _listener: null

    function _applySnapshot(key, snap) {
        if (key === root.requestKey)
            root._snapshot = snap;
    }

    function refresh(force) {
        if (!root.active)
            return;
        if (root._queue.length > 0 || runProc.running || prProc.running)
            return;
        const repos = Store.splitRepos(root.repoSetting, root.maxRepos);
        if (repos.length === 0) {
            root._snapshot = { rows: [], loaded: true, authProblem: false, missingGh: false };
            return;
        }
        if (!Store.tryStartFetch(root._ownerId, root.requestKey, Date.now(), root.refreshMinutes * 60000, !!force))
            return;
        root._collected = [];
        root._authProblem = false;
        root._missingGh = false;
        root._queue = repos;
        root._next();
    }

    function _next() {
        if (root._queue.length === 0) {
            Store.finishFetch(root._ownerId, root.requestKey, {
                rows: root._collected,
                loaded: true,
                authProblem: root._authProblem,
                missingGh: root._missingGh
            });
            return;
        }
        root._current = {
            repo: root._queue[0],
            run: { state: "unknown" },
            prs: []
        };
        root._queue = root._queue.slice(1);
        root._buffer = "";
        root._pendingStep = "run";
        runProc.running = true;
    }

    function _stepDone(step, code) {
        if (root._pendingStep !== step || !root._current) {
            root._pendingStep = "";
            return;
        }
        root._pendingStep = "";
        if (step === "run") {
            if (code === 0)
                root._current.run = Store.parseRun(root._buffer);
            else if (code === 4)
                root._authProblem = true;
            else if (code < 0 || code === 127) {
                root._missingGh = true;
                Store.markMissingGh();
            }
            if (root.showPullRequests && code === 0) {
                root._buffer = "";
                root._pendingStep = "pr";
                prProc.running = true;
                return;
            }
        } else if (step === "pr" && code === 0) {
            root._current.prs = Store.parsePrs(root._buffer, root.maxPullRequests);
        }
        root._collected = root._collected.concat([root._current]);
        root._next();
    }

    Process {
        id: runProc

        command: ["gh", "run", "list", "-R", root._current ? root._current.repo : "none/none", "--limit", "1", "--json", "status,conclusion,displayTitle,headBranch"]
        onRunningChanged: if (!running && root._pendingStep === "run")
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => root._stepDone("run", code)
    }

    Process {
        id: prProc

        command: ["gh", "pr", "list", "-R", root._current ? root._current.repo : "none/none", "--author", "@me", "--state", "open", "--json", "number,title,isDraft,reviewDecision,statusCheckRollup"]
        onRunningChanged: if (!running && root._pendingStep === "pr")
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => root._stepDone("pr", code)
    }

    Timer {
        id: lostExit

        interval: 1000
        repeat: false
        running: false
        onTriggered: {
            if (root._pendingStep.length > 0)
                root._stepDone(root._pendingStep, -1);
        }
    }

    Timer {
        interval: root.refreshMinutes * 60000
        repeat: true
        running: root.active && root.repoSetting.length > 0 && !Store.isMissingGh()
        onTriggered: root.refresh(false)
    }

    Timer {
        id: settle

        interval: 1500
        onTriggered: if (root.active) {
            Store.resetMissingGh();
            root.refresh(true);
        }
    }

    onActiveChanged: if (active && repoSetting.length > 0)
        refresh(false)
    onRequestKeyChanged: {
        root._snapshot = Store.subscribe(root._listener, root.requestKey);
        if (root.active)
            settle.restart();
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
