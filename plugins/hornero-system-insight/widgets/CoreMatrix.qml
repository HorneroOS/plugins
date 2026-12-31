pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../SystemInsightUtils.js" as Utils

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

    readonly property string widgetTitle: i18n.tr("Core Matrix")
    readonly property string widgetContext: System.cores.length > 0 ? i18n.tr("%1 THREADS").arg(System.cores.length) : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 320
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 160
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 220
    readonly property int meterCount: contentHeight >= 150 ? 12 : 8
    readonly property int meterWidth: Math.max(8, Math.round(12 * Math.max(0.85, Math.min(1.4, hostScale))))

    implicitWidth: contentWidth
    implicitHeight: root.hostAvailableHeight > 0 ? root.hostAvailableHeight : Math.max(100, scrollArea.contentHeight)

    Subscription {
        domain: "system"
    }

    Translations {
        id: i18n

        pluginId: "hornero-system-insight"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-system-insight"
    }

    readonly property bool showCores: pluginSettings.value("showCores", true) !== false
    readonly property int warnPercent: Utils.clampWarnPercent(pluginSettings.value("warnPercent", 85))

    UiScrollArea {
        id: scrollArea

        width: root.contentWidth
        height: root.contentHeight
        accessibleName: i18n.tr("Core Matrix")

        Column {
            width: scrollArea.width
            spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

            UiState {
                visible: !root.showCores
                width: parent.width
                kind: "empty"
                glyph: "cpu-2"
                message: i18n.tr("Per-core load strips are disabled in Settings.")
            }

            UiState {
                visible: root.showCores && System.cores.length === 0
                width: parent.width
                kind: "unavailable"
                glyph: "cpu-2"
                message: i18n.tr("Collecting samples from the shared system provider.")
            }

            UiText {
                visible: root.showCores && System.cores.length > 0
                role: "eyebrow"
                text: i18n.tr("CORES")
            }

            Flow {
                visible: root.showCores && System.cores.length > 0
                width: parent.width
                spacing: root.compactMode ? 2 : Theme.spacing.small

                Repeater {
                    model: System.cores

                    delegate: UiSegmentMeter {
                        required property real modelData

                        orientation: "vertical"
                        count: root.meterCount
                        segmentThickness: 4
                        segmentLength: root.meterWidth
                        value: modelData
                        threshold: root.warnPercent / 100
                        accessibleName: i18n.tr("Core load")
                    }
                }
            }
        }
    }
}
