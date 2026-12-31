import QtQuick
import Hornero.PluginKit

// Hornero Toolbox Calculator widget: per-instance expression calculator
// with optional keypad and persisted per-instance expression.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 260
    property int hostAvailableHeight: 280
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Calculator")
    readonly property string widgetContext: root.calcResult.ok ? "= " + root.calcResult.text : ""

    property bool loading: true
    readonly property bool showKeypad: sharedSettings.value("showKeypad", true) !== false
    readonly property var calcResult: root.calcText(calcInput.text)

    implicitWidth: Math.max(180, hostAvailableWidth)
    implicitHeight: Math.max(140, hostAvailableHeight)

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

    function tokenize(input) {
        const tokens = [];
        let i = 0;
        while (i < input.length) {
            const c = input[i];
            if (c === " " || c === "\t") { i++; continue; }
            if ((c >= "0" && c <= "9") || c === ".") {
                let j = i;
                let dots = 0;
                while (j < input.length && ((input[j] >= "0" && input[j] <= "9") || input[j] === ".")) {
                    if (input[j] === ".") dots++;
                    j++;
                }
                if (dots > 1) return null;
                const value = parseFloat(input.substring(i, j));
                if (!isFinite(value)) return null;
                tokens.push({ "type": "number", "value": value });
                i = j; continue;
            }
            if ("+-*/%()".indexOf(c) >= 0) { tokens.push({ "type": c }); i++; continue; }
            return null;
        }
        return tokens;
    }

    function calculate(input) {
        const tokens = tokenize(input);
        if (!tokens || tokens.length === 0) return { "ok": false };
        let pos = 0;
        function peek() { return pos < tokens.length ? tokens[pos] : null; }
        function parseExpr() {
            let v = parseTerm();
            if (v === null) return null;
            while (peek() && (peek().type === "+" || peek().type === "-")) {
                const op = tokens[pos++].type;
                const r = parseTerm();
                if (r === null) return null;
                v = (op === "+") ? v + r : v - r;
            }
            return v;
        }
        function parseTerm() {
            let v = parseFactor();
            if (v === null) return null;
            while (peek() && (peek().type === "*" || peek().type === "/" || peek().type === "%")) {
                const op = tokens[pos++].type;
                const r = parseFactor();
                if (r === null) return null;
                if ((op === "/" || op === "%") && r === 0) return null;
                if (op === "*") v = v * r;
                else if (op === "/") v = v / r;
                else v = v % r;
            }
            return v;
        }
        function parseFactor() {
            const t = peek();
            if (!t) return null;
            if (t.type === "-") { pos++; const n = parseFactor(); return n === null ? null : -n; }
            if (t.type === "+") { pos++; return parseFactor(); }
            if (t.type === "(") {
                pos++;
                const inner = parseExpr();
                if (inner === null || !peek() || peek().type !== ")") return null;
                pos++;
                return inner;
            }
            if (t.type === "number") { pos++; return t.value; }
            return null;
        }
        const resultValue = parseExpr();
        if (resultValue === null || pos !== tokens.length || !isFinite(resultValue)) return { "ok": false };
        return { "ok": true, "value": resultValue };
    }

    function calcText(input) {
        const outcome = calculate(String(input));
        if (!outcome.ok) return { "ok": false, "text": "" };
        return { "ok": true, "text": String(Math.round(outcome.value * 10000000000) / 10000000000) };
    }

    function keyPress(k) {
        if (k === "C")
            calcInput.text = "";
        else if (k === "=") {
            const r = calcText(calcInput.text);
            if (r.ok)
                calcInput.text = r.text;
        } else
            calcInput.text += k;
    }

    Component.onCompleted: {
        root.loading = true;
        calcInput.text = String(pluginSettings.value("calcExpression", "") || "");
        root.loading = false;
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Calculator")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiTextField {
                id: calcInput

                width: parent.width
                mono: true
                placeholderText: i18n.tr("e.g. (2 + 3) * 4")
                tooltipText: i18n.tr("Enter arithmetic expression")
                accessibleName: i18n.tr("Expression")
                onTextChanged: {
                    if (!root.loading)
                        pluginSettings.setValue("calcExpression", text.substring(0, 256));
                }
                onAccepted: root.keyPress("=")
            }

            UiMetric {
                width: parent.width
                size: root.hostCompact ? "readout" : "display"
                label: i18n.tr("RESULT")
                value: root.calcResult.text
                available: root.calcResult.ok
            }

            Grid {
                visible: root.showKeypad && root.hostAvailableHeight >= 200
                width: parent.width
                columns: 4
                spacing: Theme.spacing.smaller

                Repeater {
                    model: ["7", "8", "9", "/", "4", "5", "6", "*", "1", "2", "3", "-", "0", ".", "%", "+", "(", ")", "C", "="]

                    delegate: UiButton {
                        required property string modelData

                        width: Math.max(24, (scroll.width - 3 * Theme.spacing.smaller) / 4)
                        text: modelData
                        variant: modelData === "=" ? "primary" : "secondary"
                        tooltipText: i18n.tr("Key %1").arg(modelData)
                        accessibleName: i18n.tr("Key %1").arg(modelData)
                        onClicked: root.keyPress(modelData)
                    }
                }
            }
        }
    }
}
