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

    readonly property string widgetTitle: i18n.tr("Repository Board")
    readonly property string widgetContext: summary

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 380
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 320
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 260
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(150, scrollArea.contentHeight)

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
    readonly property bool showLastCommit: pluginSettings.value("showLastCommit", true) !== false
    readonly property string sortMode: String(pluginSettings.value("sortBy", "attention"))
    readonly property bool showClean: pluginSettings.value("showCleanDetails", true) !== false

    readonly property var shownRows: Store.sortRows(poller.rows, sortMode)

    readonly property string summary: {
        if (poller.rows.length === 0)
            return "";
        let attention = 0;
        for (let i = 0; i < poller.rows.length; i++)
            if (Store.attentionRank(poller.rows[i]) < 4)
                attention++;
        return attention === 0 ? i18n.tr("ALL TIDY") : i18n.tr("%1 NEED YOU").arg(attention);
    }

    GitPoller {
        id: poller

        visible: false
        repoSetting: root.repoSetting
        maxRepos: root.maxRepos
        refreshSeconds: root.refreshSeconds
        showLastCommit: root.showLastCommit
        active: root.visible && Theme.experience !== "gaming"
    }

    function chipTone(r) {
        return r.error ? "alert" : r.conflicted > 0 ? "alert" : Store.dirtyCount(r) > 0 ? "signal" : (r.ahead > 0 || r.behind > 0) ? "cue" : "phosphor";
    }

    function chipText(r) {
        if (r.error)
            return i18n.tr("UNREADABLE");
        if (r.conflicted > 0)
            return i18n.tr("CONFLICT");
        if (Store.dirtyCount(r) > 0)
            return i18n.tr("DIRTY");
        if (r.behind > 0)
            return i18n.tr("BEHIND");
        if (r.ahead > 0)
            return i18n.tr("AHEAD");
        return i18n.tr("CLEAN");
    }

    function detail(r) {
        const bits = [];
        if (r.staged > 0)
            bits.push(i18n.tr("%1 staged").arg(r.staged));
        if (r.modified > 0)
            bits.push(i18n.tr("%1 changed").arg(r.modified));
        if (r.untracked > 0)
            bits.push(i18n.tr("%1 new").arg(r.untracked));
        if (r.conflicted > 0)
            bits.push(i18n.tr("%1 conflicted").arg(r.conflicted));
        return bits.join(" · ");
    }

    function branchLine(r) {
        let s = r.branch === "(detached)" ? i18n.tr("detached HEAD") : r.branch;
        if (r.hasAb && (r.ahead > 0 || r.behind > 0))
            s += "  ↑" + r.ahead + " ↓" + r.behind;
        else if (r.upstream.length === 0 && r.branch !== "(detached)")
            s += "  " + i18n.tr("(no upstream)");
        return s;
    }

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("Repository Board")

        Column {
            id: column

            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: root.repoSetting.trim().length === 0
                width: parent.width
                kind: "empty"
                glyph: "code"
                message: i18n.tr("Add absolute repository paths in Settings, separated by semicolons. Nothing is scanned until you do.")
            }

            UiState {
                visible: root.repoSetting.trim().length > 0 && poller.rows.length === 0 && poller.scanning
                width: parent.width
                kind: "loading"
                message: i18n.tr("Reading repositories…")
            }

            UiState {
                visible: root.repoSetting.trim().length > 0 && Store.splitRepos(root.repoSetting, 8).length === 0
                width: parent.width
                kind: "error"
                message: i18n.tr("No usable path: use absolute paths such as /home/you/code/project.")
            }

            Repeater {
                model: root.shownRows

                delegate: Item {
                    id: card

                    required property var modelData
                    readonly property var repo: modelData
                    readonly property string detailText: root.detail(repo)

                    width: column.width
                    height: body.implicitHeight + Theme.padding.normal * 2
                    Accessible.name: repo.error ? i18n.tr("%1: unreadable").arg(repo.name) : i18n.tr("%1 on %2, %3").arg(repo.name).arg(repo.branch).arg(root.chipText(repo))

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
                    }

                    Rectangle {
                        width: 2
                        radius: width / 2
                        anchors {
                            left: parent.left
                            top: parent.top
                            bottom: parent.bottom
                            margins: 6
                        }
                        color: card.repo.error || card.repo.conflicted > 0 ? Theme.palette.alert : Store.dirtyCount(card.repo) > 0 ? Theme.palette.signal : (card.repo.ahead > 0 || card.repo.behind > 0) ? Theme.palette.cue : Theme.palette.phosphor
                        opacity: 0.85
                    }

                    ColumnLayout {
                        id: body

                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            leftMargin: Theme.padding.normal + 6
                            rightMargin: Theme.padding.normal
                            topMargin: Theme.padding.normal
                        }
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spacing.small

                            UiText {
                                Layout.fillWidth: true
                                role: "subtitle"
                                text: card.repo.name
                                elide: Text.ElideRight
                            }

                            UiChip {
                                text: root.chipText(card.repo)
                                tone: root.chipTone(card.repo)
                            }
                        }

                        UiText {
                            Layout.fillWidth: true
                            visible: !card.repo.error
                            role: "value"
                            text: root.branchLine(card.repo)
                            elide: Text.ElideRight
                            color: Theme.palette.inkMuted
                        }

                        UiText {
                            Layout.fillWidth: true
                            visible: card.repo.error
                            role: "caption"
                            text: i18n.tr("git could not read %1 (missing, not a repository, or not trusted by git).").arg(card.repo.path)
                            wrapMode: Text.WordWrap
                        }

                        UiText {
                            Layout.fillWidth: true
                            visible: !card.repo.error && card.detailText.length > 0
                            role: "caption"
                            text: card.detailText
                            elide: Text.ElideRight
                        }

                        UiText {
                            Layout.fillWidth: true
                            visible: !card.repo.error && root.showLastCommit && !root.compactMode && card.repo.commit.length > 0 && (root.showClean || card.detailText.length > 0)
                            role: "caption"
                            text: card.repo.commit + (card.repo.when.length > 0 ? " · " + card.repo.when : "")
                            elide: Text.ElideRight
                            color: Theme.palette.inkMuted
                        }
                    }
                }
            }
        }
    }
}
