import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Weather 3.2 bar surface: contextual compact indicator and interactive
// popover over the PluginKit Weather facade with inline location setting,
// °C / °F unit toggle, and refresh.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "top"
    property string hostSurface: "bar"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    property bool editingLocation: false

    implicitWidth: indicator.implicitWidth
    implicitHeight: indicator.implicitHeight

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
    readonly property bool sunIndicator: String(pluginSettings.value("barIndicator", "temperature")) === "sun"
    readonly property bool showSunTimes: pluginSettings.value("showSunTimes", true) !== false
    readonly property var unitOptions: [
        { "id": "c", "label": "°C" },
        { "id": "f", "label": "°F" }
    ]

    function applyLocation(): void {
        const next = locationField.text.trim();
        if (next.length === 0)
            return;
        Weather.setLocation(next);
        root.editingLocation = false;
    }

    UiButton {
        id: indicator

        variant: "quiet"
        glyph: !Weather.locationConfigured || !Weather.ready ? "cloud-off" : root.sunIndicator ? "sunset" : "cloud"
        // Glyph plus the temperature; without data the glyph and tooltip say so.
        text: Weather.locationConfigured && Weather.ready && !root.hostCompact && root.hostOrientation !== "vertical" ? (root.sunIndicator ? i18n.tr("%1 / %2").arg(Weather.sunrise).arg(Weather.sunset) : Weather.temp) : ""
        tooltipText: (popover.hostOpen || popover.opened) ? "" : (!Weather.locationConfigured ? i18n.tr("Weather: choose a location") : Weather.ready ? i18n.tr("Weather %1: activate for details").arg(Weather.temp) : i18n.tr("Weather: activate for details"))
        accessibleName: i18n.tr("Weather details")
        onClicked: popover.toggle()
    }

    UiPopover {
        id: popover

        target: indicator
        accessibleName: i18n.tr("Weather details")

        Column {
            width: 300
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "title"
                    text: i18n.tr("Weather")
                }

                UiSegmentedControl {
                    model: root.unitOptions
                    currentIndex: Weather.useFahrenheit ? 1 : 0
                    accessibleName: i18n.tr("Temperature unit")
                    onActivated: index => Weather.setUseFahrenheit(index === 1)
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

            RowLayout {
                visible: Weather.locationConfigured && !root.editingLocation
                width: parent.width
                spacing: Theme.spacing.small

                UiIcon {
                    name: "map-pin"
                    color: Theme.palette.inkMuted
                }

                UiText {
                    Layout.fillWidth: true
                    role: "caption"
                    text: Weather.location
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }

                UiButton {
                    variant: "quiet"
                    glyph: "pencil"
                    tooltipText: i18n.tr("Change location")
                    accessibleName: i18n.tr("Change location")
                    onClicked: {
                        locationField.text = Weather.location;
                        root.editingLocation = true;
                    }
                }
            }

            RowLayout {
                visible: !Weather.locationConfigured || root.editingLocation
                width: parent.width
                spacing: Theme.spacing.smaller

                UiTextField {
                    id: locationField

                    Layout.fillWidth: true
                    placeholderText: i18n.tr("City or location")
                    text: Weather.location
                    tooltipText: i18n.tr("City or location for weather forecast")
                    accessibleName: i18n.tr("Weather location")
                    onAccepted: root.applyLocation()
                    Keys.onEscapePressed: event => {
                        event.accepted = true;
                        if (root.editingLocation)
                            root.editingLocation = false;
                        else
                            popover.dismiss();
                    }
                }

                UiButton {
                    variant: "primary"
                    text: i18n.tr("Apply")
                    enabled: locationField.text.trim().length > 0
                    tooltipText: i18n.tr("Save weather location")
                    accessibleName: i18n.tr("Apply weather location")
                    onClicked: root.applyLocation()
                }
            }

            UiState {
                visible: !Weather.locationConfigured
                width: parent.width
                kind: "empty"
                message: i18n.tr("Enter a city or location above to enable forecasts.")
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
                    size: "value"
                    label: i18n.tr("Temperature")
                    value: Weather.temp
                }

                UiText {
                    visible: (Weather.description || "").length > 0
                    role: "body"
                    text: Weather.description || ""
                }

                UiMetric {
                    size: "value"
                    visible: root.showHumidity
                    label: i18n.tr("Humidity")
                    value: String(Weather.humidity)
                    unit: "%"
                }

                UiMetric {
                    size: "value"
                    visible: root.showWind
                    label: i18n.tr("Wind")
                    value: i18n.formatNumber(Number(Weather.windSpeed))
                    unit: "km/h"
                }

                UiText {
                    visible: root.showSunTimes
                    width: parent.width
                    role: "caption"
                    text: i18n.tr("Sunrise: %1  Sunset: %2").arg(Weather.sunrise).arg(Weather.sunset)
                }
            }
        }
    }
}
