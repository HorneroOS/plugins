pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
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

    readonly property string widgetTitle: i18n.tr("Pull Requests")
    readonly property string widgetContext: totalPrs > 0 ? i18n.tr("%1 OPEN").arg(totalPrs) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 380
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 280
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(140, scrollArea.contentHeight)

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

    readonly property var prRows: {
        if (!poller.loaded || poller.missingGh || poller.authProblem || !root.showPullRequests)
            return [];
        const out = [];
        for (let i = 0; i < poller.rows.length; i++) {
            const r = poller.rows[i];
            const prs = Array.isArray(r.prs) ? r.prs : [];
            for (let j = 0; j < prs.length; j++)
                out.push({ repo: r.repo, pr: prs[j] });
        }
        return out;
    }
    readonly property int totalPrs: prRows.length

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
        accessibleName: i18n.tr("Pull Requests")

        Column {
            id: column

            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: poller.loaded && root.repoSetting.trim().length === 0
                width: parent.width
                kind: "empty"
                glyph: "hierarchy-2"
                message: i18n.tr("Add repositories as owner/name in Settings. Nothing is requested until you do.")
            }

            UiState {
                visible: !root.showPullRequests
                width: parent.width
                kind: "empty"
                glyph: "hierarchy-2"
                message: i18n.tr("Pull requests are disabled in Settings.")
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

            UiState {
                visible: poller.loaded && root.showPullRequests && root.repoSetting.trim().length > 0 && !poller.missingGh && !poller.authProblem && root.prRows.length === 0
                width: parent.width
                kind: "empty"
                glyph: "hierarchy-2"
                message: i18n.tr("No open pull requests authored by you.")
            }

            Repeater {
                model: root.prRows

                delegate: Rectangle {
                    id: card

                    required property var modelData
                    readonly property string repo: modelData.repo
                    readonly property var pr: modelData.pr

                    width: column.width
                    height: body.implicitHeight + Theme.padding.normal * 2
                    radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                    color: Theme.palette.sunken
                    border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
                    Accessible.name: i18n.tr("%1: %2").arg(repo).arg(pr.title)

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
                                role: "value"
                                text: "#" + card.pr.number
                                color: Theme.palette.inkMuted
                            }

                            UiText {
                                Layout.fillWidth: true
                                role: "body"
                                text: card.pr.title
                                elide: Text.ElideRight
                            }

                            UiChip {
                                text: card.pr.draft ? i18n.tr("DRAFT") : card.pr.review === "APPROVED" ? i18n.tr("APPROVED") : card.pr.review === "CHANGES_REQUESTED" ? i18n.tr("CHANGES") : root.label(card.pr.checks)
                                tone: card.pr.draft ? "neutral" : card.pr.review === "CHANGES_REQUESTED" ? "alert" : root.tone(card.pr.checks)
                            }
                        }

                        UiText {
                            visible: !root.compactMode
                            Layout.fillWidth: true
                            role: "caption"
                            text: card.repo
                            elide: Text.ElideMiddle
                            color: Theme.palette.inkMuted
                        }
                    }
                }
            }
        }
    }
}
