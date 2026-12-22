import QtQuick
import Hornero.PluginKit

// Volume 2.0 dashboard surface: the card form of the bar popover —
// output state, slider and step/mute controls over the shared
// PluginKit Audio facade, with an explicit no-output-device state.
// Controls call Audio only from user handlers.
Item {
    id: root

    // Host context (opt-in): defaults keep a roomy dashboard card.
    property string hostOrientation: "horizontal"
    property string hostEdge: "none"
    property string hostSurface: "dashboard"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    readonly property bool showPercentage: pluginSettings.value("showPercentage", true) !== false
    readonly property int percent: Math.round(Audio.volume * 100)

    implicitWidth: hostAvailableWidth > 0 ? Math.min(360, hostAvailableWidth) : 320
    implicitHeight: card.implicitHeight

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

    UiCard {
        id: card

        anchors.fill: parent
        title: i18n.tr("Volume")
        channel: 11
        Accessible.name: i18n.tr("Volume")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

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

                UiStack {
                    orientation: root.hostOrientation
                    compact: root.hostCompact

                    UiMetric {
                        size: "value"
                        label: i18n.tr("Output")
                        value: Audio.muted ? i18n.tr("Muted") : root.showPercentage ? i18n.tr("%1%").arg(root.percent) : i18n.tr("Sound on")
                    }

                    UiChip {
                        text: Audio.muted ? i18n.tr("Muted") : i18n.tr("Sound on")
                        tone: Audio.muted ? "neutral" : "phosphor"
                    }
                }

                UiMeterRow {
                    width: parent.width
                    label: i18n.tr("OUT")
                    value: Audio.muted ? 0 : Math.max(0, Math.min(1, Audio.volume))
                    valueText: Audio.muted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(root.percent)
                    available: Audio.hasSink
                    valueWidth: 72
                    threshold: 1.01
                }

                UiSlider {
                    width: parent.width
                    from: 0
                    to: 1
                    value: Audio.volume
                    enabled: Audio.hasSink
                    tooltipText: i18n.tr("Output volume")
                    accessibleName: i18n.tr("Output volume")
                    onMoved: Audio.setVolume(value)
                }

                UiStack {
                    orientation: root.hostOrientation
                    compact: root.hostCompact

                    UiButton {
                        variant: "quiet"
                        glyph: "minus"
                        enabled: Audio.hasSink
                        tooltipText: i18n.tr("Decrease volume")
                        accessibleName: i18n.tr("Decrease volume")
                        onClicked: Audio.decrementVolume()
                    }

                    UiButton {
                        variant: "quiet"
                        glyph: Audio.muted ? "volume-off" : "volume"
                        text: Audio.muted ? i18n.tr("Unmute") : i18n.tr("Mute")
                        enabled: Audio.hasSink
                        tooltipText: Audio.muted ? i18n.tr("Unmute output") : i18n.tr("Mute output")
                        accessibleName: Audio.muted ? i18n.tr("Unmute output") : i18n.tr("Mute output")
                        onClicked: Audio.toggleMute()
                    }

                    UiButton {
                        variant: "quiet"
                        glyph: "plus"
                        enabled: Audio.hasSink
                        tooltipText: i18n.tr("Increase volume")
                        accessibleName: i18n.tr("Increase volume")
                        onClicked: Audio.incrementVolume()
                    }
                }

                Column {
                    visible: Audio.sinks && Audio.sinks.length > 0
                    width: parent.width
                    spacing: 2

                    UiText {
                        role: "eyebrow"
                        text: i18n.tr("OUTPUT DEVICE")
                    }

                    Repeater {
                        model: Audio.sinks || []

                        delegate: UiActionRow {
                            required property var modelData

                            width: parent.width
                            glyph: "device-speaker"
                            text: modelData.name || i18n.tr("Output device")
                            selected: modelData.id === Audio.defaultSinkId
                            tooltipText: i18n.tr("Switch output to %1").arg(modelData.name || i18n.tr("Output device"))
                            accessibleName: i18n.tr("Select output device %1").arg(modelData.name || i18n.tr("Output device"))
                            onClicked: Audio.setOutputDevice(modelData.id)
                        }
                    }
                }
            }
        }
    }
}
