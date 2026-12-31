pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Hornero.PluginKit
import "../TailscaleStore.js" as Store

// Tailscale desktop widget: scrollable roster of online tailnet peers
// over shared TailscaleStore.
Item {
    id: root

    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 320)
    readonly property int contentHeight: Math.max(120, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 240)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 250

    readonly property int refreshSeconds: Math.max(5, Math.min(300, Number(pluginSettings.value("refreshSeconds", 15)) || 15))
    readonly property int maxPeers: Math.max(1, Math.min(20, Number(pluginSettings.value("maxPeers", 6)) || 6))

    property bool loaded: false
    property bool failed: false
    property bool binaryMissing: false
    property var onlinePeers: []
    property int totalPeers: 0
    property string buffer: ""
    property bool _statusPending: false
    property bool _waitingFollowUp: false
    property var _storeCb: null
    readonly property int _ownerId: Store.nextOwnerId()

    readonly property string widgetTitle: i18n.tr("Tailnet Peers")
    readonly property string widgetContext: root.loaded && !root.failed ? i18n.tr("%1 of %2").arg(root.onlinePeers.length).arg(root.totalPeers) : ""

    implicitWidth: 320
    implicitHeight: 240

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

        const peers = [];
        let count = 0;
        const peerMap = data.Peer || {};
        const keys = Object.keys(peerMap);
        for (let i = 0; i < keys.length; i++) {
            const p = peerMap[keys[i]];
            if (!p)
                continue;
            count += 1;
            if (p.Online) {
                const pName = String(p.HostName || p.DNSName || keys[i]).replace(/\.$/, "");
                const pIps = Array.isArray(p.TailscaleIPs) ? p.TailscaleIPs : [];
                peers.push({
                    name: pName,
                    ip: pIps.length > 0 ? String(pIps[0]) : "",
                    exitNode: Boolean(p.ExitNode)
                });
            }
        }
        peers.sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
        onlinePeers = peers;
        totalPeers = count;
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

    function refresh(force: bool): void {
        if (statusProc.running)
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
        id: rootCol

        width: root.contentWidth
        height: root.contentHeight
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Tailnet Peers")

        RowLayout {
            id: headerRow

            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                Layout.fillWidth: true
                role: "caption"
                elide: Text.ElideRight
                text: root.loaded && !root.failed ? i18n.tr("Peers online") + ": " + i18n.tr("%1 of %2").arg(root.onlinePeers.length).arg(root.totalPeers) : i18n.tr("Tailnet Peers")
            }

            UiButton {
                variant: "quiet"
                glyph: "refresh"
                tooltipText: i18n.tr("Refresh Tailscale status")
                accessibleName: i18n.tr("Refresh Tailscale status")
                onClicked: root.refresh(true)
            }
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

        UiState {
            visible: root.loaded && !root.failed && root.onlinePeers.length === 0
            width: parent.width
            kind: "empty"
            message: i18n.tr("No online peers.")
        }

        UiScrollArea {
            visible: root.loaded && !root.failed && root.onlinePeers.length > 0
            width: parent.width
            height: Math.max(48, root.contentHeight - headerRow.height - rootCol.spacing)
            accessibleName: i18n.tr("Tailnet Peers")

            Column {
                width: parent.width - 8
                spacing: Theme.spacing.small

                Repeater {
                    model: root.onlinePeers.slice(0, root.maxPeers)

                    delegate: UiDetailRow {
                        id: peerRow

                        required property var modelData

                        width: parent.width
                        label: peerRow.modelData.name + (peerRow.modelData.exitNode ? " · " + i18n.tr("Exit") : "")
                        value: root.compactLayout ? "" : peerRow.modelData.ip
                    }
                }
            }
        }
    }
}
