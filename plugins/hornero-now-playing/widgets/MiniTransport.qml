import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Now Playing Mini Transport widget: compact horizontal strip.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 300
    property int hostAvailableHeight: 96
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Media")
    readonly property string widgetContext: Media.hasPlayer ? (Media.isPlaying ? i18n.tr("PLAYING") : i18n.tr("PAUSED")) : ""

    implicitWidth: Math.max(180, hostAvailableWidth)
    implicitHeight: Math.max(80, hostAvailableHeight)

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

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.spacing.small

            UiIcon {
                name: Media.isPlaying ? "player-play" : "music"
                size: Theme.font.size.large
                color: Media.hasPlayer && Media.isPlaying ? Theme.palette.signal : Theme.palette.inkMuted
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                UiText {
                    Layout.fillWidth: true
                    role: "body"
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                    text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : Media.identity) : i18n.tr("No player")
                }

                UiText {
                    visible: root.showArtist && Media.hasPlayer && Media.artist.length > 0
                    Layout.fillWidth: true
                    role: "caption"
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                    text: Media.artist
                }
            }

            UiButton {
                visible: !root.hostCompact
                variant: "quiet"
                glyph: "player-skip-back"
                enabled: Media.canGoPrevious
                tooltipText: i18n.tr("Previous track")
                accessibleName: i18n.tr("Previous track")
                onClicked: Media.previous()
            }

            UiButton {
                variant: Media.isPlaying ? "primary" : "secondary"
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

        UiProgress {
            Layout.fillWidth: true
            visible: Media.hasPlayer && Media.lengthSupported
            value: root.progressFraction(Media.position, Media.length, Media.lengthSupported)
            accessibleName: i18n.tr("Track progress")
        }
    }
}
