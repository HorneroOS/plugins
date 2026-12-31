pragma ComponentBehavior: Bound

import QtQuick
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

    readonly property string widgetTitle: i18n.tr("Output Level")
    readonly property string widgetContext: Audio.hasSink ? (Audio.muted ? i18n.tr("MUTED") : Math.round(Audio.volume * 100) + " %") : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 300
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 130
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

    Subscription {
        domain: "audio"
    }

    Translations {
        id: i18n

        pluginId: "hornero-audio-deck"
    }

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("Output Level")

        UiMeterRow {
            width: parent.width
            label: i18n.tr("OUT")
            value: Audio.muted ? 0 : Audio.volume
            valueText: Audio.muted ? i18n.tr("Muted") : Math.round(Audio.volume * 100) + " %"
            available: Audio.hasSink
            threshold: 1.01
        }

        UiDetailRow {
            visible: Audio.hasSink && Audio.outputName.length > 0 && root.contentHeight >= 100 && !root.compactMode
            width: parent.width
            glyph: "device-speaker"
            label: i18n.tr("Output")
            value: Audio.outputName
        }

        UiState {
            visible: !Audio.hasSink
            width: parent.width
            kind: "unavailable"
            glyph: "volume-off"
            message: i18n.tr("No output device is available.")
        }
    }
}
