pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../AudioUtils.js" as AudioUtils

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

    readonly property string widgetTitle: i18n.tr("Spectrum Analyzer")
    readonly property string widgetContext: Audio.hasSink ? i18n.tr("%1 BANDS").arg(root.bands.length) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 380
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 170
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 240

    implicitWidth: contentWidth
    implicitHeight: root.showSpectrum ? well.height : disabledState.implicitHeight

    Subscription {
        domain: "audio"
    }

    Subscription {
        domain: "spectrum"
        enabled: root.showSpectrum
    }

    Translations {
        id: i18n

        pluginId: "hornero-audio-deck"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-audio-deck"
    }

    readonly property bool showSpectrum: pluginSettings.value("showSpectrum", true) !== false
    readonly property int bandCount: AudioUtils.clampBandCount(pluginSettings.value("bandCount", 24))
    readonly property var bands: AudioUtils.computeBands(Audio.spectrum, root.bandCount)
    readonly property int stripGap: root.compactMode ? 2 : Theme.spacing.small
    readonly property int innerWidth: Math.max(80, root.contentWidth - Theme.padding.larger * 2)
    readonly property int bandWidth: bands.length > 0 ? Math.max(4, Math.min(18, Math.floor((innerWidth - (bands.length - 1) * stripGap) / bands.length))) : 12
    readonly property int segmentCount: Math.max(6, Math.min(18, Math.floor((root.contentHeight - spectrumLabel.implicitHeight - Theme.padding.larger * 2 - Theme.spacing.small) / 5)))

    UiState {
        id: disabledState

        visible: !root.showSpectrum
        width: root.contentWidth
        kind: "empty"
        glyph: "wave-sine"
        message: i18n.tr("Spectrum visualizer is disabled in Settings.")
    }

    Rectangle {
        id: well

        visible: root.showSpectrum
        width: root.contentWidth
        height: Math.max(90, Math.max(root.contentHeight, spectrumRow.implicitHeight + spectrumLabel.implicitHeight + Theme.padding.larger * 2 + Theme.spacing.small))
        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
        color: Theme.palette.sunken
        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
        border.color: Theme.personalityMeta ? Theme.personalityMeta.borderColor : Theme.palette.rule
        Accessible.name: i18n.tr("Spectrum Analyzer")

        UiText {
            id: spectrumLabel

            x: Theme.padding.larger
            y: Theme.padding.normal
            role: "eyebrow"
            text: Audio.hasSink ? i18n.tr("SPECTRUM · %1 BANDS").arg(root.bands.length) : i18n.tr("SPECTRUM")
        }

        UiText {
            visible: !Audio.hasSink
            anchors.centerIn: parent
            role: "caption"
            text: i18n.tr("No output device is available.")
        }

        Row {
            id: spectrumRow

            visible: Audio.hasSink
            x: Theme.padding.larger
            anchors.top: spectrumLabel.bottom
            anchors.topMargin: Theme.spacing.small
            spacing: root.stripGap

            Repeater {
                model: root.bands

                delegate: UiSegmentMeter {
                    required property real modelData

                    orientation: "vertical"
                    vu: true
                    count: root.segmentCount
                    segmentThickness: 4
                    segmentLength: root.bandWidth
                    value: modelData
                    threshold: 1.01
                    accessibleName: i18n.tr("Spectrum band")
                }
            }
        }
    }
}
