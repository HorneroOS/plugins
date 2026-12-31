pragma ComponentBehavior: Bound

import QtQuick
pragma ComponentBehavior: Bound

import QtQuick.Layouts
import Hornero.PluginKit
import ".." as Plugin

// Agent Deck desktop widget: scrollable breakdown of all discovered
// coding-agent providers, quota windows, and local token counts.
Item {
    id: root

    property int hostAvailableWidth: 360
    property int hostAvailableHeight: 280
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(200, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 360)
    readonly property int contentHeight: Math.max(120, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 280)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 260

    readonly property string widgetTitle: i18n.tr("Agent Activity")
    readonly property string widgetContext: usage.anyOk ? i18n.tr("%1 active").arg(i18n.formatNumber(usage.okCount)) : ""

    implicitWidth: 360
    implicitHeight: 280

    Translations {
        id: i18n

        pluginId: "hornero-ai-usage"
    }

    Plugin.UsageData {
        id: usage

        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: rootCol

        width: root.contentWidth
        height: root.contentHeight
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Agent Activity")

        RowLayout {
            id: headerRow

            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                Layout.fillWidth: true
                role: "caption"
                elide: Text.ElideRight
                text: usage.anyOk ? i18n.tr("%1 agents reporting activity").arg(i18n.formatNumber(usage.okCount)) : i18n.tr("Agent Deck")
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
            visible: usage.loading && !usage.hasData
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

        UiState {
            visible: !usage.loading && !usage.failed && usage.sortedRecords.length === 0 && !usage.veaselOnline
            width: parent.width
            kind: "empty"
            message: i18n.tr("No coding agents discovered yet.")
        }

        UiScrollArea {
            visible: usage.sortedRecords.length > 0 || usage.veaselOnline
            width: parent.width
            height: Math.max(48, root.contentHeight - headerRow.height - rootCol.spacing)
            accessibleName: i18n.tr("Agent Activity")

            Column {
                width: parent.width - 8
                spacing: Theme.spacing.small

                Rectangle {
                    visible: usage.veaselChecked
                    width: parent.width
                    height: veaselRow.implicitHeight + Theme.padding.small * 2
                    radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                    color: Theme.palette.sunken
                    border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule

                    RowLayout {
                        id: veaselRow

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Theme.padding.normal
                        anchors.rightMargin: Theme.padding.normal
                        spacing: Theme.spacing.small

                        UiText {
                            Layout.fillWidth: true
                            role: "body"
                            text: i18n.tr("Veasel")
                            elide: Text.ElideRight
                        }

                        UiChip {
                            text: usage.veaselOnline ? i18n.tr("Online") : i18n.tr("Offline")
                            tone: usage.veaselOnline ? "phosphor" : "neutral"
                        }

                        UiChip {
                            visible: usage.hasPendingApprovals
                            text: i18n.tr("%1 pending").arg(i18n.formatNumber(usage.veaselPendingApprovals))
                            tone: "alert"
                        }
                    }
                }

                Repeater {
                    model: usage.sortedRecords

                    delegate: Rectangle {
                        id: agentCard

                        required property var modelData

                        width: parent.width
                        height: recCol.implicitHeight + Theme.padding.normal * 2
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule

                        Column {
                            id: recCol

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Theme.padding.normal
                            spacing: Theme.spacing.small

                            RowLayout {
                                width: parent.width
                                spacing: Theme.spacing.small

                                UiText {
                                    Layout.fillWidth: true
                                    role: "subtitle"
                                    text: usage.recordName(agentCard.modelData)
                                    elide: Text.ElideRight
                                }

                                UiChip {
                                    visible: !root.compactLayout && typeof agentCard.modelData.plan === "string" && agentCard.modelData.plan.length > 0
                                    text: String(agentCard.modelData.plan || "")
                                    tone: "signal"
                                }

                                UiChip {
                                    text: usage.statusText(String(agentCard.modelData.status || ""))
                                    tone: agentCard.modelData.status === "ok" ? "phosphor" : "neutral"
                                }
                            }

                            UiDetailRow {
                                visible: agentCard.modelData.status === "ok"
                                width: parent.width
                                label: i18n.tr("Total tokens")
                                value: i18n.formatNumber(Number(agentCard.modelData.totalTokens || 0))
                            }

                            Repeater {
                                model: agentCard.modelData.status === "ok" ? usage.windowsOf(agentCard.modelData) : []

                                delegate: UiMeterRow {
                                    id: winRow

                                    required property var modelData

                                    width: parent.width
                                    label: String(winRow.modelData.label || "").toUpperCase()
                                    labelWidth: root.compactLayout ? 68 : 96
                                    valueWidth: 48
                                    value: Math.max(0, Math.min(1, Number(winRow.modelData.usedPercent || 0) / 100))
                                    valueText: i18n.formatNumber(Math.round(Number(winRow.modelData.usedPercent || 0))) + " %"
                                    threshold: usage.warningPercent / 100
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
