import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import ".." as Plugin

// Agent Deck desktop widget: tightest verified quota meter, reset
// countdown, and live Veasel daemon status over shared UsageData/UsageStore.
Item {
    id: root

    property int hostAvailableWidth: 300
    property int hostAvailableHeight: 170
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(160, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 300)
    readonly property int contentHeight: Math.max(96, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 170)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 245

    readonly property string widgetTitle: i18n.tr("Quota Meter")
    readonly property string widgetContext: usage.hasPendingApprovals ? i18n.tr("%1 pending").arg(i18n.formatNumber(usage.veaselPendingApprovals)) : (usage.worstPercent >= 0 ? i18n.formatNumber(Math.round(usage.worstPercent)) + "%" : "")

    property double nowMs: Date.now()

    implicitWidth: 300
    implicitHeight: Math.max(120, mainCol.implicitHeight)

    Timer {
        interval: 30000
        repeat: true
        running: root.visible && Theme.experience !== "gaming"
        triggeredOnStart: true
        onTriggered: root.nowMs = Date.now()
    }

    Translations {
        id: i18n

        pluginId: "hornero-ai-usage"
    }

    Plugin.UsageData {
        id: usage

        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Quota Meter")

        RowLayout {
            width: parent.width
            spacing: Theme.spacing.small

            UiChip {
                text: usage.veaselOnline ? i18n.tr("Veasel Online") : (usage.anyOk ? i18n.tr("%1 active").arg(i18n.formatNumber(usage.okCount)) : i18n.tr("Agent Deck"))
                tone: usage.veaselOnline ? "phosphor" : "neutral"
            }

            UiChip {
                visible: usage.hasPendingApprovals
                text: i18n.tr("%1 pending").arg(i18n.formatNumber(usage.veaselPendingApprovals))
                tone: "alert"
            }

            Item {
                Layout.fillWidth: true
            }

            UiButton {
                variant: "quiet"
                glyph: "refresh"
                enabled: !usage.loading
                tooltipText: i18n.tr("Refresh AI usage")
                accessibleName: i18n.tr("Refresh AI usage")
                onClicked: usage.refresh(true)
            }
        }

        UiState {
            visible: usage.loading && !usage.hasData && !usage.veaselChecked
            width: parent.width
            kind: "loading"
            message: i18n.tr("Loading AI usage...")
        }

        UiState {
            visible: usage.failed && !usage.veaselOnline
            width: parent.width
            kind: "error"
            message: i18n.tr("AI usage is unavailable.")
        }

        Column {
            visible: usage.anyOk || usage.veaselOnline
            width: parent.width
            spacing: Theme.spacing.small

            UiMeterRow {
                visible: usage.worstPercent >= 0
                width: parent.width
                label: usage.worstLabel.toUpperCase()
                labelWidth: root.compactLayout ? 72 : 96
                valueWidth: 48
                value: Math.max(0, Math.min(1, usage.worstPercent / 100))
                valueText: i18n.formatNumber(Math.round(usage.worstPercent)) + " %"
                threshold: usage.warningPercent / 100
            }

            UiText {
                visible: usage.worstPercent >= 0 && usage.nextResetUnix > 0
                width: parent.width
                role: "caption"
                elide: Text.ElideRight
                text: {
                    const reset = usage.resetInText(usage.nextResetUnix, root.nowMs);
                    return reset.length > 0 ? i18n.tr("Tightest quota resets %1").arg(reset) : "";
                }
            }

            UiText {
                visible: usage.anyOk && usage.worstPercent < 0
                width: parent.width
                role: "caption"
                text: i18n.tr("Quota: unknown - the provider does not expose a limit.")
            }

            UiDetailRow {
                visible: usage.veaselOnline && usage.veaselUsageReported && !root.compactLayout
                width: parent.width
                label: i18n.tr("Veasel tokens")
                value: i18n.formatNumber(usage.veaselTotalTokens)
            }

            UiDetailRow {
                visible: usage.anyOk && !root.compactLayout
                width: parent.width
                label: i18n.tr("Total tokens (this machine)")
                value: i18n.formatNumber(usage.totalTokensLocal)
            }
        }
    }
}
