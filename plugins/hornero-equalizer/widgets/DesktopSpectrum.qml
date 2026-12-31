import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Equalizer Desktop Spectrum widget: resizable UiSegmentMeter
// spectrum bars reacting to the shared PipeWire/Cava spectrum stream.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 340
    property int hostAvailableHeight: 160
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Spectrum")
    readonly property string widgetContext: root.analysing ? i18n.tr("%1 bands").arg(root.levels.length) : ""

    readonly property bool peakHold: pluginSettings.value("peakHold", true) !== false
    readonly property string analyseWhen: String(pluginSettings.value("analyseWhen", "playing"))
    readonly property bool analysing: Audio.hasSink && (root.analyseWhen === "always" || (Media.hasPlayer && Media.isPlaying))
    readonly property int wantBands: Math.max(8, Math.min(24, Math.floor((root.hostAvailableWidth - 16) / 14)))
    readonly property var raw: root.analysing ? root.sanitize(Audio.spectrum) : []
    readonly property var levels: root.regroup(root.raw, root.wantBands)
    readonly property int segmentCount: Math.max(6, Math.min(20, Math.floor((root.hostAvailableHeight - 44) / 6)))
    readonly property real peakDecay: 0.03
    property var peaks: []

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(96, hostAvailableHeight)

    Subscription {
        domain: "audio"
    }

    Subscription {
        domain: "media"
    }

    Subscription {
        domain: "spectrum"
        enabled: root.analysing && root.visible
    }

    Translations {
        id: i18n

        pluginId: "hornero-equalizer"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-equalizer"
    }

    function sanitize(spectrum: var): var {
        const out = [];
        if (!spectrum || spectrum.length === undefined)
            return out;
        const n = Math.min(24, spectrum.length);
        for (let i = 0; i < n; i++)
            out.push(Math.max(0, Math.min(1, Number(spectrum[i]) || 0)));
        return out;
    }

    function regroup(source: var, want: int): var {
        const target = Math.min(want, source.length);
        if (target <= 0 || target >= source.length)
            return source;
        const out = [];
        for (let b = 0; b < target; b++) {
            const from = Math.floor(b * source.length / target);
            const to = Math.max(from + 1, Math.floor((b + 1) * source.length / target));
            let sum = 0;
            for (let i = from; i < to; i++)
                sum += source[i];
            out.push(sum / (to - from));
        }
        return out;
    }

    onLevelsChanged: {
        if (!root.analysing || !root.visible || root.levels.length === 0) {
            root.peaks = [];
            return;
        }
        const next = [];
        for (let i = 0; i < root.levels.length; i++) {
            const held = i < root.peaks.length ? root.peaks[i] : 0;
            next.push(Math.max(root.levels[i], held - root.peakDecay));
        }
        root.peaks = next;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        UiState {
            visible: !Audio.hasSink
            Layout.fillWidth: true
            Layout.fillHeight: true
            kind: "empty"
            message: i18n.tr("No output device is available, so there is nothing to analyse.")
        }

        UiState {
            visible: Audio.hasSink && !root.analysing
            Layout.fillWidth: true
            Layout.fillHeight: true
            kind: "empty"
            message: i18n.tr("Nothing is playing. Start a player, or set the extension to analyse always.")
        }

        UiWell {
            visible: root.analysing
            Layout.fillWidth: true
            Layout.fillHeight: true
            padding: Theme.padding.small

            Row {
                anchors.centerIn: parent
                spacing: Theme.spacing.small

                Repeater {
                    model: root.levels

                    delegate: UiSegmentMeter {
                        required property real modelData
                        required property int index

                        orientation: "vertical"
                        vu: true
                        count: root.segmentCount
                        segmentThickness: Math.max(2, Math.floor((root.hostAvailableHeight - 52) / root.segmentCount) - 2)
                        segmentLength: Math.max(4, Math.floor((root.hostAvailableWidth - 24) / Math.max(1, root.levels.length)) - Theme.spacing.small)
                        value: modelData
                        peak: root.peakHold && index < root.peaks.length ? root.peaks[index] : -1
                        threshold: 1.01
                        accessibleName: i18n.tr("Spectrum band")
                    }
                }
            }
        }

        UiText {
            visible: root.analysing && !root.hostCompact
            Layout.fillWidth: true
            role: "caption"
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            text: Audio.outputName.length > 0 ? Audio.outputName : i18n.tr("Spectrum of the output")
        }
    }
}
