import QtQuick
import Hornero.PluginKit

// Microphone 2.0 bar surface (primary): a compact indicator over
// the shared PluginKit Audio facade (source state, event-pushed).
// The host-owned popover shows the input level and the one safe
// control the facade offers for sources, mute. Privacy: displays
// only muted/volume state; it never records, captures or
// transmits audio, and no PipeWire object is touched here.
Item {
    id: root

    // Host context (opt-in): defaults match the 1.x roomy
    // horizontal bar layout when no host values are injected.
    property string hostOrientation: "horizontal"
    property string hostEdge: "top"
    property string hostSurface: "bar"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    readonly property bool showPercentage: pluginSettings.value("showPercentage", true) !== false
    readonly property bool showWhenNoSource: pluginSettings.value("showWhenNoSource", true) !== false
    readonly property bool shown: Audio.hasSource || showWhenNoSource
    readonly property int percent: Math.round(Audio.sourceVolume * 100)
    readonly property string statusText: !Audio.hasSource ? i18n.tr("No input device") : Audio.sourceMuted ? (showPercentage ? i18n.tr("Mic muted %1%").arg(percent) : i18n.tr("Mic muted")) : (showPercentage ? i18n.tr("Mic %1%").arg(percent) : i18n.tr("Mic on"))

    implicitWidth: shown ? stack.implicitWidth : 0
    implicitHeight: shown ? stack.implicitHeight : 0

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

    UiStack {
        id: stack

        visible: root.shown
        orientation: root.hostOrientation
        compact: root.hostCompact

        UiButton {
            id: indicator

            variant: "quiet"
            glyph: !Audio.hasSource ? "microphone-off" : Audio.sourceMuted ? "microphone-off" : "microphone"
            tooltipText: root.statusText
            accessibleName: i18n.tr("Microphone details")
            onClicked: popover.toggle()
        }

        UiText {
            // No device: the muted glyph and its tooltip say it; a sentence
            // does not belong in a 25 px bar.
            visible: !root.hostCompact && root.hostOrientation !== "vertical" && Audio.hasSource
            role: "body"
            text: root.statusText
        }
    }

    UiPopover {
        id: popover

        target: indicator
        accessibleName: i18n.tr("Microphone details")

        Column {
            width: 300
            spacing: Theme.spacing.small

            UiText {
                role: "title"
                text: i18n.tr("Microphone")
            }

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
                    orientation: "horizontal"

                    UiMetric {
                        size: "value"
                        label: i18n.tr("Input")
                        value: Audio.sourceMuted ? i18n.tr("Muted") : i18n.tr("%1%").arg(root.percent)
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
