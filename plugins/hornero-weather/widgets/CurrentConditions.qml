import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Weather Current Conditions desktop widget.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 260
    property int hostAvailableHeight: 200
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: Weather.locationConfigured ? Weather.location : i18n.tr("Weather")
    readonly property string widgetContext: root.windHigh ? i18n.tr("HIGH WIND") : (Weather.useFahrenheit ? "°F" : "°C")

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(120, hostAvailableHeight)

    Subscription {
        domain: "weather"
    }

    Translations {
        id: i18n

        pluginId: "hornero-weather"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-weather"
    }

    readonly property bool showHumidity: pluginSettings.value("showHumidity", true) !== false
    readonly property bool showWind: pluginSettings.value("showWind", true) !== false
    readonly property int windAlertKmh: {
        const value = Number(pluginSettings.value("windAlertKmh", 50));
        return isFinite(value) && value >= 1 ? Math.min(200, Math.floor(value)) : 50;
    }
    readonly property bool windHigh: Weather.ready && isFinite(Number(Weather.windSpeed)) && Number(Weather.windSpeed) >= windAlertKmh

    readonly property var unitOptions: [
        { "id": "c", "label": "°C" },
        { "id": "f", "label": "°F" }
    ]

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Current Weather")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiSegmentedControl {
                    visible: !root.hostCompact
                    model: root.unitOptions
                    currentIndex: Weather.useFahrenheit ? 1 : 0
                    accessibleName: i18n.tr("Temperature unit")
                    onActivated: index => Weather.setUseFahrenheit(index === 1)
                }

                Item {
                    Layout.fillWidth: true
                }

                UiChip {
                    visible: root.windHigh
                    text: i18n.tr("High wind")
                    tone: "alert"
                }

                UiButton {
                    variant: "quiet"
                    glyph: "refresh"
                    enabled: Weather.locationConfigured
                    tooltipText: i18n.tr("Refresh weather")
                    accessibleName: i18n.tr("Refresh weather")
                    onClicked: Weather.refresh()
                }
            }

            UiState {
                visible: !Weather.locationConfigured
                width: parent.width
                kind: "empty"
                message: i18n.tr("No location set")
            }

            UiState {
                visible: Weather.locationConfigured && (Weather.lastError || "").length > 0 && !Weather.ready
                width: parent.width
                kind: "error"
                message: i18n.tr("Weather unavailable: %1").arg(Weather.lastError || "")
            }

            UiState {
                visible: Weather.locationConfigured && (Weather.lastError || "").length === 0 && !Weather.ready
                width: parent.width
                kind: "loading"
                message: i18n.tr("Loading weather...")
            }

            Column {
                visible: Weather.ready
                width: parent.width
                spacing: Theme.spacing.small

                UiMetric {
                    width: parent.width
                    size: root.hostCompact ? "readout" : "display"
                    label: i18n.tr("Temperature")
                    value: Weather.temp
                }

                UiText {
                    visible: (Weather.description || "").length > 0
                    width: parent.width
                    role: "body"
                    text: Weather.description || ""
                }

                RowLayout {
                    visible: !root.hostCompact && (root.showHumidity || root.showWind)
                    width: parent.width
                    spacing: Theme.spacing.small

                    UiMetric {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        visible: root.showHumidity
                        size: "value"
                        label: i18n.tr("Humidity")
                        value: String(Weather.humidity)
                        unit: "%"
                    }

                    UiMetric {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        visible: root.showWind
                        size: "value"
                        label: i18n.tr("Wind")
                        value: i18n.formatNumber(Number(Weather.windSpeed))
                        unit: "km/h"
                    }
                }
            }
        }
    }
}
