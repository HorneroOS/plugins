import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Now Playing Media Card widget: artwork, track, artist, playback
// progress bar, and capability-gated transport controls.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 210
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: Media.hasPlayer && Media.identity.length > 0 ? Media.identity : i18n.tr("Now Playing")
    readonly property string widgetContext: Media.hasPlayer ? (Media.isPlaying ? i18n.tr("PLAYING") : i18n.tr("PAUSED")) : ""
    readonly property bool idlePlayer: Media.hasPlayer && Media.title.length === 0 && Media.artist.length === 0 && Media.album.length === 0

    implicitWidth: Math.max(200, hostAvailableWidth)
    implicitHeight: Math.max(140, hostAvailableHeight)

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

    Timer {
        interval: 1000
        repeat: true
        running: root.visible && Media.hasPlayer && Media.isPlaying && Media.lengthSupported && Theme.experience !== "gaming"
        onTriggered: Media.refreshPosition()
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Now Playing")

        Column {
            width: scroll.width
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
                visible: Media.hasPlayer && !root.idlePlayer
                width: parent.width
                spacing: Theme.spacing.small

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.small

                    Rectangle {
                        visible: !root.hostCompact && root.showArtwork && Media.artUrl.length > 0 && artImg.status === Image.Ready
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.palette.rule
                        clip: true

                        Image {
                            id: artImg

                            anchors.fill: parent
                            source: root.showArtwork ? Media.artUrl : ""
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            Accessible.name: i18n.tr("Album artwork")
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        UiText {
                            Layout.fillWidth: true
                            role: "subtitle"
                            elide: Text.ElideRight
                            wrapMode: Text.NoWrap
                            text: Media.title.length > 0 ? Media.title : Media.identity
                        }

                        UiText {
                            visible: root.showArtist && Media.artist.length > 0
                            Layout.fillWidth: true
                            role: "caption"
                            elide: Text.ElideRight
                            wrapMode: Text.NoWrap
                            text: Media.artist
                        }

                        UiText {
                            visible: !root.hostCompact && Media.album.length > 0
                            Layout.fillWidth: true
                            role: "caption"
                            elide: Text.ElideRight
                            wrapMode: Text.NoWrap
                            text: Media.album
                        }
                    }
                }

                Column {
                    visible: Media.lengthSupported
                    width: parent.width
                    spacing: 4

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

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.smaller

                    UiButton {
                        Layout.fillWidth: true
                        variant: "quiet"
                        glyph: "player-skip-back"
                        enabled: Media.canGoPrevious
                        tooltipText: i18n.tr("Previous track")
                        accessibleName: i18n.tr("Previous track")
                        onClicked: Media.previous()
                    }

                    UiButton {
                        Layout.fillWidth: true
                        variant: "primary"
                        glyph: Media.isPlaying ? "player-pause" : "player-play"
                        enabled: Media.canTogglePlaying
                        tooltipText: Media.isPlaying ? i18n.tr("Pause") : i18n.tr("Play")
                        accessibleName: Media.isPlaying ? i18n.tr("Pause") : i18n.tr("Play")
                        onClicked: Media.playPause()
                    }

                    UiButton {
                        Layout.fillWidth: true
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
