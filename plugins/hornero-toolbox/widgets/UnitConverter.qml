import QtQuick
import Hornero.PluginKit

// Hornero Toolbox Unit Converter widget: per-instance length, mass, data,
// and temperature converter.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 280
    property int hostAvailableHeight: 220
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Unit Converter")
    readonly property string widgetContext: root.unitList(root.category)[root.fromIdx] + " → " + root.unitList(root.category)[root.toIdx]

    readonly property var categories: ["length", "mass", "data", "temperature"]
    readonly property int precision: Math.max(0, Math.min(10, Number(sharedSettings.value("precision", 6)) || 0))
    readonly property string category: categories[catBox.currentIndex >= 0 ? catBox.currentIndex : 0]
    readonly property var unitModel: root.unitList(category)
    property int fromIdx: 0
    property int toIdx: 1
    property bool loading: true

    implicitWidth: Math.max(180, hostAvailableWidth)
    implicitHeight: Math.max(150, hostAvailableHeight)

    Translations {
        id: i18n

        pluginId: "hornero-toolbox"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-toolbox"
        instanceId: root.hostInstanceId
    }

    Settings {
        id: sharedSettings

        pluginId: "hornero-toolbox"
    }

    function unitTable() {
        return {
            "length": { "mm": 0.001, "cm": 0.01, "m": 1, "km": 1000, "in": 0.0254, "ft": 0.3048, "yd": 0.9144, "mi": 1609.344 },
            "mass": { "g": 0.001, "kg": 1, "oz": 0.028349523125, "lb": 0.45359237 },
            "data": { "B": 1, "kB": 1000, "MB": 1000000, "GB": 1000000000, "KiB": 1024, "MiB": 1048576, "GiB": 1073741824 },
            "temperature": { "C": 1, "F": 1, "K": 1 }
        };
    }

    function unitList(category) {
        return Object.keys(unitTable()[category] || {});
    }

    function convertUnit(value, category, from, to) {
        const t = unitTable()[category];
        if (!t || t[from] === undefined || t[to] === undefined) return NaN;
        if (category === "temperature") {
            const c = from === "F" ? (value - 32) * 5 / 9 : from === "K" ? value - 273.15 : value;
            return to === "F" ? c * 9 / 5 + 32 : to === "K" ? c + 273.15 : c;
        }
        return value * t[from] / t[to];
    }

    function unitText(valueText, category, from, to, precision) {
        const s = String(valueText).trim();
        const value = Number(s);
        if (s === "" || !isFinite(value)) return { "ok": false, "text": "" };
        const result = convertUnit(value, category, from, to);
        if (!isFinite(result)) return { "ok": false, "text": "" };
        const factor = Math.pow(10, precision);
        return { "ok": true, "text": value + " " + from + " = " + (Math.round(result * factor) / factor) + " " + to };
    }

    Component.onCompleted: {
        root.loading = true;
        const cat = String(pluginSettings.value("unitCategory", sharedSettings.value("defaultCategory", "length")));
        const ci = root.categories.indexOf(cat);
        catBox.currentIndex = ci >= 0 ? ci : 0;
        const list = root.unitList(root.categories[catBox.currentIndex]);
        const f = String(pluginSettings.value("unitFrom", list[0] || "mm"));
        const t = String(pluginSettings.value("unitTo", list[1] || "cm"));
        const fi = list.indexOf(f);
        const ti = list.indexOf(t);
        root.fromIdx = fi >= 0 ? fi : 0;
        root.toIdx = ti >= 0 ? ti : Math.min(1, list.length - 1);
        unitValue.text = String(pluginSettings.value("unitValue", "1"));
        root.loading = false;
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Unit Converter")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiComboBox {
                id: catBox

                width: parent.width
                model: [i18n.tr("Length"), i18n.tr("Mass"), i18n.tr("Data size"), i18n.tr("Temperature")]
                tooltipText: i18n.tr("Conversion category")
                accessibleName: i18n.tr("Conversion category")
                onActivated: {
                    const cat = root.categories[currentIndex] || "length";
                    pluginSettings.setValue("unitCategory", cat);
                    const list = root.unitList(cat);
                    root.fromIdx = 0;
                    root.toIdx = Math.min(1, list.length - 1);
                    pluginSettings.setValue("unitFrom", list[root.fromIdx] || "");
                    pluginSettings.setValue("unitTo", list[root.toIdx] || "");
                }
            }

            UiTextField {
                id: unitValue

                width: parent.width
                mono: true
                text: "1"
                placeholderText: i18n.tr("Value")
                tooltipText: i18n.tr("Value to convert")
                accessibleName: i18n.tr("Value to convert")
                onTextChanged: {
                    if (!root.loading)
                        pluginSettings.setValue("unitValue", text.substring(0, 32));
                }
            }

            Row {
                width: parent.width
                spacing: Theme.spacing.small

                UiComboBox {
                    width: (parent.width - parent.spacing) / 2
                    model: root.unitModel
                    currentIndex: root.fromIdx
                    tooltipText: i18n.tr("From unit")
                    accessibleName: i18n.tr("From unit")
                    onActivated: {
                        root.fromIdx = currentIndex;
                        pluginSettings.setValue("unitFrom", root.unitModel[currentIndex] || "");
                    }
                }

                UiComboBox {
                    width: (parent.width - parent.spacing) / 2
                    model: root.unitModel
                    currentIndex: root.toIdx
                    tooltipText: i18n.tr("To unit")
                    accessibleName: i18n.tr("To unit")
                    onActivated: {
                        root.toIdx = currentIndex;
                        pluginSettings.setValue("unitTo", root.unitModel[currentIndex] || "");
                    }
                }
            }

            UiMetric {
                width: parent.width
                size: "value"
                label: i18n.tr("RESULT")
                readonly property var r: root.unitText(unitValue.text, root.category, root.unitModel[root.fromIdx], root.unitModel[root.toIdx], root.precision)
                value: r.text
                available: r.ok
            }
        }
    }
}
