import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Now Playing 3.1 bar surface (primary): a compact indicator over
// the shared PluginKit Media facade (MPRIS, event-pushed). Unlike
// the shell's native bar media component — which keeps transport
// inline and collapses when idle — this indicator takes one button
// of bar space, stays labelled in the no-player state (unless the
// user turns that off), and puts identity, album, artwork, playback
// progress, and transport in a host-owned popover. Transport runs
// only on click and respects capability flags.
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

    readonly property bool shown: Media.hasPlayer || showWhenNoPlayer
    readonly property string titleText: Media.title.length > 0 ? Media.title : Media.identity
    readonly property bool idlePlayer: Media.hasPlayer && Media.title.length === 0 && Media.artist.length === 0 && Media.album.length === 0

    implicitWidth: shown ? stack.implicitWidth : 0
    implicitHeight: shown ? stack.implicitHeight : 0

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

    // Typed settings: existing defaults stay unchanged; showArtwork
    // defaults on when the Media facade reports cover art.
    readonly property bool showArtist: pluginSettings.value("showArtist", true) !== false
    readonly property bool showArtwork: pluginSettings.value("showArtwork", true) !== false
    readonly property bool showWhenNoPlayer: pluginSettings.value("showWhenNoPlayer", true) !== false
    readonly property int maxTitleWidth: {
        const value = Number(pluginSettings.value("maxTitleWidth", 180));
        return isFinite(value) && value >= 80 ? Math.min(240, Math.floor(value)) : 180;
    }
    readonly property int titleWidth: hostAvailableWidth > 0 ? Math.max(80, Math.min(maxTitleWidth, hostAvailableWidth - 64)) : maxTitleWidth

    Timer {
        interval: 1000
        repeat: true
        running: (popover.hostOpen || popover.opened) && Media.hasPlayer && Media.isPlaying && Media.lengthSupported && Theme.experience !== "gaming"
        onTriggered: Media.refreshPosition()
    }

    UiStack {
        id: stack

        visible: root.shown
        orientation: root.hostOrientation
        compact: root.hostCompact

        UiButton {
            id: indicator

            variant: "quiet"
            glyph: Media.isPlaying ? "player-play" : "music"
            tooltipText: (popover.hostOpen || popover.opened) ? "" : (Media.hasPlayer ? i18n.tr("Now playing: activate for track details and controls") : i18n.tr("No media player is active"))
            accessibleName: i18n.tr("Now playing details")
            onClicked: popover.toggle()
        }

        Column {
            // Idle: the music glyph and its tooltip say it; "No player" does
            // not belong in the bar.
            visible: !root.hostCompact && root.hostOrientation !== "vertical" && Media.hasPlayer
            spacing: 0

            UiText {
                width: root.titleWidth
                role: "body"
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                text: Media.hasPlayer ? root.titleText : i18n.tr("No player")
            }

            UiText {
                visible: root.showArtist && Media.hasPlayer && Media.artist.length > 0
                width: root.titleWidth
                role: "caption"
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                text: Media.artist
            }
        }
    }

    UiPopover {
        id: popover

        target: indicator
        accessibleName: i18n.tr("Now playing details")

        Column {
            width: 300
            spacing: Theme.spacing.small

            UiText {
                role: "title"
                text: i18n.tr("Now Playing")
            }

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
                    orientation: "horizontal"

                    Rectangle {
                        visible: root.showArtwork && Media.artUrl.length > 0 && popoverArt.status === Image.Ready
                        width: 56
                        height: 56
                        radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                        color: Theme.palette.sunken
                        border.width: Theme.personalityMeta ? Theme.personalityMeta.borderWidth : 1
                        border.color: Theme.palette.rule
                        clip: true

                        Image {
                            id: popoverArt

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
                            orientation: "horizontal"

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
                    orientation: "horizontal"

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
