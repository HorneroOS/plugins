import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero World Clock City Clock widget: pin 1 widget per city/timezone
// with per-instance city selection, DST badge, and day relation.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 240
    property int hostAvailableHeight: 150
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: root.cityName(root.selectedCity)
    readonly property string widgetContext: root.offsetLabel(root.currentParts.offsetMin)

    readonly property var cityKeysList: ["utc", "buenos-aires", "new-york", "chicago", "los-angeles", "london", "madrid", "berlin", "new-delhi", "tokyo", "sydney", "auckland"]

    property string selectedCity: "buenos-aires"
    readonly property bool showSeconds: pluginSettings.value("showSeconds", true) !== false
    readonly property bool twentyFourHour: pluginSettings.value("twentyFourHour", true) !== false
    readonly property var currentParts: root.zonedParts(Time.date, root.zoneOrUtc(root.selectedCity))

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(110, hostAvailableHeight)

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-world-clock"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-world-clock"
        instanceId: root.hostInstanceId
    }

    function zoneTable() {
        return {
            "utc": { "name": "UTC", "stdMin": 0, "dstMin": 0, "rule": "fixed" },
            "buenos-aires": { "name": "Buenos Aires", "stdMin": -180, "dstMin": -180, "rule": "fixed" },
            "new-york": { "name": "New York", "stdMin": -300, "dstMin": -240, "rule": "us" },
            "chicago": { "name": "Chicago", "stdMin": -360, "dstMin": -300, "rule": "us" },
            "los-angeles": { "name": "Los Angeles", "stdMin": -480, "dstMin": -420, "rule": "us" },
            "london": { "name": "London", "stdMin": 0, "dstMin": 60, "rule": "eu" },
            "madrid": { "name": "Madrid", "stdMin": 60, "dstMin": 120, "rule": "eu" },
            "berlin": { "name": "Berlin", "stdMin": 60, "dstMin": 120, "rule": "eu" },
            "new-delhi": { "name": "New Delhi", "stdMin": 330, "dstMin": 330, "rule": "fixed" },
            "tokyo": { "name": "Tokyo", "stdMin": 540, "dstMin": 540, "rule": "fixed" },
            "sydney": { "name": "Sydney", "stdMin": 600, "dstMin": 660, "rule": "south", "startMonth": 9, "startNth": 1 },
            "auckland": { "name": "Auckland", "stdMin": 720, "dstMin": 780, "rule": "south", "startMonth": 8, "startNth": -1 }
        };
    }

    function zoneOrUtc(key) {
        const table = root.zoneTable();
        return Object.prototype.hasOwnProperty.call(table, key) ? table[key] : table["utc"];
    }

    function sundayOfMonthUtcMs(year, month, nth, hourUtc) {
        if (nth > 0) {
            const first = new Date(Date.UTC(year, month, 1, hourUtc, 0, 0));
            const addDays = (7 - first.getUTCDay()) % 7 + (nth - 1) * 7;
            return first.getTime() + addDays * 86400000;
        }
        const last = new Date(Date.UTC(year, month + 1, 0, hourUtc, 0, 0));
        return last.getTime() - last.getUTCDay() * 86400000;
    }

    function isDst(date, zone) {
        const t = date.getTime();
        const y = date.getUTCFullYear();
        if (zone.rule === "eu")
            return t >= sundayOfMonthUtcMs(y, 2, -1, 1) && t < sundayOfMonthUtcMs(y, 9, -1, 1);
        if (zone.rule === "us") {
            const start = sundayOfMonthUtcMs(y, 2, 2, 2) - zone.stdMin * 60000;
            const end = sundayOfMonthUtcMs(y, 10, 1, 2) - zone.dstMin * 60000;
            return t >= start && t < end;
        }
        if (zone.rule === "south") {
            const start = sundayOfMonthUtcMs(y, zone.startMonth, zone.startNth, 2) - zone.stdMin * 60000;
            const end = sundayOfMonthUtcMs(y, 3, 1, 3) - zone.dstMin * 60000;
            return t >= start || t < end;
        }
        return false;
    }

    function zonedParts(date, zone) {
        const eff = isDst(date, zone) ? zone.dstMin : zone.stdMin;
        const shifted = new Date(date.getTime() + eff * 60000);
        return {
            "offsetMin": eff,
            "dst": eff !== zone.stdMin,
            "year": shifted.getUTCFullYear(),
            "month": shifted.getUTCMonth(),
            "day": shifted.getUTCDate(),
            "weekday": shifted.getUTCDay(),
            "hours": shifted.getUTCHours(),
            "minutes": shifted.getUTCMinutes(),
            "seconds": shifted.getUTCSeconds()
        };
    }

    function pad2(n) {
        return (n < 10 ? "0" : "") + n;
    }

    function offsetLabel(minutes) {
        const sign = minutes < 0 ? "-" : "+";
        const absMin = Math.abs(minutes);
        return "UTC" + sign + pad2(Math.floor(absMin / 60)) + ":" + pad2(absMin % 60);
    }

    function cityName(key) {
        if (key === "utc") return i18n.tr("UTC");
        if (key === "buenos-aires") return i18n.tr("Buenos Aires");
        if (key === "new-york") return i18n.tr("New York");
        if (key === "chicago") return i18n.tr("Chicago");
        if (key === "los-angeles") return i18n.tr("Los Angeles");
        if (key === "london") return i18n.tr("London");
        if (key === "madrid") return i18n.tr("Madrid");
        if (key === "berlin") return i18n.tr("Berlin");
        if (key === "new-delhi") return i18n.tr("New Delhi");
        if (key === "tokyo") return i18n.tr("Tokyo");
        if (key === "sydney") return i18n.tr("Sydney");
        if (key === "auckland") return i18n.tr("Auckland");
        return key;
    }

    function fmtHms(hours, minutes, seconds) {
        if (root.twentyFourHour)
            return pad2(hours) + ":" + pad2(minutes) + (root.showSeconds ? ":" + pad2(seconds) : "");
        const suffix = hours < 12 ? i18n.tr("AM") : i18n.tr("PM");
        const h12 = ((hours + 11) % 12) + 1;
        return h12 + ":" + pad2(minutes) + (root.showSeconds ? ":" + pad2(seconds) : "") + " " + suffix;
    }

    function zonedDateText(parts) {
        return i18n.formatDateTime(new Date(parts.year, parts.month, parts.day, 12, 0, 0), "ddd d MMM");
    }

    function dayRelation(parts, localDate) {
        const zonedDay = Date.UTC(parts.year, parts.month, parts.day) / 86400000;
        const localDay = Date.UTC(localDate.getFullYear(), localDate.getMonth(), localDate.getDate()) / 86400000;
        if (zonedDay === localDay - 1)
            return i18n.tr("yesterday");
        if (zonedDay === localDay + 1)
            return i18n.tr("tomorrow");
        return "";
    }

    Component.onCompleted: {
        const val = String(pluginSettings.value("widgetCity", "buenos-aires") || "buenos-aires");
        root.selectedCity = root.cityKeysList.includes(val) ? val : "buenos-aires";
        cityBox.currentIndex = Math.max(0, root.cityKeysList.indexOf(root.selectedCity));
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("City Clock")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiComboBox {
                id: cityBox

                width: parent.width
                model: root.cityKeysList.map(k => root.cityName(k))
                tooltipText: i18n.tr("Select city or timezone")
                accessibleName: i18n.tr("City timezone")
                onActivated: {
                    const next = root.cityKeysList[currentIndex] || "buenos-aires";
                    root.selectedCity = next;
                    pluginSettings.setValue("widgetCity", next);
                }
            }

            UiMetric {
                width: parent.width
                size: root.hostCompact ? "readout" : "display"
                label: root.offsetLabel(root.currentParts.offsetMin)
                value: root.fmtHms(root.currentParts.hours, root.currentParts.minutes, root.currentParts.seconds)
            }

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    Layout.fillWidth: true
                    role: "caption"
                    elide: Text.ElideRight
                    text: {
                        const rel = root.dayRelation(root.currentParts, Time.date);
                        return root.zonedDateText(root.currentParts) + (rel !== "" ? " · " + rel : "");
                    }
                }

                UiChip {
                    visible: root.currentParts.dst
                    text: i18n.tr("DST")
                    tone: "signal"
                }
            }
        }
    }
}
