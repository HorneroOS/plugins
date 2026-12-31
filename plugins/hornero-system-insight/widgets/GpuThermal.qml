pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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

    readonly property string widgetTitle: i18n.tr("GPU & Thermals")
    readonly property string widgetContext: System.cpuTempAvailable ? Utils.temp(System.cpuTemp, root.fahrenheit) + (root.fahrenheit ? " °F" : " °C") : ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 320
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 190
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 250
    readonly property int itemSpacing: hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller

    implicitWidth: contentWidth
    implicitHeight: column.implicitHeight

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

    readonly property bool showTemperatures: pluginSettings.value("showTemperatures", true) !== false
    readonly property bool showGpu: pluginSettings.value("showGpu", true) !== false
    readonly property bool fahrenheit: pluginSettings.value("temperatureUnit", "celsius") === "fahrenheit"
    readonly property int warnPercent: Utils.clampWarnPercent(pluginSettings.value("warnPercent", 85))

    Column {
        id: column

        width: root.contentWidth
        spacing: root.itemSpacing
        Accessible.name: i18n.tr("GPU & Thermals")

        UiMeterRow {
            visible: root.showGpu
            width: parent.width
            label: i18n.tr("GPU")
            value: System.gpuPerc
            valueText: Utils.pct(System.gpuPerc)
            available: System.gpuAvailable
            threshold: root.warnPercent / 100
        }

        UiStack {
            visible: root.showTemperatures
            width: parent.width
            compact: root.compactMode

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("CPU TEMP")
                value: System.cpuTempAvailable ? Utils.temp(System.cpuTemp, root.fahrenheit) : ""
                unit: root.fahrenheit ? "°F" : "°C"
                available: System.cpuTempAvailable
            }

            UiMetric {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                size: "value"
                label: i18n.tr("GPU TEMP")
                value: System.gpuTempAvailable ? Utils.temp(System.gpuTemp, root.fahrenheit) : ""
                unit: root.fahrenheit ? "°F" : "°C"
                available: System.gpuTempAvailable
            }
        }

        UiState {
            visible: !root.showGpu && !root.showTemperatures
            width: parent.width
            kind: "empty"
            glyph: "temperature"
            message: i18n.tr("GPU and temperature readouts are hidden in Settings.")
        }
    }
}
