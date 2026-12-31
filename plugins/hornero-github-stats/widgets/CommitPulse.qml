import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import ".." as Plugin

// Dev Pulse desktop widget: compact GitHub contributions, merged PRs,
// and failing checks summary over shared GithubData / GithubStore.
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
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 250

    readonly property string widgetTitle: i18n.tr("Commit Pulse")
    readonly property string widgetContext: pulse.account.length > 0 ? i18n.tr("GH · %1").arg(pulse.account) : ""

    implicitWidth: 300
    implicitHeight: Math.max(120, mainCol.implicitHeight)

    Translations {
        id: i18n

        pluginId: "hornero-github-stats"
    }

    Plugin.GithubData {
        id: pulse

        active: root.visible && Theme.experience !== "gaming"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Commit Pulse")

        RowLayout {
            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                Layout.fillWidth: true
                role: "caption"
                elide: Text.ElideRight
                text: pulse.account.length > 0 ? i18n.tr("Signed in as %1").arg(pulse.account) : i18n.tr("Dev Pulse")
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

        GridLayout {
            visible: pulse.hasData
            width: parent.width
            columns: root.compactLayout ? 1 : 3
            columnSpacing: Theme.spacing.small
            rowSpacing: Theme.spacing.small

            UiMetric {
                Layout.fillWidth: true
                size: "value"
                label: i18n.tr("Contributions")
                available: pulse.calendar !== null
                value: pulse.calendar ? i18n.formatNumber(Number(pulse.calendar.totalContributions || 0)) : ""
            }

            UiMetric {
                Layout.fillWidth: true
                size: "value"
                label: i18n.tr("PRs merged")
                available: pulse.totals !== null && pulse.totals.prsMerged !== undefined
                value: pulse.totals && pulse.totals.prsMerged !== undefined ? i18n.formatNumber(Number(pulse.totals.prsMerged || 0)) : ""
            }

            UiMetric {
                Layout.fillWidth: true
                size: "value"
                label: i18n.tr("Failing checks")
                tone: pulse.failingItems.length > 0 ? "alert" : ""
                value: i18n.formatNumber(pulse.failingItems.length)
            }
        }

        UiDetailRow {
            visible: pulse.hasData && !root.compactLayout && pulse.calendar !== null
            width: parent.width
            label: i18n.tr("Current streak")
            value: pulse.calendar ? i18n.formatNumber(Number(pulse.calendar.currentStreakDays || 0)) + i18n.tr("d") : ""
        }
    }
}
