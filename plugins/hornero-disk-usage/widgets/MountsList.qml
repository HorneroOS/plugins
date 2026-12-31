pragma ComponentBehavior: Bound

import QtQuick
pragma ComponentBehavior: Bound

import QtQuick.Layouts
import Hornero.PluginKit

// Disk Usage desktop widget: scrollable list of mounted partitions over
// the shared PluginKit System.disks facade. Read-only Signal instrument.
Item {
    id: root

    property int hostAvailableWidth: 340
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 340)
    readonly property int contentHeight: Math.max(100, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 240)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 250

    readonly property int warnPercent: {
        const value = Number(pluginSettings.value("warnPercent", 90));
        return isFinite(value) && value >= 50 ? Math.min(100, Math.floor(value)) : 90;
    }
    readonly property bool showFreeSpace: pluginSettings.value("showFreeSpace", true) !== false

    readonly property string widgetTitle: i18n.tr("Disk Mounts")
    readonly property string widgetContext: root.disks().length > 0 ? i18n.formatNumber(root.disks().length) : ""

    implicitWidth: 340
    implicitHeight: 240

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
    }

    function disks() {
        return (System.disks && System.disks.length !== undefined) ? System.disks : [];
    }

    function nameOf(d) {
        if (!d)
            return "?";
        if (typeof d === "string")
            return d;
        return String(d.mount || d.mountPoint || d.path || d.device || "?");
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

    Column {
        width: root.contentWidth
        height: root.contentHeight
        spacing: Theme.spacing.small
        Accessible.name: i18n.tr("Disk Mounts")

        UiState {
            visible: root.disks().length === 0
            width: parent.width
            kind: "unavailable"
            message: i18n.tr("No disks reported by the System service.")
        }

        UiScrollArea {
            visible: root.disks().length > 0
            width: parent.width
            height: root.contentHeight
            accessibleName: i18n.tr("Disk Mounts")

            Column {
                width: parent.width - 8
                spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

                Repeater {
                    model: root.disks()

                    delegate: Column {
                        id: mountCol

                        required property var modelData

                        readonly property real frac: root.fracOf(mountCol.modelData)
                        readonly property bool nearFull: frac * 100 >= root.warnPercent

                        width: parent.width
                        spacing: Theme.spacing.small

                        UiMeterRow {
                            visible: root.compactLayout
                            width: parent.width
                            label: root.nameOf(mountCol.modelData)
                            labelWidth: 64
                            valueWidth: 48
                            value: mountCol.frac
                            valueText: Math.round(mountCol.frac * 100) + " %"
                            threshold: root.warnPercent / 100
                        }

                        Column {
                            visible: !root.compactLayout
                            width: parent.width
                            spacing: Theme.spacing.small

                            RowLayout {
                                width: parent.width
                                spacing: Theme.spacing.small

                                UiText {
                                    Layout.fillWidth: true
                                    role: "eyebrow"
                                    text: root.nameOf(mountCol.modelData)
                                    elide: Text.ElideMiddle
                                }

                                UiChip {
                                    visible: mountCol.nearFull
                                    text: i18n.tr("Nearly full")
                                    tone: "signal"
                                }

                                UiText {
                                    role: "value"
                                    text: Math.round(mountCol.frac * 100) + " %"
                                }
                            }

                            UiPartition {
                                width: parent.width
                                total: root.totalKiB(mountCol.modelData) / 1048576
                                used: root.usedKiB(mountCol.modelData) / 1048576
                                usedLabel: root.fmtKiB(root.usedKiB(mountCol.modelData))
                                available: root.totalKiB(mountCol.modelData) > 0
                            }

                            UiText {
                                visible: root.showFreeSpace
                                width: parent.width
                                role: "caption"
                                text: i18n.tr("Free") + ": " + root.fmtKiB(root.freeKiB(mountCol.modelData)) + " / " + root.fmtKiB(root.totalKiB(mountCol.modelData))
                            }
                        }
                    }
                }
            }
        }
    }
}
