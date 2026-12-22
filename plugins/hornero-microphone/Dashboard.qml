import QtQuick
import Hornero.PluginKit

// Microphone 3.1 dashboard surface: the card form of the bar
// popover — input state, input volume slider, mute, and 1-click
// input device switching over the shared PluginKit Audio facade,
// with an explicit no-input-device state. Never records audio.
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
    readonly property int percent: Math.round(Audio.sourceVolume * 100)

    implicitWidth: hostAvailableWidth > 0 ? Math.min(360, hostAvailableWidth) : 320
    implicitHeight: card.implicitHeight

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

    UiCard {
        id: card

        anchors.fill: parent
        title: i18n.tr("Microphone")
        channel: 12
        Accessible.name: i18n.tr("Microphone")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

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

                UiStack {
                    orientation: root.hostOrientation
                    compact: root.hostCompact

                    UiMetric {
                        size: "value"
                        label: i18n.tr("Input")
                        value: Audio.sourceMuted ? i18n.tr("Muted") : root.showPercentage ? i18n.tr("%1%").arg(root.percent) : i18n.tr("Mic on")
                    }

                    UiChip {
                        text: Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("Mic on")
                        tone: Audio.sourceMuted ? "neutral" : "phosphor"
                    }
                }

                UiMeterRow {
                    width: parent.width
                    label: i18n.tr("IN")
                    value: Audio.sourceMuted ? 0 : Math.max(0, Math.min(1, Audio.sourceVolume))
                    valueText: Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("%1 %").arg(root.percent)
                    available: Audio.hasSource
                    valueWidth: 72
                    threshold: 1.01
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

                UiButton {
                    variant: "quiet"
                    glyph: Audio.sourceMuted ? "microphone-off" : "microphone"
                    text: Audio.sourceMuted ? i18n.tr("Unmute") : i18n.tr("Mute")
                    enabled: Audio.hasSource
                    tooltipText: Audio.sourceMuted ? i18n.tr("Unmute microphone") : i18n.tr("Mute microphone")
                    accessibleName: Audio.sourceMuted ? i18n.tr("Unmute microphone") : i18n.tr("Mute microphone")
                    onClicked: Audio.toggleSourceMute()
                }

                Column {
                    visible: Audio.sources && Audio.sources.length > 0
                    width: parent.width
                    spacing: 2

                    UiText {
                        role: "eyebrow"
                        text: i18n.tr("INPUT DEVICE")
                    }

                    Repeater {
                        model: Audio.sources || []

                        delegate: UiActionRow {
                            required property var modelData

                            width: parent.width
                            glyph: "microphone"
                            text: modelData.name || i18n.tr("Input device")
                            selected: modelData.id === Audio.defaultSourceId
                            tooltipText: i18n.tr("Switch input to %1").arg(modelData.name || i18n.tr("Input device"))
                            accessibleName: i18n.tr("Select input device %1").arg(modelData.name || i18n.tr("Input device"))
                            onClicked: Audio.setInputDevice(modelData.id)
                        }
                    }
                }

                UiText {
                    width: parent.width
                    role: "caption"
                    text: i18n.tr("This widget only shows muted and volume state. It never records audio.")
                }
            }
        }
    }
}
