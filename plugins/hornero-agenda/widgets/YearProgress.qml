pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import "../AgendaUtils.js" as AgendaUtils

Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""
    property string hostScreenName: ""

    readonly property string widgetTitle: i18n.tr("Year Progress")
    readonly property string widgetContext: i18n.formatDateTime(Time.date, "yyyy")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 320
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 220
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 240
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-agenda"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-agenda"
    }

    readonly property bool showIsoWeek: pluginSettings.value("showIsoWeek", true) !== false
    readonly property bool showDayOfYear: pluginSettings.value("showDayOfYear", true) !== false
    readonly property bool showYearProgress: pluginSettings.value("showYearProgress", true) !== false

    readonly property int localYear: Time.date.getFullYear()
    readonly property int localMonth: Time.date.getMonth()
    readonly property int localDay: Time.date.getDate()
    readonly property int doy: AgendaUtils.dayOfYearFields(localYear, localMonth, localDay)
    readonly property int diy: AgendaUtils.daysInYearFields(localYear)
    readonly property var iso: AgendaUtils.isoWeekFields(localYear, localMonth, localDay)

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Year Progress")

        UiStack {
            width: parent.width
            orientation: "horizontal"
            compact: root.compactMode

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: root.showIsoWeek
                size: "value"
                label: i18n.tr("Week")
                value: i18n.formatNumber(root.iso.week)
            }

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("Quarter")
                value: i18n.tr("Q%1").arg(i18n.formatNumber(AgendaUtils.quarterOf(root.localMonth)))
            }

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: root.showDayOfYear
                size: "value"
                label: i18n.tr("Year day")
                value: i18n.formatNumber(root.doy)
            }
        }

        UiDetailRow {
            visible: root.showIsoWeek && root.iso.weekYear !== root.localYear
            width: parent.width
            label: i18n.tr("ISO week-year")
            value: String(root.iso.weekYear)
        }

        UiDetailRow {
            visible: root.contentHeight >= 150
            width: parent.width
            label: i18n.tr("Days remaining in month")
            value: i18n.formatNumber(AgendaUtils.daysInMonth(root.localYear, root.localMonth) - root.localDay)
        }

        UiDetailRow {
            visible: root.contentHeight >= 175
            width: parent.width
            label: i18n.tr("Days remaining in year")
            value: i18n.formatNumber(root.diy - root.doy)
        }

        UiPartition {
            visible: root.showYearProgress
            width: parent.width
            total: root.diy
            used: root.doy
            usedLabel: i18n.tr("%1% of the year elapsed").arg(i18n.formatNumber(Math.round(100 * root.doy / root.diy)))
            Accessible.name: i18n.tr("Year progress")
        }
    }
}
