pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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

    readonly property string widgetTitle: i18n.tr("Device Batteries")
    readonly property string widgetContext: lowCount > 0 ? i18n.tr("%1 LOW").arg(lowCount) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 360
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 280
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(130, scrollArea.contentHeight)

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
    readonly property bool showModel: pluginSettings.value("showModel", true) !== false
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

    function stateText(d) {
        if (d.state === "charging")
            return i18n.tr("CHARGING");
        if (d.state === "fully-charged")
            return i18n.tr("FULL");
        if (d.percent >= 0 && d.percent <= lowPercent)
            return i18n.tr("LOW");
        if (d.state === "discharging")
            return i18n.tr("IN USE");
        return d.state.length > 0 ? d.state.toUpperCase() : i18n.tr("UNKNOWN");
    }

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("Device Batteries")

        Column {
            id: column

            width: scrollArea.width
            spacing: root.itemSpacing

            UiState {
                visible: poller.loaded && poller.failed
                width: parent.width
                kind: "error"
                message: i18n.tr("UPower did not answer (is upower installed and its service running?).")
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
                message: i18n.tr("No wireless devices report a battery. Pair a controller, mouse or headset and it will appear here.")
            }

            Repeater {
                model: poller.failed ? [] : root.shownRows

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    readonly property var d: modelData

                    width: column.width
                    height: body.implicitHeight + Theme.padding.normal * 2
                    radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                    color: Theme.palette.sunken
                    border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                    border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
                    Accessible.name: d.percent >= 0 ? i18n.tr("%1 at %2 percent, %3").arg(i18n.tr(Store.label(d))).arg(d.percent).arg(root.stateText(d)) : i18n.tr("%1, %2").arg(i18n.tr(Store.label(d))).arg(root.stateText(d))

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

                            UiIcon {
                                name: Store.glyphFor(row.d)
                                color: Theme.palette.inkMuted
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                UiText {
                                    Layout.fillWidth: true
                                    role: "subtitle"
                                    text: i18n.tr(Store.label(row.d))
                                    elide: Text.ElideRight
                                }

                                UiText {
                                    visible: root.showModel && !root.compactMode && row.d.model.length > 0
                                    Layout.fillWidth: true
                                    role: "caption"
                                    text: row.d.model
                                    elide: Text.ElideRight
                                    color: Theme.palette.inkMuted
                                }
                            }

                            UiChip {
                                text: root.stateText(row.d)
                                tone: root.tone(row.d)
                            }
                        }

                        UiMeterRow {
                            visible: row.d.percent >= 0
                            Layout.fillWidth: true
                            label: ""
                            labelWidth: 0
                            value: row.d.percent / 100
                            valueText: row.d.percent + " %"
                            threshold: 1.01
                            count: root.compactMode ? 12 : 20
                        }
                    }
                }
            }
        }
    }
}
