import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Disk Usage desktop widget (multi-instance): pin a specific mount point
// (e.g. "/" or "/home") over the shared PluginKit System.disks facade.
// Read-only Signal instrument.
Item {
    id: root

    property string hostInstanceId: ""
    property int hostAvailableWidth: 260
    property int hostAvailableHeight: 140
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(160, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 260)
    readonly property int contentHeight: Math.max(88, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 140)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 220

    readonly property string pinnedMount: String(pluginSettings.value("pinnedMount", "/") || "/").trim() || "/"
    readonly property int warnPercent: {
        const value = Number(pluginSettings.value("warnPercent", 90));
        return isFinite(value) && value >= 50 ? Math.min(100, Math.floor(value)) : 90;
    }
    readonly property bool showFreeSpace: pluginSettings.value("showFreeSpace", true) !== false

    readonly property string widgetTitle: root.pinnedMount
    readonly property string widgetContext: root.disk !== null ? Math.round(root.fracOf(root.disk) * 100) + "%" : ""

    implicitWidth: 260
    implicitHeight: Math.max(100, mainCol.implicitHeight)

    Subscription {
        domain: "system"
    }

    Translations {
        id: i18n

        pluginId: "hornero-disk-usage"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-disk-usage"
        instanceId: root.hostInstanceId
    }

    function disks() {
        return (System.disks && System.disks.length !== undefined) ? System.disks : [];
    }

    function nameOf(d) {
        if (!d)
            return "";
        if (typeof d === "string")
            return d;
        return String(d.mount || d.mountPoint || d.path || d.device || "");
    }

    function totalKiB(d) {
        if (!d || typeof d === "string")
            return 0;
        const n = Number(d.total || d.totalBytes || d.size || d.capacity || 0);
        return isFinite(n) && n > 0 ? n : 0;
    }

    function usedKiB(d) {
        if (!d || typeof d === "string")
            return 0;
        if (d.used !== undefined && d.used !== null && isFinite(Number(d.used)))
            return Math.max(0, Number(d.used));
        if (d.usedBytes !== undefined && d.usedBytes !== null && isFinite(Number(d.usedBytes)))
            return Math.max(0, Number(d.usedBytes));
        const total = totalKiB(d);
        const freeRaw = Number(d.available || d.free || d.freeBytes || 0);
        const free = isFinite(freeRaw) ? Math.max(0, freeRaw) : 0;
        return total > 0 ? Math.max(0, total - free) : 0;
    }

    function freeKiB(d) {
        if (!d || typeof d === "string")
            return 0;
        if (d.free !== undefined && d.free !== null && isFinite(Number(d.free)))
            return Math.max(0, Number(d.free));
        if (d.available !== undefined && d.available !== null && isFinite(Number(d.available)))
            return Math.max(0, Number(d.available));
        const total = totalKiB(d);
        return total > 0 ? Math.max(0, total - usedKiB(d)) : 0;
    }

    function fracOf(d) {
        if (d && typeof d !== "string") {
            const p = (d.perc !== undefined ? d.perc : (d.percent !== undefined ? d.percent : d.usedPerc));
            if (p !== undefined && p !== null && isFinite(Number(p))) {
                const raw = Number(p) > 1 ? Number(p) / 100 : Number(p);
                return Math.max(0, Math.min(1, raw));
            }
        }
        const total = totalKiB(d);
        return total > 0 ? Math.max(0, Math.min(1, usedKiB(d) / total)) : 0;
    }

    function fmtKiB(kib) {
        const k = Math.max(0, Number(kib) || 0);
        if (k >= 1073741824)
            return (k / 1073741824).toFixed(1) + " TiB";
        if (k >= 1048576)
            return (k / 1048576).toFixed(1) + " GiB";
        if (k >= 1024)
            return (k / 1024).toFixed(1) + " MiB";
        return Math.round(k) + " KiB";
    }

    readonly property var disk: {
        const list = disks();
        for (let i = 0; i < list.length; i++) {
            if (nameOf(list[i]) === root.pinnedMount)
                return list[i];
        }
        return null;
    }

    readonly property real frac: disk !== null ? fracOf(disk) : 0
    readonly property bool nearFull: disk !== null && frac * 100 >= warnPercent

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: Theme.spacing.small
        Accessible.name: i18n.tr("Single Mount")

        UiState {
            visible: root.disk === null
            width: parent.width
            kind: "unavailable"
            message: i18n.tr("Mount %1 not reported.").arg(root.pinnedMount)
        }

        Column {
            visible: root.disk !== null
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "eyebrow"
                    text: root.pinnedMount
                    elide: Text.ElideMiddle
                }

                UiChip {
                    visible: root.nearFull
                    text: i18n.tr("Nearly full")
                    tone: "signal"
                }

                UiText {
                    role: "value"
                    text: Math.round(root.frac * 100) + " %"
                }
            }

            UiPartition {
                visible: !root.compactLayout
                width: parent.width
                total: root.totalKiB(root.disk) / 1048576
                used: root.usedKiB(root.disk) / 1048576
                usedLabel: root.fmtKiB(root.usedKiB(root.disk))
                available: root.totalKiB(root.disk) > 0
            }

            UiMeterRow {
                visible: root.compactLayout
                width: parent.width
                label: root.pinnedMount
                labelWidth: 48
                valueWidth: 48
                value: root.frac
                valueText: Math.round(root.frac * 100) + " %"
                threshold: root.warnPercent / 100
            }

            UiText {
                visible: root.showFreeSpace
                width: parent.width
                role: "caption"
                elide: Text.ElideRight
                text: i18n.tr("Free") + ": " + root.fmtKiB(root.freeKiB(root.disk)) + " / " + root.fmtKiB(root.totalKiB(root.disk))
            }
        }
    }
}
