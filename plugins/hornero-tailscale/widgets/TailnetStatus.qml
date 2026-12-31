pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Hornero.PluginKit
import "../TailscaleStore.js" as Store

// Tailscale desktop widget: VPN state, tailnet IP, exit node, and
// connect/disconnect toggle over shared TailscaleStore.
Item {
    id: root

    property int hostAvailableWidth: 300
    property int hostAvailableHeight: 170
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 300)
    readonly property int contentHeight: Math.max(100, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 170)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 245

    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 15)) || 15))

    property bool loaded: false
    property bool failed: false
    property bool busy: false
    property bool binaryMissing: false
    property string backendState: ""
    property string selfName: ""
    property string selfIp: ""
    property string tailnetName: ""
    property string exitNodeName: ""
    property int onlineCount: 0
    property int totalPeers: 0
    property string buffer: ""
    property bool _statusPending: false
    property bool _togglePending: false
    property bool _waitingFollowUp: false
    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()

    readonly property bool isConnected: backendState === "Running"
    readonly property string widgetTitle: i18n.tr("Tailnet Status")
    readonly property string widgetContext: root.loaded && !root.failed ? root.stateLabel() : ""

    implicitWidth: 300
    implicitHeight: Math.max(116, mainCol.implicitHeight)

    Translations {
        id: i18n

        pluginId: "hornero-tailscale"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-tailscale"
    }

    function parseStatus(text: string): bool {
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
        const self = data.Self || {};
        selfName = String(self.HostName || "");
        const ips = Array.isArray(self.TailscaleIPs) ? self.TailscaleIPs : [];
        selfIp = ips.length > 0 ? String(ips[0]) : "";
        const net = data.CurrentTailnet || {};
        tailnetName = String(net.Name || "");

        let activeExit = "";
        let online = 0;
        let count = 0;
        const peerMap = data.Peer || {};
        const keys = Object.keys(peerMap);
        for (let i = 0; i < keys.length; i++) {
            const p = peerMap[keys[i]];
            if (!p)
                continue;
            count += 1;
            const pName = String(p.HostName || p.DNSName || keys[i]).replace(/\.$/, "");
            if (p.ExitNode)
                activeExit = pName;
            if (p.Online)
                online += 1;
        }
        exitNodeName = activeExit;
        onlineCount = online;
        totalPeers = count;
        return true;
    }

    function stateLabel(): string {
        if (backendState === "Running")
            return i18n.tr("Connected");
        if (backendState === "Stopped")
            return i18n.tr("Stopped");
        if (backendState === "NeedsLogin")
            return i18n.tr("Needs login");
        return i18n.tr("Offline");
    }

    function stateTone(): string {
        if (backendState === "Running")
            return "phosphor";
        if (backendState === "NeedsLogin")
            return "cue";
        return "neutral";
    }

    function _applyStore(snap: var, followUp: bool): void {
        if (snap && snap.hasResult && !root._waitingFollowUp) {
            root.binaryMissing = !!snap.binaryMissing;
            root.failed = !(snap.ok && root.parseStatus(snap.raw));
            root.loaded = true;
        }
        if (followUp && root._waitingFollowUp) {
            root._waitingFollowUp = false;
            root.refresh(true);
        }
    }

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
            return;
        }
        root._waitingFollowUp = false;
        buffer = "";
        _statusPending = true;
        statusProc.running = true;
    }

    function toggleConnection(): void {
        if (toggleProc.running || failed || binaryMissing)
            return;
        busy = true;
        _togglePending = true;
        toggleProc.command = isConnected ? ["tailscale", "down"] : ["tailscale", "up"];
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
                Store.finishFetch(root._ownerId, false, "", true);
            }
            if (root._togglePending && !toggleProc.running) {
                root._togglePending = false;
                root.busy = false;
                root.refresh(true);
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
            Store.finishFetch(root._ownerId, ok, ok ? root.buffer : "", false);
        }
    }

    Process {
        id: toggleProc

        command: ["tailscale", "up"]
        onRunningChanged: if (!running && root._togglePending)
            lostExit.restart()
        onExited: (code, status) => {
            if (!root._togglePending)
                return;
            root._togglePending = false;
            root.busy = false;
            root.refresh(true);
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

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Tailnet Status")

        UiState {
            visible: !root.loaded
            width: parent.width
            kind: "loading"
            message: i18n.tr("Checking Tailscale status…")
        }

        UiState {
            visible: root.loaded && root.failed
            width: parent.width
            kind: "error"
            message: i18n.tr("Tailscale did not answer. Install tailscale and start tailscaled.")
        }

        Column {
            visible: root.loaded && !root.failed
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiChip {
                    text: root.stateLabel().toUpperCase()
                    tone: root.stateTone()
                }

                Item {
                    Layout.fillWidth: true
                }

                UiButton {
                    variant: root.isConnected ? "quiet" : "primary"
                    text: root.isConnected ? i18n.tr("Disconnect") : i18n.tr("Connect")
                    enabled: !root.busy
                    tooltipText: root.isConnected ? i18n.tr("Disconnect from Tailscale") : i18n.tr("Connect to Tailscale")
                    accessibleName: root.isConnected ? i18n.tr("Disconnect from Tailscale") : i18n.tr("Connect to Tailscale")
                    onClicked: root.toggleConnection()
                }

                UiButton {
                    variant: "quiet"
                    glyph: "refresh"
                    tooltipText: i18n.tr("Refresh Tailscale status")
                    accessibleName: i18n.tr("Refresh Tailscale status")
                    onClicked: root.refresh(true)
                }
            }

            UiDetailRow {
                width: parent.width
                visible: root.selfIp.length > 0
                label: i18n.tr("This device")
                value: root.selfName.length > 0 && !root.compactLayout ? root.selfName + " · " + root.selfIp : root.selfIp
            }

            UiDetailRow {
                width: parent.width
                visible: !root.compactLayout
                label: i18n.tr("Exit node")
                value: root.exitNodeName.length > 0 ? root.exitNodeName : i18n.tr("None")
            }

            UiDetailRow {
                width: parent.width
                label: i18n.tr("Peers online")
                value: i18n.tr("%1 of %2").arg(root.onlineCount).arg(root.totalPeers)
            }
        }
    }
}
