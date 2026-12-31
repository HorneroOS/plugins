pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Battery desktop widget: charge percentage meter, wattage draw, and
// remaining time estimate over the shared PluginKit Power facade.
Item {
    id: root

    property int hostAvailableWidth: 280
    property int hostAvailableHeight: 150
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(160, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 280)
    readonly property int contentHeight: Math.max(88, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 150)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 230

    readonly property int lowBatteryPercent: {
        const value = Number(pluginSettings.value("lowBatteryPercent", 20));
        return isFinite(value) && value >= 5 ? Math.min(50, Math.floor(value)) : 20;
    }
    readonly property int pct: Math.max(0, Math.min(100, Math.round(Number(Power.percentage) || 0)))
    readonly property bool low: Power.hasBattery && Power.onBattery && root.pct <= root.lowBatteryPercent

    function stateLabel(stateText: string): string {
        if (stateText === "charging")
            return i18n.tr("Charging");
        if (stateText === "fully-charged")
            return i18n.tr("Fully charged");
        if (stateText === "discharging")
            return i18n.tr("Discharging");
        if (stateText === "pending-charge")
            return i18n.tr("Pending charge");
        if (stateText)
            return i18n.tr("Unknown");
        return "";
    }

    function fmtDuration(seconds: real): string {
        const s = Number(seconds);
        if (!isFinite(s) || s <= 0)
            return "";
        const h = Math.floor(s / 3600);
        const m = Math.round((s % 3600) / 60);
        return h > 0 ? i18n.tr("%1 h %2 min").arg(h).arg(m) : i18n.tr("%1 min").arg(m);
    }

    readonly property string remainingText: Power.charging ? fmtDuration(Power.timeToFull) : fmtDuration(Power.timeToEmpty)
    readonly property string widgetTitle: i18n.tr("Battery Status")
    readonly property string widgetContext: root.low ? i18n.tr("Low") : (Power.hasBattery ? root.stateLabel(Power.stateText) : "")

    implicitWidth: 280
    implicitHeight: Math.max(104, mainCol.implicitHeight)

    Subscription {
        domain: "power"
    }

    Translations {
        id: i18n

        pluginId: "hornero-battery"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-battery"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Battery Status")

        UiState {
            visible: !Power.hasBattery
            width: parent.width
            kind: "unavailable"
            message: i18n.tr("No battery reported.")
        }

        Column {
            visible: Power.hasBattery
            width: parent.width
            spacing: Theme.spacing.small

            UiMeterRow {
                width: parent.width
                label: i18n.tr("CHG")
                labelWidth: root.compactLayout ? 34 : 40
                valueWidth: 52
                value: root.pct / 100
                valueText: i18n.tr("%1 %").arg(root.pct)
                threshold: root.low ? 0 : 1.01
            }

            GridLayout {
                width: parent.width
                columns: root.compactLayout ? 1 : 2
                columnSpacing: Theme.spacing.small
                rowSpacing: Theme.spacing.small

                UiMetric {
                    Layout.fillWidth: true
                    size: "value"
                    label: Power.charging ? i18n.tr("Time to full") : i18n.tr("Time left")
                    value: root.remainingText
                    available: root.remainingText !== ""
                }

                UiMetric {
                    Layout.fillWidth: true
                    size: "value"
                    label: i18n.tr("Rate")
                    value: Power.energyRate > 0 ? Power.energyRate.toFixed(1) : ""
                    unit: "W"
                    available: Power.energyRate > 0
                }
            }
        }
    }
}
