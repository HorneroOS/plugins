pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Microphone desktop widget: mute rocker, input level slider, and active
// source label over the shared PluginKit Audio facade. Never records audio.
Item {
    id: root

    property int hostAvailableWidth: 300
    property int hostAvailableHeight: 140
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 300)
    readonly property int contentHeight: Math.max(88, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 140)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 235

    readonly property bool showPercentage: pluginSettings.value("showPercentage", true) !== false
    readonly property int percent: Math.round(Audio.sourceVolume * 100)

    readonly property string widgetTitle: i18n.tr("Microphone")
    readonly property string widgetContext: Audio.hasSource ? (Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("%1%").arg(root.percent)) : ""

    implicitWidth: 300
    implicitHeight: Math.max(104, mainCol.implicitHeight)

    Subscription {
        domain: "audio"
    }

    Translations {
        id: i18n

        pluginId: "hornero-microphone"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-microphone"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Microphone")

        UiState {
            visible: !Audio.hasSource
            width: parent.width
            kind: "empty"
            message: i18n.tr("No input device is available, so the microphone cannot be muted or unmuted here.")
        }

        Column {
            visible: Audio.hasSource
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "body"
                    elide: Text.ElideMiddle
                    text: Audio.inputName.length > 0 ? Audio.inputName : i18n.tr("Input")
                }

                UiText {
                    visible: root.showPercentage || Audio.sourceMuted
                    role: "value"
                    color: Audio.sourceMuted ? Theme.palette.inkMuted : Theme.palette.ink
                    text: Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(root.percent)
                }

                UiToggle {
                    value: !Audio.sourceMuted
                    enabled: Audio.hasSource
                    text: root.compactLayout ? "" : (Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("Mic on"))
                    tooltipText: Audio.sourceMuted ? i18n.tr("Unmute microphone") : i18n.tr("Mute microphone")
                    accessibleName: i18n.tr("Toggle microphone mute")
                    onToggled: Audio.toggleSourceMute()
                }
            }

            UiSlider {
                id: sourceSlider

                width: parent.width
                from: 0
                to: 1
                value: Audio.sourceVolume
                enabled: Audio.hasSource && !Audio.sourceMuted
                tooltipText: Audio.sourceMuted ? i18n.tr("Unmute microphone to adjust input volume") : i18n.tr("Input volume")
                accessibleName: i18n.tr("Input volume")
                onMoved: {
                    const next = value;
                    Audio.setSourceVolume(next);
                    sourceSlider.value = Qt.binding(() => Audio.sourceVolume);
                }
            }

            UiMeterRow {
                visible: !root.compactLayout
                width: parent.width
                label: i18n.tr("IN")
                labelWidth: 36
                valueWidth: 64
                value: Audio.sourceMuted ? 0 : Math.max(0, Math.min(1, Audio.sourceVolume))
                valueText: Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(root.percent)
                available: Audio.hasSource
                threshold: 1.01
            }
        }
    }
}
