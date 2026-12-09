import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Now Playing 3.1 dashboard surface: the rich card the bar popover
// summarises — player identity, artwork, track, artist, album,
// track progress, and capability-gated transport from the shared
// PluginKit Media facade, with explicit no-player / idle-player states.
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

    // LOGIC-BEGIN
    function formatTrackTime(seconds) {
        const s = Number(seconds);
        if (!isFinite(s) || s < 0)
            return "0:00";
        const total = Math.floor(s);
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const sec = total % 60;
        const secStr = sec < 10 ? "0" + sec : String(sec);
        if (h > 0)
            return h + ":" + (m < 10 ? "0" + m : String(m)) + ":" + secStr;
        return m + ":" + secStr;
    }

    function progressFraction(position, length, lengthSupported) {
        if (lengthSupported !== true)
            return 0;
        const pos = Number(position);
        const len = Number(length);
        if (!isFinite(pos) || !isFinite(len) || len <= 0)
            return 0;
        return Math.max(0, Math.min(1, pos / len));
    }
    // LOGIC-END

    readonly property bool idlePlayer: Media.hasPlayer && Media.title.length === 0 && Media.artist.length === 0 && Media.album.length === 0

    implicitWidth: hostAvailableWidth > 0 ? Math.min(360, hostAvailableWidth) : 320
    implicitHeight: card.implicitHeight

    Subscription {
        domain: "media"
    }

    Translations {
        id: i18n

        pluginId: "hornero-now-playing"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-now-playing"
    }

    readonly property bool showArtist: pluginSettings.value("showArtist", true) !== false
    readonly property bool showArtwork: pluginSettings.value("showArtwork", true) !== false

    Timer {
        interval: 1000
        repeat: true
        running: root.visible && Media.hasPlayer && Media.isPlaying && Media.lengthSupported && Theme.experience !== "gaming"
        onTriggered: Media.refreshPosition()
    }

    UiCard {
        id: card

        anchors.fill: parent
        title: i18n.tr("Now Playing")
        channel: 10
        Accessible.name: i18n.tr("Now Playing")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

            UiState {
                visible: !Media.hasPlayer
                width: parent.width
                kind: "empty"
                message: i18n.tr("No media player is active. Start playback in a media app and it will appear here.")
            }

            UiState {
                visible: root.idlePlayer
                width: parent.width
                kind: "empty"
                message: i18n.tr("The player reported no track information. It may be idle or stale.")
            }

            Column {
                visible: Media.hasPlayer
                width: parent.width
                spacing: Theme.spacing.small

                UiStack {
                    width: parent.width
                    orientation: root.hostOrientation
                    compact: root.hostCompact

                    Rectangle {
                        visible: root.showArtwork && Media.artUrl.length > 0 && cardArt.status === Image.Ready
                        width: 64
                        height: 64
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.palette.rule
                        clip: true

                        Image {
                            id: cardArt

                            anchors.fill: parent
                            source: root.showArtwork ? Media.artUrl : ""
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            Accessible.name: i18n.tr("Album artwork")
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: Theme.spacing.smaller

                        UiStack {
                            orientation: root.hostOrientation
                            compact: root.hostCompact

                            UiMetric {
                                size: "value"
                                label: i18n.tr("Player")
                                value: Media.identity
                            }

                            UiChip {
                                text: Media.isPlaying ? i18n.tr("Playing") : i18n.tr("Paused")
                                tone: Media.isPlaying ? "signal" : "neutral"
                            }
                        }
                    }
                }

                UiMetric {
                    size: "value"
                    visible: Media.title.length > 0
                    label: i18n.tr("Track")
                    value: Media.title
                }

                UiMetric {
                    size: "value"
                    visible: root.showArtist && Media.artist.length > 0
                    label: i18n.tr("Artist")
                    value: Media.artist
                }

                UiMetric {
                    size: "value"
                    visible: Media.album.length > 0
                    label: i18n.tr("Album")
                    value: Media.album
                }

                Column {
                    visible: Media.lengthSupported
                    width: parent.width
                    spacing: Theme.spacing.smaller

                    UiProgress {
                        width: parent.width
                        value: root.progressFraction(Media.position, Media.length, Media.lengthSupported)
                        accessibleName: i18n.tr("Track progress")
                    }

                    UiText {
                        role: "caption"
                        text: root.formatTrackTime(Media.position) + " / " + root.formatTrackTime(Media.length)
                    }
                }

                UiStack {
                    orientation: root.hostOrientation
                    compact: root.hostCompact

                    UiButton {
                        variant: "quiet"
                        glyph: "player-skip-back"
                        enabled: Media.canGoPrevious
                        tooltipText: i18n.tr("Previous track")
                        accessibleName: i18n.tr("Previous track")
                        onClicked: Media.previous()
                    }

                    UiButton {
                        variant: "primary"
                        glyph: Media.isPlaying ? "player-pause" : "player-play"
                        enabled: Media.canTogglePlaying
                        tooltipText: Media.isPlaying ? i18n.tr("Pause") : i18n.tr("Play")
                        accessibleName: Media.isPlaying ? i18n.tr("Pause") : i18n.tr("Play")
                        onClicked: Media.playPause()
                    }

                    UiButton {
                        variant: "quiet"
                        glyph: "player-skip-forward"
                        enabled: Media.canGoNext
                        tooltipText: i18n.tr("Next track")
                        accessibleName: i18n.tr("Next track")
                        onClicked: Media.next()
                    }
                }
            }
        }
    }
}
