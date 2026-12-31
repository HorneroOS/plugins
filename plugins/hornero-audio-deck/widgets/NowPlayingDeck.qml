pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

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

    readonly property string widgetTitle: i18n.tr("Now Playing")
    readonly property string widgetContext: Media.hasPlayer ? (Media.isPlaying ? i18n.tr("PLAYING") : i18n.tr("PAUSED")) : i18n.tr("NO PLAYER")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 340
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 140
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 230
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "media"
    }

    Translations {
        id: i18n

        pluginId: "hornero-audio-deck"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-audio-deck"
    }

    readonly property bool showArtist: pluginSettings.value("showArtist", true) !== false

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Now Playing")

        RowLayout {
            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                Layout.fillWidth: true
                role: root.compactMode ? "subtitle" : "title"
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                text: Media.hasPlayer ? (Media.title.length > 0 ? Media.title : Media.identity) : i18n.tr("Nothing playing")
                color: Media.hasPlayer ? Theme.palette.ink : Theme.palette.inkMuted
            }

            UiChip {
                visible: Media.hasPlayer
                text: Media.isPlaying ? i18n.tr("PLAYING") : i18n.tr("PAUSED")
                tone: Media.isPlaying ? "live" : "neutral"
            }
        }

        UiText {
            visible: root.showArtist && Media.hasPlayer && Media.artist.length > 0
            width: parent.width
            role: "caption"
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            text: Media.artist + (Media.album.length > 0 && !root.compactMode ? " · " + Media.album : "")
        }

        UiDetailRow {
            visible: Media.hasPlayer && Media.identity.length > 0 && root.contentHeight >= 115 && !root.compactMode
            width: parent.width
            glyph: "music"
            label: i18n.tr("Player")
            value: Media.identity
        }
    }
}
