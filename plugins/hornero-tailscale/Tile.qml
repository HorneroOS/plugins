import QtQuick
import Quickshell.Io
import Hornero.PluginKit
import "TailscaleStore.js" as Store

// Quick-setting tile (PluginKit 4): reports Tailscale VPN state and toggles
// tailscale up/down from Utilities quick toggles.
Item {
    id: root

    readonly property bool checked: backendState === "Running"
    readonly property string subtitle: !loaded ? "" : failed ? i18n.tr("Unavailable") : checked ? (exitNodeName.length > 0 ? exitNodeName : i18n.tr("Connected")) : i18n.tr("Disconnected")
    property bool busy: false

    property bool loaded: false
    property bool failed: false
    property string backendState: ""
    property string exitNodeName: ""
    property string buffer: ""
    property bool _statusPending: false
    property bool _togglePending: false
    property bool _waitingFollowUp: false
    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()

    Translations {
        id: i18n

        pluginId: "hornero-tailscale"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-tailscale"
    }

    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 15)) || 15))

    function parseStatus(text) {
        const raw = String(text || "").trim();
        if (raw.length === 0)
            return false;
        let data;
        try {
            data = JSON.parse(raw);
        } catch (e) {
            return false;
        }
        if (!data || typeof data !== "object")
            return false;

        backendState = String(data.BackendState || "Unknown");
        let activeExit = "";
        const peerMap = data.Peer || {};
        const keys = Object.keys(peerMap);
        for (let i = 0; i < keys.length; i++) {
            const p = peerMap[keys[i]];
            if (p && p.ExitNode)
                activeExit = String(p.HostName || p.DNSName || keys[i]).replace(/\.$/, "");
        }
        exitNodeName = activeExit;
        return true;
    }

    function _applyStore(snap: var, followUp: bool): void {
        if (snap && snap.hasResult && !root._waitingFollowUp) {
            root.binaryMissing = !!snap.binaryMissing;
            root.failed = !(snap.ok && root.parseStatus(snap.raw));
            root.loaded = true;
            if (!root._togglePending && !toggleProc.running && !root._statusPending && !statusProc.running)
                root.busy = false;
        }
        if (followUp && root._waitingFollowUp) {
            root._waitingFollowUp = false;
            root.refresh(true);
        }
    }

    property bool binaryMissing: false

    function refresh(force: bool): void {
        if (statusProc.running || toggleProc.running)
            return;
        if (force)
            binaryMissing = false;
        if (binaryMissing)
            return;
        const gate = Store.tryStartFetch(root._ownerId, Date.now(), Math.max(5000, root.refreshSeconds * 1000), !!force);
        if (gate === "queued") {
            root._waitingFollowUp = true;
            return;
        }
        if (gate !== "start") {
            if (Store.hasResult)
                root._applyStore(Store.snapshot(), false);
            else if (!root._togglePending && !toggleProc.running && !root._statusPending && !statusProc.running)
                root.busy = false;
            return;
        }
        root._waitingFollowUp = false;
        buffer = "";
        _statusPending = true;
        statusProc.running = true;
    }

    function toggle(): void {
        if (root.busy || statusProc.running || toggleProc.running || failed)
            return;
        busy = true;
        _togglePending = true;
        toggleProc.command = checked ? ["tailscale", "down"] : ["tailscale", "up", "--timeout=5s"];
        toggleProc.running = true;
    }

    Timer {
        id: lostExit

        interval: 400
        onTriggered: {
            if (root._statusPending && !statusProc.running) {
                root._statusPending = false;
                root.binaryMissing = true;
                root.failed = true;
                root.loaded = true;
                root.busy = false;
                Store.finishFetch(root._ownerId, false, "", true);
            }
            if (root._togglePending && !toggleProc.running) {
                root._togglePending = false;
                root.refresh(true);
                if (!root._statusPending && !root._waitingFollowUp)
                    root.busy = false;
            }
        }
    }

    Process {
        id: statusProc

        command: ["tailscale", "status", "--json"]
        onRunningChanged: if (!running && root._statusPending)
            lostExit.restart()
        stdout: SplitParser {
            onRead: data => {
                root.buffer += data + "\n";
            }
        }
        onExited: (code, status) => {
            if (!root._statusPending)
                return;
            root._statusPending = false;
            root.binaryMissing = false;
            const ok = code === 0 && root.parseStatus(root.buffer);
            root.failed = !ok;
            root.loaded = true;
            root.busy = false;
            Store.finishFetch(root._ownerId, ok, ok ? root.buffer : "", false);
        }
    }

    Process {
        id: toggleProc

        command: ["tailscale", "up", "--timeout=5s"]
        onRunningChanged: if (!running && root._togglePending)
            lostExit.restart()
        onExited: (code, status) => {
            if (!root._togglePending)
                return;
            root._togglePending = false;
            root.refresh(true);
            if (!root._statusPending && !root._waitingFollowUp)
                root.busy = false;
        }
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: root.visible && Theme.experience !== "gaming" && !root.binaryMissing
        onTriggered: root.refresh(false)
    }

    onVisibleChanged: if (visible && Theme.experience !== "gaming" && !root.binaryMissing)
        refresh(false)
    Component.onCompleted: {
        root._storeCb = (snap, followUp) => root._applyStore(snap, followUp);
        const existing = Store.subscribe(root._storeCb);
        if (existing && existing.hasResult)
            root._applyStore(existing, false);
        if (root.visible && Theme.experience !== "gaming" && !root.binaryMissing)
            refresh(false);
    }
    Component.onDestruction: {
        if (root._storeCb)
            Store.unsubscribe(root._storeCb);
        Store.releaseOwner(root._ownerId);
    }
}
