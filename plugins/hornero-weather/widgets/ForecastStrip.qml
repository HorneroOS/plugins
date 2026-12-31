import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Weather Forecast Strip widget: adapts horizontally or vertically
// to hostAvailableWidth and hostAvailableHeight.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 340
    property int hostAvailableHeight: 140
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Forecast")
    readonly property string widgetContext: Weather.locationConfigured ? Weather.location : ""
    readonly property bool horizontalLayout: root.hostAvailableWidth >= root.hostAvailableHeight * 1.35

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(110, hostAvailableHeight)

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

    readonly property int forecastDays: {
        const value = Number(pluginSettings.value("forecastDays", 5));
        return isFinite(value) && value >= 1 ? Math.min(7, Math.floor(value)) : 5;
    }
    readonly property bool useFahrenheit: Weather.useFahrenheit !== undefined ? !!Weather.useFahrenheit : String(Weather.temp || "").indexOf("°F") >= 0
    readonly property var entries: {
        const list = Weather.forecast || [];
        const n = Math.min(root.forecastDays, list.length || 0);
        const out = [];
        for (let i = 0; i < n; i++)
            out.push(list[i]);
        return out;
    }

    function entryTemps(entry) {
        if (!entry)
            return null;
        if (root.useFahrenheit && entry.minTempF !== undefined && entry.maxTempF !== undefined)
            return { "min": Number(entry.minTempF), "max": Number(entry.maxTempF), "unit": "°F" };
        if (entry.minTempC !== undefined && entry.maxTempC !== undefined)
            return { "min": Number(entry.minTempC), "max": Number(entry.maxTempC), "unit": "°C" };
        return null;
    }

    function rangeLabel(entry) {
        const t = entryTemps(entry);
        if (!t || !isFinite(t.min) || !isFinite(t.max))
            return "—";
        return String(t.min) + "° / " + String(t.max) + t.unit;
    }

    UiState {
        visible: !Weather.locationConfigured
        anchors.centerIn: parent
        width: parent.width
        kind: "empty"
        message: i18n.tr("No location set")
    }

    UiState {
        visible: Weather.locationConfigured && !Weather.ready && (Weather.lastError || "").length > 0
        anchors.centerIn: parent
        width: parent.width
        kind: "error"
        message: i18n.tr("Weather unavailable: %1").arg(Weather.lastError || "")
    }

    UiState {
        visible: Weather.locationConfigured && !Weather.ready && (Weather.lastError || "").length === 0
        anchors.centerIn: parent
        width: parent.width
        kind: "loading"
        message: i18n.tr("Loading weather...")
    }

    // Horizontal strip when wider than tall
    RowLayout {
        visible: Weather.ready && root.horizontalLayout
        anchors.fill: parent
        spacing: Theme.spacing.small

        Repeater {
            model: root.entries

            delegate: UiWell {
                required property var modelData

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 56
                padding: Theme.padding.smaller

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 2

                    UiText {
                        Layout.fillWidth: true
                        role: "eyebrow"
                        elide: Text.ElideRight
                        text: String(modelData.date || "")
                    }

                    Item {
                        Layout.fillHeight: true
                    }

                    UiText {
                        Layout.fillWidth: true
                        role: "value"
                        elide: Text.ElideRight
                        text: root.rangeLabel(modelData)
                    }
                }
            }
        }
    }

    // Vertical scrollable list when taller or compact
    UiScrollArea {
        id: scroll

        visible: Weather.ready && !root.horizontalLayout
        anchors.fill: parent
        accessibleName: i18n.tr("Weather forecast")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            Repeater {
                model: root.entries

                delegate: UiDetailRow {
                    required property var modelData

                    width: scroll.width
                    glyph: "calendar"
                    label: String(modelData.date || "")
                    value: root.rangeLabel(modelData)
                }
            }
        }
    }
}
