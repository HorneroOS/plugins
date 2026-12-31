pragma ComponentBehavior: Bound

import QtQuick
pragma ComponentBehavior: Bound

import QtQuick.Layouts
import Quickshell.Io
import Hornero.PluginKit
import ".." as Plugin

// Dev Pulse desktop widget: scrollable queue of failing checks, review
// requests, and assigned GitHub items over shared GithubData / GithubStore.
Item {
    id: root

    property int hostAvailableWidth: 360
    property int hostAvailableHeight: 260
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(200, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 360)
    readonly property int contentHeight: Math.max(120, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 260)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 260

    readonly property string widgetTitle: i18n.tr("Review Queue")
    readonly property string widgetContext: root.queueItems.length > 0 ? i18n.formatNumber(root.queueItems.length) : ""

    property bool _openPending: false

    readonly property var queueItems: {
        const list = [];
        for (const item of pulse.failingItems)
            list.push({ "badge": i18n.tr("Failing"), "tone": "alert", "item": item });
        for (const item of pulse.reviewItems)
            list.push({ "badge": i18n.tr("Review"), "tone": "cue", "item": item });
        for (const item of pulse.assignedItems)
            list.push({ "badge": i18n.tr("Assigned"), "tone": "neutral", "item": item });
        return list;
    }

    implicitWidth: 360
    implicitHeight: 260

    Translations {
        id: i18n

        pluginId: "hornero-github-stats"
    }

    Plugin.GithubData {
        id: pulse

        active: root.visible && Theme.experience !== "gaming"
    }

    Timer {
        id: lostExit

        interval: 400
        onTriggered: {
            if (root._openPending && !openProc.running)
                root._openPending = false;
        }
    }

    Process {
        id: openProc

        property string target: ""

        command: ["xdg-open", target]
        onRunningChanged: if (!running && root._openPending)
            lostExit.restart()
        onExited: root._openPending = false
    }

    function openItem(url: string): void {
        if (/^https:\/\//.test(url)) {
            openProc.target = url;
            root._openPending = true;
            openProc.running = true;
        }
    }

    Column {
        id: rootCol

        width: root.contentWidth
        height: root.contentHeight
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Review Queue")

        RowLayout {
            id: headerRow

            width: parent.width
            spacing: Theme.spacing.small

            UiChip {
                text: i18n.tr("%1 failing").arg(i18n.formatNumber(pulse.failingItems.length))
                tone: pulse.failingItems.length > 0 ? "alert" : "neutral"
            }

            UiChip {
                text: i18n.tr("%1 reviews").arg(i18n.formatNumber(pulse.reviewItems.length))
                tone: pulse.reviewItems.length > 0 ? "cue" : "neutral"
            }

            Item {
                Layout.fillWidth: true
            }

            UiButton {
                variant: "quiet"
                glyph: "refresh"
                enabled: !pulse.loading
                tooltipText: i18n.tr("Refresh GitHub activity")
                accessibleName: i18n.tr("Refresh GitHub activity")
                onClicked: pulse.refresh(true)
            }
        }

        UiState {
            visible: pulse.loading && !pulse.hasData
            width: parent.width
            kind: "loading"
            message: i18n.tr("Collecting GitHub activity…")
        }

        UiState {
            visible: pulse.failed && !pulse.hasData
            width: parent.width
            kind: "error"
            message: i18n.tr("GitHub unavailable.")
        }

        UiState {
            visible: pulse.hasData && root.queueItems.length === 0
            width: parent.width
            kind: "empty"
            message: i18n.tr("No failing checks or pending reviews.")
        }

        UiScrollArea {
            visible: root.queueItems.length > 0
            width: parent.width
            height: Math.max(48, root.contentHeight - headerRow.height - rootCol.spacing)
            accessibleName: i18n.tr("Review Queue")

            Column {
                width: parent.width - 8
                spacing: Theme.spacing.small

                Repeater {
                    model: root.queueItems

                    delegate: Rectangle {
                        id: queueCard

                        required property var modelData

                        width: parent.width
                        height: itemRow.implicitHeight + Theme.padding.small * 2
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule

                        RowLayout {
                            id: itemRow

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Theme.padding.normal
                            anchors.rightMargin: Theme.padding.small
                            spacing: Theme.spacing.small

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                UiText {
                                    Layout.fillWidth: true
                                    role: "body"
                                    elide: Text.ElideRight
                                    text: String((queueCard.modelData.item && queueCard.modelData.item.title) || "")
                                }

                                Row {
                                    spacing: Theme.spacing.small

                                    UiChip {
                                        text: queueCard.modelData.badge
                                        tone: queueCard.modelData.tone
                                    }

                                    UiText {
                                        visible: !root.compactLayout
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "caption"
                                        elide: Text.ElideRight
                                        text: String((queueCard.modelData.item && queueCard.modelData.item.repo) || "")
                                    }
                                }
                            }

                            UiButton {
                                visible: /^https:\/\//.test(String((queueCard.modelData.item && queueCard.modelData.item.url) || ""))
                                variant: "quiet"
                                glyph: "external-link"
                                tooltipText: i18n.tr("Open in browser")
                                accessibleName: i18n.tr("Open %1 in browser").arg(String((queueCard.modelData.item && queueCard.modelData.item.title) || ""))
                                onClicked: root.openItem(String(queueCard.modelData.item.url || ""))
                            }
                        }
                    }
                }
            }
        }
    }
}
