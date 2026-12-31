import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero World Clock Board widget: scrollable multi-city board in UiScrollArea.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 260
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("World Clock")
    readonly property string widgetContext: root.twentyFourHour ? "24H" : "12H"

    implicitWidth: Math.max(200, hostAvailableWidth)
    implicitHeight: Math.max(150, hostAvailableHeight)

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
    }

    function citySetting(key, fallback) {
        const table = root.zoneTable();
        const value = String(pluginSettings.value(key, fallback) || "");
        return Object.prototype.hasOwnProperty.call(table, value) ? value : fallback;
    }

    function zoneOrUtc(key) {
        const table = root.zoneTable();
        return Object.prototype.hasOwnProperty.call(table, key) ? table[key] : table["utc"];
    }

    readonly property var cityKeys: [citySetting("city1", "buenos-aires"), citySetting("city2", "madrid"), citySetting("city3", "tokyo")]
    readonly property bool showUtc: pluginSettings.value("showUtc", true) !== false
    readonly property bool showLocal: pluginSettings.value("showLocal", true) !== false
    readonly property bool showSeconds: pluginSettings.value("showSeconds", true) !== false
    readonly property bool twentyFourHour: pluginSettings.value("twentyFourHour", true) !== false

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

    function localTimeText(date) {
        return root.fmtHms(date.getHours(), date.getMinutes(), date.getSeconds());
    }

    function utcParts(date) {
        return root.zonedParts(date, root.zoneTable()["utc"]);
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

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("World Clock")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiDetailRow {
                width: parent.width
                visible: root.showLocal
                label: i18n.tr("Local")
                value: root.localTimeText(Time.date)
            }

            UiDetailRow {
                width: parent.width
                visible: root.showUtc
                label: i18n.tr("UTC")
                value: {
                    const p = root.utcParts(Time.date);
                    return root.fmtHms(p.hours, p.minutes, p.seconds);
                }
            }

            Repeater {
                model: root.cityKeys

                delegate: UiWell {
                    required property string modelData

                    readonly property var parts: root.zonedParts(Time.date, root.zoneOrUtc(modelData))
                    readonly property string rel: root.dayRelation(parts, Time.date)

                    width: scroll.width
                    padding: Theme.padding.smaller

                    Column {
                        width: parent.width
                        spacing: Theme.spacing.small

                        RowLayout {
                            width: parent.width
                            spacing: Theme.spacing.small

                            UiText {
                                Layout.fillWidth: true
                                role: "body"
                                elide: Text.ElideRight
                                text: root.cityName(modelData)
                            }

                            UiChip {
                                visible: parts.dst && !root.hostCompact
                                text: i18n.tr("DST")
                                tone: "signal"
                            }

                            UiText {
                                role: "value"
                                text: root.fmtHms(parts.hours, parts.minutes, parts.seconds)
                            }
                        }

                        UiText {
                            width: parent.width
                            role: "caption"
                            elide: Text.ElideRight
                            text: root.offsetLabel(parts.offsetMin) + " · " + root.zonedDateText(parts) + (rel !== "" ? " · " + rel : "")
                        }
                    }
                }
            }
        }
    }
}
