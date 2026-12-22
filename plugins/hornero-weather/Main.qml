import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Weather 3.2: dashboard card complementing the native Weather
// view over the PluginKit 7 Weather facade.
// Exposes location, useFahrenheit, temp (shell-formatted string),
// description, humidity, windSpeed (km/h as the native view labels it),
// sunrise, sunset (formatted strings), lastError, forecast entries
// (date/minTempC/maxTempC/minTempF/maxTempF/weatherCode/icon), and
// interactive setters (setLocation, setUseFahrenheit, refresh).
// Feels-like, hourly forecast, official alerts, and multi-location data
// are not exposed by the facade and are never fabricated. The high-wind
// chip is a local threshold on the reported windSpeed, not an official alert.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "none"
    property string hostSurface: "dashboard"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    property bool editingLocation: false

    implicitWidth: hostAvailableWidth > 0 ? Math.min(360, hostAvailableWidth) : 320
    implicitHeight: card.implicitHeight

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

    Subscription {
        domain: "weather"
    }

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-weather"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-weather"
    }

    readonly property int forecastDays: {
        const value = Number(pluginSettings.value("forecastDays", 3));
        return isFinite(value) && value >= 0 ? Math.min(7, Math.floor(value)) : 3;
    }
    readonly property bool showHumidity: pluginSettings.value("showHumidity", true) !== false
    readonly property bool showWind: pluginSettings.value("showWind", true) !== false
    readonly property bool showSunTimes: pluginSettings.value("showSunTimes", true) !== false
    readonly property string dataDensity: {
        const value = String(pluginSettings.value("dataDensity", "standard"));
        return (value === "compact" || value === "detailed") ? value : "standard";
    }
    readonly property int windAlertKmh: {
        const value = Number(pluginSettings.value("windAlertKmh", 50));
        return isFinite(value) && value >= 1 ? Math.min(200, Math.floor(value)) : 50;
    }
    readonly property bool showSunProgress: pluginSettings.value("showSunProgress", true) !== false
    readonly property bool compactDensity: dataDensity === "compact" || hostCompact
    readonly property bool detailedDensity: dataDensity === "detailed"
    readonly property bool windHigh: Weather.ready && isFinite(Number(Weather.windSpeed)) && Number(Weather.windSpeed) >= windAlertKmh

    // Derived from today's two sunrise/sunset strings and the clock (labelled
    // as such); an unparseable string reads Unavailable, never a guess.
    function parseMinutes(value) {
        const match = /^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$/i.exec(String(value || "").trim());
        if (!match)
            return -1;
        let hours = Number(match[1]);
        const minutes = Number(match[2]);
        const marker = match[3] ? match[3].toUpperCase() : "";
        if (minutes > 59)
            return -1;
        if (marker) {
            if (hours < 1 || hours > 12)
                return -1;
            hours = marker === "AM" ? (hours === 12 ? 0 : hours) : (hours === 12 ? 12 : hours + 12);
        } else if (hours > 23) {
            return -1;
        }
        return hours * 60 + minutes;
    }

    readonly property int sunriseMinutes: parseMinutes(Weather.sunrise)
    readonly property int sunsetMinutes: parseMinutes(Weather.sunset)
    readonly property int nowMinutes: Time.hours * 60 + Time.minutes
    readonly property bool sunTimesValid: sunriseMinutes >= 0 && sunsetMinutes > sunriseMinutes
    readonly property real sunProgress: sunTimesValid ? Math.max(0, Math.min(1, (nowMinutes - sunriseMinutes) / (sunsetMinutes - sunriseMinutes))) : 0

    function durationText(totalMinutes) {
        if (totalMinutes < 0)
            return i18n.tr("Unavailable");
        return i18n.tr("%1 h %2 min").arg(String(Math.floor(totalMinutes / 60))).arg(String(totalMinutes % 60));
    }

    function nextEventText() {
        if (!sunTimesValid)
            return i18n.tr("Unavailable");
        if (nowMinutes < sunriseMinutes)
            return i18n.tr("Sunrise in %1").arg(durationText(sunriseMinutes - nowMinutes));
        if (nowMinutes < sunsetMinutes)
            return i18n.tr("Sunset in %1").arg(durationText(sunsetMinutes - nowMinutes));
        return i18n.tr("Unavailable today");
    }

    readonly property bool useFahrenheit: Weather.useFahrenheit !== undefined ? !!Weather.useFahrenheit : String(Weather.temp || "").indexOf("°F") >= 0

    function entryTemps(entry) {
        if (!entry)
            return null;
        if (root.useFahrenheit && entry.minTempF !== undefined && entry.maxTempF !== undefined)
            return { min: Number(entry.minTempF), max: Number(entry.maxTempF), unit: "°F" };
        if (entry.minTempC !== undefined && entry.maxTempC !== undefined)
            return { min: Number(entry.minTempC), max: Number(entry.maxTempC), unit: "°C" };
        return null;
    }

    function forecastLine(entry) {
        if (!entry)
            return "";
        const parts = [];
        if (entry.date)
            parts.push(String(entry.date));
        const t = entryTemps(entry);
        if (t && isFinite(t.min) && isFinite(t.max))
            parts.push(String(t.min) + t.unit + " / " + String(t.max) + t.unit);
        return parts.join("  ");
    }

    function forecastRange() {
        const entries = Weather.forecast || [];
        const count = Math.min(root.forecastDays, entries.length);
        let low = null;
        let high = null;
        let unit = root.useFahrenheit ? "°F" : "°C";
        for (let i = 0; i < count; i++) {
            const t = entryTemps(entries[i]);
            if (!t)
                continue;
            unit = t.unit;
            if (isFinite(t.min))
                low = low === null ? t.min : Math.min(low, t.min);
            if (isFinite(t.max))
                high = high === null ? t.max : Math.max(high, t.max);
        }
        if (low === null || high === null)
            return i18n.tr("Unavailable");
        return String(low) + unit + " / " + String(high) + unit;
    }

    UiCard {
        id: card

        title: i18n.tr("Weather")
        channel: 15
        anchors.fill: parent
        Accessible.name: i18n.tr("Weather")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "caption"
                    text: Weather.locationConfigured ? Weather.location : i18n.tr("No location set")
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }

                UiButton {
                    visible: Weather.locationConfigured && !root.editingLocation
                    variant: "quiet"
                    glyph: "pencil"
                    tooltipText: i18n.tr("Change location")
                    accessibleName: i18n.tr("Change location")
                    onClicked: {
                        locationField.text = Weather.location;
                        root.editingLocation = true;
                    }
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

            UiStack {
                visible: root.windHigh
                orientation: root.hostOrientation
                compact: root.hostCompact

                UiChip {
                    visible: root.windHigh
                    text: i18n.tr("High wind")
                    tone: "alert"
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
                    size: "readout"
                    label: i18n.tr("Temperature")
                    value: Weather.temp
                }

                UiText {
                    visible: (Weather.description || "").length > 0
                    role: "body"
                    text: Weather.description || ""
                }

                UiStack {
                    visible: !root.compactDensity && (root.showHumidity || root.showWind)
                    width: parent.width
                    orientation: root.hostOrientation
                    compact: root.hostCompact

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

                UiDetailRow {
                    visible: !root.compactDensity && root.showSunTimes
                    width: parent.width
                    glyph: "sun"
                    label: i18n.tr("Sunrise")
                    value: Weather.sunrise
                }

                UiDetailRow {
                    visible: !root.compactDensity && root.showSunTimes
                    width: parent.width
                    glyph: "sunset"
                    label: i18n.tr("Sunset")
                    value: Weather.sunset
                }

                UiDetailRow {
                    visible: !root.compactDensity && root.showSunTimes && root.showSunProgress
                    width: parent.width
                    glyph: "sun"
                    label: i18n.tr("Day length")
                    value: root.durationText(root.sunTimesValid ? root.sunsetMinutes - root.sunriseMinutes : -1)
                }

                UiText {
                    visible: !root.compactDensity && root.showSunTimes && root.showSunProgress
                    width: parent.width
                    role: "caption"
                    text: i18n.tr("Next sun event") + ": " + root.nextEventText()
                }

                UiPartition {
                    visible: !root.compactDensity && root.showSunTimes && root.showSunProgress && root.sunTimesValid
                    width: parent.width
                    total: 1
                    used: root.sunProgress
                    usedLabel: i18n.tr("Sun progress")
                    Accessible.name: i18n.tr("Sun progress")
                }

                UiText {
                    visible: root.windHigh
                    width: parent.width
                    role: "caption"
                    text: i18n.tr("Local alert: wind at or above your %1 km/h threshold. Not an official weather alert.").arg(String(root.windAlertKmh))
                }

                Repeater {
                    model: !root.compactDensity && Weather.forecast && typeof Weather.forecast.length === "number" ? Math.min(root.forecastDays, Weather.forecast.length) : 0

                    delegate: UiText {
                        required property int index

                        role: "caption"
                        text: root.forecastLine(Weather.forecast[index])
                    }
                }

                UiDetailRow {
                    visible: root.detailedDensity && !root.compactDensity
                    width: parent.width
                    label: i18n.tr("Forecast range")
                    value: root.forecastRange()
                }
            }
        }
    }
}
