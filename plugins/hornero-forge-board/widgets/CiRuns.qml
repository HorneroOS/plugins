pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "../ForgeBoardStore.js" as Store
import ".."

Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""
    property string hostInstanceId: ""
    property string hostScreenName: ""

    readonly property string widgetTitle: i18n.tr("CI Runs")
    readonly property string widgetContext: summary

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 360
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 260
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(130, scrollArea.contentHeight)

    Translations {
        id: i18n

        pluginId: "hornero-forge-board"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-forge-board"
        instanceId: root.hostInstanceId
    }

    readonly property string repoSetting: String(pluginSettings.value("repositories", ""))
    readonly property int maxRepos: Math.max(1, Math.min(6, Number(pluginSettings.value("maxRepositories", 4)) || 4))
    readonly property int refreshMinutes: Math.max(2, Math.min(60, Number(pluginSettings.value("refreshMinutes", 5)) || 5))
    readonly property bool showPullRequests: pluginSettings.value("showPullRequests", true) !== false
    readonly property int maxPullRequests: Math.max(1, Math.min(5, Number(pluginSettings.value("maxPullRequests", 3)) || 3))

    readonly property string summary: {
        if (!poller.loaded || poller.rows.length === 0 || poller.missingGh || poller.authProblem)
            return "";
        const w = Store.worst(poller.rows.map(r => r.run.state));
        return w === "fail" ? i18n.tr("CI FAILING") : w === "running" ? i18n.tr("CI RUNNING") : w === "pass" ? i18n.tr("CI GREEN") : "";
    }

    ForgePoller {
        id: poller

        visible: false
        repoSetting: root.repoSetting
        maxRepos: root.maxRepos
        refreshMinutes: root.refreshMinutes
        showPullRequests: root.showPullRequests
        maxPullRequests: root.maxPullRequests
        active: root.visible && Theme.experience !== "gaming"
    }

    function tone(state) {
        return state === "pass" ? "phosphor" : state === "fail" ? "alert" : state === "running" ? "cue" : "neutral";
    }

    function label(state) {
        return state === "pass" ? i18n.tr("PASSING") : state === "fail" ? i18n.tr("FAILING") : state === "running" ? i18n.tr("RUNNING") : state === "none" ? i18n.tr("NO RUNS") : i18n.tr("UNKNOWN");
    }

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("CI Runs")

        Column {
            id: column

            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: poller.loaded && root.repoSetting.trim().length === 0
                width: parent.width
                kind: "empty"
                glyph: "code"
                message: i18n.tr("Add repositories as owner/name in Settings. Nothing is requested until you do.")
            }

            UiState {
                visible: poller.loaded && poller.missingGh && poller.rows.length > 0
                width: parent.width
                kind: "error"
                message: i18n.tr("GitHub CLI was not found. Install and sign in to GitHub CLI.")
            }

            UiState {
                visible: poller.loaded && !poller.missingGh && poller.authProblem
                width: parent.width
                kind: "error"
                message: i18n.tr("GitHub CLI is not signed in. Sign in to GitHub CLI to view repository status.")
            }

            UiState {
                visible: !poller.loaded
                width: parent.width
                kind: "loading"
                message: i18n.tr("Checking GitHub…")
            }

            Repeater {
                model: poller.missingGh || poller.authProblem ? [] : poller.rows

                delegate: Rectangle {
                    id: card

                    required property var modelData
                    readonly property var r: modelData

                    width: column.width
                    height: body.implicitHeight + Theme.padding.normal * 2
                    radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                    color: Theme.palette.sunken
                    border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
                    Accessible.name: i18n.tr("%1: %2").arg(r.repo).arg(root.label(r.run.state))

                    ColumnLayout {
                        id: body

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: Theme.padding.normal
                            rightMargin: Theme.padding.normal
                        }
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spacing.small

                            UiText {
                                Layout.fillWidth: true
                                role: "subtitle"
                                text: card.r.repo
                                elide: Text.ElideMiddle
                            }

                            UiChip {
                                text: root.label(card.r.run.state)
                                tone: root.tone(card.r.run.state)
                            }
                        }

                        UiText {
                            Layout.fillWidth: true
                            visible: !root.compactMode && card.r.run.title !== undefined && card.r.run.title.length > 0
                            role: "caption"
                            text: (card.r.run.branch && card.r.run.branch.length > 0 ? card.r.run.branch + " · " : "") + card.r.run.title
                            elide: Text.ElideRight
                            color: Theme.palette.inkMuted
                        }
                    }
                }
            }
        }
    }
}
