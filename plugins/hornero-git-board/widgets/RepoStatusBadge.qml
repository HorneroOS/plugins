pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "../GitBoardStore.js" as Store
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

    readonly property string widgetTitle: i18n.tr("Repo Status Badge")
    readonly property string widgetContext: poller.rows.length > 0 ? (attentionCount === 0 ? i18n.tr("ALL TIDY") : i18n.tr("%1 NEED YOU").arg(attentionCount)) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 260
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 130
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-git-board"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-git-board"
        instanceId: root.hostInstanceId
    }

    readonly property string repoSetting: String(pluginSettings.value("repositories", ""))
    readonly property int maxRepos: Math.max(1, Math.min(8, Number(pluginSettings.value("maxRepositories", 5)) || 5))
    readonly property int refreshSeconds: Math.max(10, Math.min(600, Number(pluginSettings.value("refreshSeconds", 30)) || 30))
    readonly property int attentionCount: {
        let count = 0;
        for (let i = 0; i < poller.rows.length; i++)
            if (Store.attentionRank(poller.rows[i]) < 4)
                count++;
        return count;
    }
    readonly property int cleanCount: Math.max(0, poller.rows.length - attentionCount)

    GitPoller {
        id: poller

        visible: false
        repoSetting: root.repoSetting
        maxRepos: root.maxRepos
        refreshSeconds: root.refreshSeconds
        showLastCommit: false
        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Repo Status Badge")

        UiState {
            visible: root.repoSetting.trim().length === 0
            width: parent.width
            kind: "empty"
            glyph: "code"
            message: i18n.tr("Add repository paths in Settings.")
        }

        UiState {
            visible: root.repoSetting.trim().length > 0 && poller.rows.length === 0 && poller.scanning
            width: parent.width
            kind: "loading"
            message: i18n.tr("Reading repositories…")
        }

        UiStack {
            visible: poller.rows.length > 0
            width: parent.width
            compact: root.compactMode

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("ATTENTION")
                value: String(root.attentionCount)
                tone: root.attentionCount > 0 ? "signal" : "phosphor"
            }

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("CLEAN")
                value: String(root.cleanCount)
            }
        }
    }
}
