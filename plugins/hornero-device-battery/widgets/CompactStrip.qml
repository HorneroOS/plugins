pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../DeviceBatteryStore.js" as Store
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
    property string hostScreenName: ""

    readonly property string widgetTitle: i18n.tr("Battery Strip")
    readonly property string widgetContext: lowCount > 0 ? i18n.tr("%1 LOW").arg(lowCount) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 340
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 120
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Translations {
        id: i18n

        pluginId: "hornero-device-battery"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-device-battery"
    }

    readonly property int lowPercent: Math.max(5, Math.min(50, Number(pluginSettings.value("lowPercent", 20)) || 20))
    readonly property bool includeInternal: pluginSettings.value("includeInternal", false) === true
    readonly property int refreshSeconds: Math.max(15, Math.min(600, Number(pluginSettings.value("refreshSeconds", 60)) || 60))
    readonly property string sortMode: String(pluginSettings.value("sortBy", "lowest"))

    readonly property var shownRows: Store.arrange(Store.pick(poller.all, includeInternal), sortMode)
    readonly property int lowCount: shownRows.filter(d => d.percent >= 0 && d.percent <= lowPercent && d.state !== "charging").length

    BatteryPoller {
        id: poller

        visible: false
        refreshSeconds: root.refreshSeconds
        active: root.visible && Theme.experience !== "gaming"
    }

    function tone(d) {
        if (d.percent < 0)
            return "neutral";
        if (d.state === "charging")
            return "cue";
        return d.percent <= lowPercent ? "alert" : "phosphor";
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Battery Strip")

        UiState {
            visible: poller.loaded && poller.failed
            width: parent.width
            kind: "error"
            message: i18n.tr("UPower did not answer.")
        }

        UiState {
            visible: !poller.loaded && Theme.experience === "gaming" && !poller.pendingRun
            width: parent.width
            kind: "empty"
            glyph: "device-gamepad"
            message: i18n.tr("Device battery checks paused in Gaming mode.")
        }

        UiState {
            visible: !poller.loaded && (Theme.experience !== "gaming" || poller.pendingRun)
            width: parent.width
            kind: "loading"
            message: i18n.tr("Asking UPower…")
        }

        UiState {
            visible: poller.loaded && !poller.failed && root.shownRows.length === 0
            width: parent.width
            kind: "empty"
            glyph: "plug-off"
            message: i18n.tr("No wireless battery devices found.")
        }

        Flow {
            visible: poller.loaded && !poller.failed && root.shownRows.length > 0
            width: parent.width
            spacing: root.compactMode ? Theme.spacing.small : Theme.spacing.smaller

            Repeater {
                model: root.shownRows

                delegate: UiChip {
                    required property var modelData
                    readonly property var d: modelData

                    glyph: Store.glyphFor(d)
                    text: (root.compactMode ? "" : i18n.tr(Store.label(d)) + " ") + (d.percent >= 0 ? d.percent + "%" : "—")
                    tone: root.tone(d)
                }
            }
        }
    }
}
