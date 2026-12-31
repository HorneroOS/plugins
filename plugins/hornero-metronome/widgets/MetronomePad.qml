import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Metronome desktop pad: BPM readout, visual beat pulse, Start/Stop,
// -/+ BPM buttons, BPM slider, and Tap Tempo.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 260
    property int hostAvailableHeight: 210
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Metronome")
    readonly property string widgetContext: root.running ? i18n.tr("Beat %1/%2").arg(i18n.formatNumber(Math.max(1, root.beatInBar))).arg(i18n.formatNumber(root.beatsPerBar)) : i18n.tr("%1 BPM").arg(i18n.formatNumber(root.bpm))

    property int bpm: 96
    property int beatsPerBar: 4
    property bool accentFirstBeat: false
    property bool running: false
    property bool beatOn: false
    property bool accentBeat: false
    property real nextBeatMs: 0
    property int beatCount: 0
    property var tapTimes: []
    property bool _writingSettings: false

    readonly property int beatInBar: root.beatCount > 0 ? ((root.beatCount - 1) % Math.max(1, root.beatsPerBar)) + 1 : 0
    readonly property real beatIntervalMs: 60000 / Math.max(1, root.bpm)

    implicitWidth: Math.max(170, hostAvailableWidth)
    implicitHeight: Math.max(140, hostAvailableHeight)

    Settings {
        id: pluginSettings

        pluginId: "hornero-metronome"
    }

    Translations {
        id: i18n

        pluginId: "hornero-metronome"
    }

    function clampBpm(value) {
        const n = Math.round(Number(value));
        return isFinite(n) ? Math.max(40, Math.min(208, n)) : 96;
    }

    function clampBeats(value) {
        const n = Math.round(Number(value));
        return isFinite(n) ? Math.max(1, Math.min(12, n)) : 4;
    }

    function setBpm(value) {
        root.bpm = root.clampBpm(value);
        root._writingSettings = true;
        try {
            pluginSettings.setValue("bpm", root.bpm);
        } finally {
            root._writingSettings = false;
        }
        if (root.running)
            root.nextBeatMs = Date.now() + root.beatIntervalMs;
    }

    function tapTempo() {
        const now = Date.now();
        let next = root.tapTimes.filter(t => now - t <= 2500);
        next.push(now);
        if (next.length > 6)
            next = next.slice(next.length - 6);
        root.tapTimes = next;
        if (next.length >= 2) {
            let sum = 0;
            for (let i = 1; i < next.length; i++)
                sum += next[i] - next[i - 1];
            const avg = sum / (next.length - 1);
            if (avg > 0)
                root.setBpm(Math.round(60000 / avg));
        }
    }

    function toggleRunning() {
        root.running = !root.running;
        if (root.running) {
            root.beatCount = 0;
            root.nextBeatMs = Date.now() + root.beatIntervalMs;
        } else {
            root.beatOn = false;
        }
    }

    function pollBeat() {
        const now = Date.now();
        if (root.nextBeatMs <= 0 || now < root.nextBeatMs)
            return;
        const missed = Math.floor((now - root.nextBeatMs) / root.beatIntervalMs) + 1;
        root.beatCount += missed;
        root.nextBeatMs += missed * root.beatIntervalMs;
        root.accentBeat = root.accentFirstBeat && (root.beatCount - 1) % Math.max(1, root.beatsPerBar) === 0;
        if (!Theme.reducedMotion) {
            root.beatOn = true;
            flashTimer.restart();
        } else {
            root.beatOn = false;
        }
    }

    function loadSettings() {
        root.bpm = root.clampBpm(pluginSettings.value("bpm", 96));
        root.beatsPerBar = root.clampBeats(pluginSettings.value("beatsPerBar", 4));
        root.accentFirstBeat = pluginSettings.value("accentFirstBeat", false) === true;
    }

    Component.onCompleted: root.loadSettings()

    Connections {
        target: pluginSettings

        function onChanged(key, value) {
            if (!root._writingSettings)
                root.loadSettings();
        }
    }

    Timer {
        interval: 50
        repeat: true
        running: root.running && root.visible
        onTriggered: root.pollBeat()
    }

    Timer {
        id: flashTimer

        interval: Math.max(40, Theme.effectiveDuration(140))
        repeat: false
        onTriggered: root.beatOn = false
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Metronome")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiMetric {
                    Layout.fillWidth: true
                    size: root.hostCompact ? "readout" : "display"
                    label: i18n.tr("Tempo")
                    value: i18n.formatNumber(root.bpm)
                    unit: "BPM"
                }

                Rectangle {
                    Layout.preferredWidth: root.hostCompact ? 20 : 28
                    Layout.preferredHeight: root.hostCompact ? 20 : 28
                    radius: Theme.personalityMeta ? Theme.personalityMeta.chipRadius : Theme.rounding.small
                    color: root.beatOn ? (root.accentBeat ? Theme.palette.phosphor : Theme.palette.signal) : Theme.palette.sunken
                    border.width: 1
                    border.color: root.beatOn ? Theme.palette.signal : Theme.palette.ruleStrong
                    Accessible.name: root.beatOn ? i18n.tr("Metronome beat on") : i18n.tr("Metronome beat off")
                }
            }

            // Beat bar indicator
            RowLayout {
                width: parent.width
                spacing: 4

                Repeater {
                    model: root.beatsPerBar

                    delegate: Rectangle {
                        required property int index

                        readonly property bool active: root.running && root.beatInBar === (index + 1)
                        readonly property bool isFirst: index === 0 && root.accentFirstBeat

                        Layout.fillWidth: true
                        height: 6
                        radius: Theme.personalityMeta ? Math.min(height / 2, Theme.personalityMeta.chipRadius) : Math.min(height / 2, Theme.rounding.small)
                        color: active ? (isFirst ? Theme.palette.phosphor : Theme.palette.signal) : Theme.palette.rule
                    }
                }
            }

            UiSlider {
                visible: root.hostAvailableHeight >= 180
                width: parent.width
                from: 40
                to: 208
                stepSize: 1
                value: root.bpm
                tooltipText: i18n.tr("Tempo in beats per minute")
                accessibleName: i18n.tr("Tempo in beats per minute")
                onMoved: root.setBpm(value)
            }

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.smaller

                UiButton {
                    variant: "quiet"
                    glyph: "minus"
                    tooltipText: i18n.tr("Decrease BPM")
                    accessibleName: i18n.tr("Decrease BPM")
                    onClicked: root.setBpm(root.bpm - 1)
                }

                UiButton {
                    variant: "quiet"
                    glyph: "plus"
                    tooltipText: i18n.tr("Increase BPM")
                    accessibleName: i18n.tr("Increase BPM")
                    onClicked: root.setBpm(root.bpm + 1)
                }

                UiButton {
                    variant: "secondary"
                    text: i18n.tr("Tap")
                    tooltipText: i18n.tr("Tap rhythmically to set tempo")
                    accessibleName: i18n.tr("Tap tempo")
                    onClicked: root.tapTempo()
                }

                UiButton {
                    Layout.fillWidth: true
                    variant: "primary"
                    glyph: root.running ? "player-stop" : "player-play"
                    text: root.hostCompact ? "" : (root.running ? i18n.tr("Stop") : i18n.tr("Start"))
                    tooltipText: root.running ? i18n.tr("Stop the metronome") : i18n.tr("Start the metronome")
                    accessibleName: root.running ? i18n.tr("Stop metronome") : i18n.tr("Start metronome")
                    onClicked: root.toggleRunning()
                }
            }
        }
    }
}
