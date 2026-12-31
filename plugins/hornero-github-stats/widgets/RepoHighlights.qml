pragma ComponentBehavior: Bound

import QtQuick
pragma ComponentBehavior: Bound

import QtQuick.Layouts
import Hornero.PluginKit
import ".." as Plugin

// Dev Pulse desktop widget (multi-instance): top repositories by commit
// contributions over shared GithubData / GithubStore, filterable per instance.
Item {
    id: root

    property string hostInstanceId: ""
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 320)
    readonly property int contentHeight: Math.max(110, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 240)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 250

    readonly property string orgFilter: String(pluginSettings.value("orgFilter", "") || "").trim()
    readonly property string repoFilter: String(pluginSettings.value("repoFilter", "") || "").trim()

    readonly property var filteredRepos: {
        const list = pulse.repoRecords || [];
        return list.filter(r => {
            const name = String((r && r.repo) || "");
            if (root.repoFilter.length > 0 && name !== root.repoFilter && !name.includes(root.repoFilter))
                return false;
            if (root.orgFilter.length > 0 && !name.startsWith(root.orgFilter + "/"))
                return false;
            return true;
        });
    }

    readonly property string widgetTitle: root.repoFilter.length > 0 ? root.repoFilter : i18n.tr("Repo Highlights")
    readonly property string widgetContext: root.filteredRepos.length > 0 ? i18n.formatNumber(root.filteredRepos.length) : ""

    implicitWidth: 320
    implicitHeight: 240

    Translations {
        id: i18n

        pluginId: "hornero-github-stats"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-github-stats"
        instanceId: root.hostInstanceId
    }

    Plugin.GithubData {
        id: pulse

        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: rootCol

        width: root.contentWidth
        height: root.contentHeight
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Repo Highlights")

        RowLayout {
            id: headerRow

            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                Layout.fillWidth: true
                role: "caption"
                elide: Text.ElideRight
                text: root.repoFilter.length > 0 ? root.repoFilter : (root.orgFilter.length > 0 ? root.orgFilter : i18n.tr("Top repositories"))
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
            visible: pulse.hasData && root.filteredRepos.length === 0
            width: parent.width
            kind: "empty"
            message: i18n.tr("No matching repositories in this window.")
        }

        UiScrollArea {
            visible: root.filteredRepos.length > 0
            width: parent.width
            height: Math.max(48, root.contentHeight - headerRow.height - rootCol.spacing)
            accessibleName: i18n.tr("Repo Highlights")

            Column {
                width: parent.width - 8
                spacing: Theme.spacing.small

                Repeater {
                    model: root.filteredRepos

                    delegate: UiDetailRow {
                        id: repoRow

                        required property var modelData

                        width: parent.width
                        label: String(repoRow.modelData.repo || "")
                        value: i18n.tr("%1 commits").arg(i18n.formatNumber(Number(repoRow.modelData.commits || 0)))
                    }
                }
            }
        }
    }
}
