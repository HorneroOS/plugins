import QtQuick
import "ToolboxLauncher.js" as Logic
import Hornero.PluginKit

// Toolbox launcher provider (`>toolbox <query>`): quick calculator,
// unit conversions, base conversions, hex colour + WCAG contrast,
// UTC date math, JSON minify/format, and text transforms over the
// shell launcher provider contract (HorneroOS/shell#250). Pure local
// logic only; Enter copies the selected row via the host wl-copy
// contract and closes the launcher.
Item {
    id: root

    property string query: ""
    readonly property var results: root.buildRows(root.query)
    readonly property var result: results.length > 0 ? ({
        "ok": true,
        "text": results[0].text
    }) : ({
        "ok": false,
        "text": ""
    })

    readonly property int precision: Math.max(0, Math.min(10, Number(pluginSettings.value("precision", 6)) || 0))
    readonly property bool uppercaseHex: pluginSettings.value("uppercaseHex", true) !== false
    readonly property int indentSpaces: Math.max(0, Math.min(8, Number(pluginSettings.value("indentSpaces", 2))))

    Translations {
        id: i18n

        pluginId: "hornero-toolbox"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-toolbox"
    }

    function kindLabel(kind) {
        if (kind === "calculator")
            return i18n.tr("Calculator");
        if (kind === "units")
            return i18n.tr("Units");
        if (kind === "base")
            return i18n.tr("Base");
        if (kind === "colour")
            return i18n.tr("Colour");
        if (kind === "dates")
            return i18n.tr("Dates");
        if (kind === "json")
            return i18n.tr("JSON");
        if (kind === "text")
            return i18n.tr("Text");
        return i18n.tr("Toolbox");
    }

    function buildRows(text) {
        return Logic.evaluateQuery(text, root.precision, root.uppercaseHex, root.indentSpaces).map(item => ({
            "text": item.text,
            "title": item.title,
            "subtitle": root.kindLabel(item.kind),
            "glyph": item.glyph
        }));
    }
}
