import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Hornero.PluginKit
import "TailscaleStore.js" as Store

// Hornero Tailscale bar pill: compact VPN status indicator with a popover for
// active exit node, tailnet IP, peer summary, and connect/disconnect toggle.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "top"
    property string hostSurface: "bar"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    implicitWidth: indicator.implicitWidth
    implicitHeight: indicator.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-tailscale"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-tailscale"
    }

    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 15)) || 15))

    property bool loaded: false
    property bool failed: false
    property bool busy: false
    property string backendState: ""
    property string selfIp: ""
    property string exitNodeName: ""
    property int onlineCount: 0
    property int totalCount: 0
    property string buffer: ""
    property bool _statusPending: false
    property bool _togglePending: false
    property bool _waitingFollowUp: false
    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()

    readonly property bool isConnected: backendState === "Running"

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
        const self = data.Self || {};
        const ips = Array.isArray(self.TailscaleIPs) ? self.TailscaleIPs : [];
        selfIp = ips.length > 0 ? String(ips[0]) : "";

        let activeExit = "";
        let online = 0;
        let total = 0;
        const peerMap = data.Peer || {};
        const keys = Object.keys(peerMap);
        for (let i = 0; i < keys.length; i++) {
            const p = peerMap[keys[i]];
            if (!p)
                continue;
            total += 1;
            if (p.Online)
                online += 1;
            if (p.ExitNode)
                activeExit = String(p.HostName || p.DNSName || keys[i]).replace(/\.$/, "");
        }
        exitNodeName = activeExit;
        onlineCount = online;
        totalCount = total;
        return true;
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
            return;
        }
        root._waitingFollowUp = false;
        buffer = "";
        _statusPending = true;
        statusProc.running = true;
    }

    function toggleConnection(): void {
        if (toggleProc.running || failed)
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
        // A missing executable never reports an exit: reach error state cleanly.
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
        running: (root.visible || popover.hostOpen || popover.opened) && Theme.experience !== "gaming" && !root.binaryMissing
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

    UiButton {
        id: indicator

        variant: "quiet"
        glyph: root.isConnected ? "shield-lock" : "shield"
        text: (root.hostCompact || root.hostOrientation === "vertical") ? "" : (root.failed ? i18n.tr("VPN") : root.isConnected ? (root.exitNodeName.length > 0 ? root.exitNodeName : i18n.tr("VPN On")) : i18n.tr("VPN Off"))
        tooltipText: (popover.hostOpen || popover.opened) ? "" : (root.isConnected ? i18n.tr("Tailscale connected") : i18n.tr("Tailscale disconnected"))
        accessibleName: root.isConnected ? i18n.tr("Tailscale connected") : i18n.tr("Tailscale disconnected")
        onClicked: popover.toggle()
    }

    UiPopover {
        id: popover

        target: indicator
        accessibleName: i18n.tr("Tailscale")

        Column {
            width: 300
            spacing: Theme.spacing.normal

            UiText {
                role: "subtitle"
                text: i18n.tr("Tailscale")
            }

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

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("Status")
                    value: root.isConnected ? i18n.tr("Connected") : i18n.tr("Disconnected")
                }

                UiDetailRow {
                    width: parent.width
                    visible: root.selfIp.length > 0
                    label: i18n.tr("Tailscale IP")
                    value: root.selfIp
                }

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("Exit node")
                    value: root.exitNodeName.length > 0 ? root.exitNodeName : i18n.tr("None")
                }

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("Peers online")
                    value: i18n.tr("%1 of %2").arg(root.onlineCount).arg(root.totalCount)
                }

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.small

                    UiButton {
                        Layout.fillWidth: true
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
            }
        }
    }
}
