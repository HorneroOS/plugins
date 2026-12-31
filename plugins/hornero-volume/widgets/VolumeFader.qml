pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Volume desktop widget: output volume slider, mute toggle, and active
// sink label over the shared PluginKit Audio facade.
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
    readonly property int percent: Math.round(Audio.volume * 100)

    readonly property string widgetTitle: i18n.tr("Volume Fader")
    readonly property string widgetContext: Audio.hasSink ? (Audio.muted ? i18n.tr("Muted") : i18n.tr("%1%").arg(root.percent)) : ""

    implicitWidth: 300
    implicitHeight: Math.max(104, mainCol.implicitHeight)

    Subscription {
        domain: "audio"
    }

    Translations {
        id: i18n

        pluginId: "hornero-volume"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-volume"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Volume Fader")

        UiState {
            visible: !Audio.hasSink
            width: parent.width
            kind: "empty"
            message: i18n.tr("No output device is available, so volume cannot be adjusted.")
        }

        Column {
            visible: Audio.hasSink
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "body"
                    elide: Text.ElideMiddle
                    text: Audio.outputName.length > 0 ? Audio.outputName : i18n.tr("Output")
                }

                UiText {
                    visible: root.showPercentage || Audio.muted
                    role: "value"
                    color: Audio.muted ? Theme.palette.inkMuted : Theme.palette.ink
                    text: Audio.muted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(root.percent)
                }

                UiButton {
                    variant: Audio.muted ? "primary" : "quiet"
                    glyph: Audio.muted ? "volume-off" : "volume"
                    enabled: Audio.hasSink
                    tooltipText: Audio.muted ? i18n.tr("Unmute output") : i18n.tr("Mute output")
                    accessibleName: Audio.muted ? i18n.tr("Unmute output") : i18n.tr("Mute output")
                    onClicked: Audio.toggleMute()
                }
            }

            UiSlider {
                id: volSlider

                width: parent.width
                from: 0
                to: 1
                value: Audio.volume
                enabled: Audio.hasSink
                tooltipText: i18n.tr("Output volume")
                accessibleName: i18n.tr("Output volume")
                onMoved: {
                    const next = value;
                    Audio.setVolume(next);
                    volSlider.value = Qt.binding(() => Audio.volume);
                }
            }

            UiMeterRow {
                visible: !root.compactLayout
                width: parent.width
                label: i18n.tr("OUT")
                labelWidth: 36
                valueWidth: 64
                value: Audio.muted ? 0 : Math.max(0, Math.min(1, Audio.volume))
                valueText: Audio.muted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(root.percent)
                available: Audio.hasSink
                threshold: 1.01
            }
        }
    }
}
