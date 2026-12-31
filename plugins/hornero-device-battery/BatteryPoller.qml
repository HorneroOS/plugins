pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "DeviceBatteryStore.js" as Store

Item {
    id: root

    property int refreshSeconds: 60
    property bool active: true

    readonly property var all: _snapshot.all
    readonly property bool loaded: _snapshot.loaded
    readonly property bool failed: _snapshot.failed
    readonly property bool pendingRun: _pendingRun

    property var _snapshot: ({ all: [], loaded: false, failed: false })
    readonly property int _ownerId: Store.nextOwnerId()
    property string _buffer: ""
    property bool _pendingRun: false
    property var _listener: null

    function refresh(force) {
        if (!root.active || proc.running)
            return;
        if (!Store.tryStartFetch(root._ownerId, Date.now(), root.refreshSeconds * 1000, !!force))
            return;
        root._buffer = "";
        root._pendingRun = true;
        proc.running = true;
    }

    Timer {
        id: lostExit

        interval: 1000
        repeat: false
        running: false
        onTriggered: {
            if (root._pendingRun) {
                root._pendingRun = false;
                Store.markBinaryMissing();
                Store.finishFetch(root._ownerId, {
                    all: [],
                    loaded: true,
                    failed: true
                });
            }
        }
    }

    Process {
        id: proc

        command: ["upower", "-d"]
        onRunningChanged: if (!running && root._pendingRun)
            lostExit.restart()

        stdout: SplitParser {
            onRead: data => {
                root._buffer += data + "\n";
            }
        }
        onExited: (code, status) => {
            root._pendingRun = false;
            if (code === 0) {
                Store.finishFetch(root._ownerId, {
                    all: Store.parseDevices(root._buffer),
                    loaded: true,
                    failed: false
                });
            } else {
                Store.finishFetch(root._ownerId, {
                    all: [],
                    loaded: true,
                    failed: true
                });
            }
        }
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.active && !Store.isBinaryMissing()
        onTriggered: root.refresh(false)
    }

    onActiveChanged: if (active)
        refresh(false)

    Component.onCompleted: {
        root._listener = function (snap) {
            root._snapshot = snap;
        };
        root._snapshot = Store.subscribe(root._listener);
        if (root.active)
            refresh(false);
    }

    Component.onDestruction: {
        if (root._listener)
            Store.unsubscribe(root._listener);
        Store.releaseOwner(root._ownerId);
    }
}
