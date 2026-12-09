.pragma library

// Pure launcher query evaluator for hornero-toolbox (`>toolbox <query>`).
// Mirrors the arithmetic, unit, base, colour, date, JSON, and text logic
// from Main.qml without processes, network I/O, or dynamic code execution.

// TOOLBOX-LAUNCHER-BEGIN
function tokenize(input) {
    var tokens = [];
    var i = 0;
    while (i < input.length) {
        var c = input[i];
        if (c === " " || c === "\t") { i++; continue; }
        if ((c >= "0" && c <= "9") || c === ".") {
            var j = i; var dots = 0;
            while (j < input.length && ((input[j] >= "0" && input[j] <= "9") || input[j] === ".")) {
                if (input[j] === ".") dots++;
                j++;
            }
            if (dots > 1) return null;
            var value = parseFloat(input.substring(i, j));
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
    var tokens = tokenize(input);
    if (!tokens || tokens.length === 0) return { "ok": false };
    var pos = 0;
    function peek() { return pos < tokens.length ? tokens[pos] : null; }
    function parseExpr() {
        var v = parseTerm();
        if (v === null) return null;
        while (peek() && (peek().type === "+" || peek().type === "-")) {
            var op = tokens[pos++].type;
            var r = parseTerm();
            if (r === null) return null;
            v = (op === "+") ? v + r : v - r;
        }
        return v;
    }
    function parseTerm() {
        var v = parseFactor();
        if (v === null) return null;
        while (peek() && (peek().type === "*" || peek().type === "/" || peek().type === "%")) {
            var op = tokens[pos++].type;
            var r = parseFactor();
            if (r === null) return null;
            if ((op === "/" || op === "%") && r === 0) return null;
            if (op === "*") v = v * r;
            else if (op === "/") v = v / r;
            else v = v % r;
        }
        return v;
    }
    function parseFactor() {
        var t = peek();
        if (!t) return null;
        if (t.type === "-") { pos++; var n = parseFactor(); return n === null ? null : -n; }
        if (t.type === "+") { pos++; return parseFactor(); }
        if (t.type === "(") {
            pos++;
            var inner = parseExpr();
            if (inner === null || !peek() || peek().type !== ")") return null;
            pos++;
            return inner;
        }
        if (t.type === "number") { pos++; return t.value; }
        return null;
    }
    var resultValue = parseExpr();
    if (resultValue === null || pos !== tokens.length || !isFinite(resultValue)) return { "ok": false };
    return { "ok": true, "value": resultValue };
}

function calcText(input) {
    var outcome = calculate(String(input));
    if (!outcome.ok) return { "ok": false, "text": "" };
    return { "ok": true, "text": String(Math.round(outcome.value * 10000000000) / 10000000000) };
}

function unitTable() {
    return {
        "length": { "mm": 0.001, "cm": 0.01, "m": 1, "km": 1000, "in": 0.0254, "ft": 0.3048, "yd": 0.9144, "mi": 1609.344 },
        "mass": { "g": 0.001, "kg": 1, "oz": 0.028349523125, "lb": 0.45359237 },
        "data": { "B": 1, "kB": 1000, "MB": 1000000, "GB": 1000000000, "KiB": 1024, "MiB": 1048576, "GiB": 1073741824 },
        "temperature": { "C": 1, "F": 1, "K": 1 }
    };
}

function resolveUnit(rawUnit) {
    var u = String(rawUnit || "").trim();
    var table = unitTable();
    var cats = Object.keys(table);
    var lower = u.toLowerCase();
    for (var i = 0; i < cats.length; i++) {
        var cat = cats[i];
        var keys = Object.keys(table[cat]);
        if (cat === "data") {
            for (var j = 0; j < keys.length; j++) {
                if (keys[j] === u) return { "category": cat, "unit": keys[j] };
            }
            for (var j2 = 0; j2 < keys.length; j2++) {
                if (keys[j2].toLowerCase() === lower) return { "category": cat, "unit": keys[j2] };
            }
        } else {
            for (var k = 0; k < keys.length; k++) {
                if (keys[k].toLowerCase() === lower) return { "category": cat, "unit": keys[k] };
            }
        }
    }
    return null;
}

function convertUnit(value, category, from, to) {
    var t = unitTable()[category];
    if (!t || t[from] === undefined || t[to] === undefined) return NaN;
    if (category === "temperature") {
        var c = from === "F" ? (value - 32) * 5 / 9 : from === "K" ? value - 273.15 : value;
        return to === "F" ? c * 9 / 5 + 32 : to === "K" ? c + 273.15 : c;
    }
    return value * t[from] / t[to];
}

function parseHex(t) {
    var m = /^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$/.exec(String(t).trim());
    if (!m) return null;
    var h = m[1];
    if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    return { "r": parseInt(h.substring(0, 2), 16), "g": parseInt(h.substring(2, 4), 16), "b": parseInt(h.substring(4, 6), 16) };
}

function toHex(r, g, b) {
    function h(v) { var s = v.toString(16).toUpperCase(); return s.length === 1 ? "0" + s : s; }
    return "#" + h(r) + h(g) + h(b);
}

function toHsl(r, g, b) {
    var rn = r / 255, gn = g / 255, bn = b / 255;
    var mx = Math.max(rn, gn, bn), mn = Math.min(rn, gn, bn), l = (mx + mn) / 2, d = mx - mn;
    var h = 0, s = 0;
    if (d !== 0) {
        s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
        if (mx === rn) h = (gn - bn) / d + (gn < bn ? 6 : 0);
        else if (mx === gn) h = (bn - rn) / d + 2;
        else h = (rn - gn) / d + 4;
        h *= 60;
    }
    return { "h": Math.round(h), "s": Math.round(s * 100), "l": Math.round(l * 100) };
}

function luminance(r, g, b) {
    function ch(v) { var c = v / 255; return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); }
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b);
}

function contrast(l1, l2) {
    var a = Math.max(l1, l2), b = Math.min(l1, l2);
    return (a + 0.05) / (b + 0.05);
}

function parseDate(t) {
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(t).trim());
    if (!m) return null;
    var y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
    var dt = new Date(Date.UTC(y, mo - 1, d));
    if (dt.getUTCFullYear() !== y || dt.getUTCMonth() !== mo - 1 || dt.getUTCDate() !== d) return null;
    return dt;
}

function fmtDate(dt) {
    function p(v) { return v < 10 ? "0" + v : String(v); }
    return dt.getUTCFullYear() + "-" + p(dt.getUTCMonth() + 1) + "-" + p(dt.getUTCDate());
}

function transformText(t, mode) {
    if (mode === "uppercase") return t.toUpperCase();
    if (mode === "lowercase") return t.toLowerCase();
    if (mode === "reverse") { var s = ""; for (var i = t.length - 1; i >= 0; i--) s += t[i]; return s; }
    var lower = t.toLowerCase(); var out = ""; var cap = true;
    for (var k = 0; k < lower.length; k++) { var ch = lower[k]; out += cap ? ch.toUpperCase() : ch; cap = (ch === " " || ch === "\t" || ch === "\n"); }
    return out;
}

function formatBaseRows(n, uppercaseHex) {
    if (!isFinite(n) || Math.abs(n) > Number.MAX_SAFE_INTEGER || Math.floor(n) !== n)
        return [];
    var sign = n < 0 ? "-" : "";
    var a = Math.abs(n);
    var hex = a.toString(16);
    if (uppercaseHex !== false) hex = hex.toUpperCase();
    return [
        { "kind": "base", "text": String(n), "title": "DEC " + String(n), "glyph": "tools" },
        { "kind": "base", "text": sign + "0x" + hex, "title": "HEX " + sign + hex, "glyph": "tools" },
        { "kind": "base", "text": sign + a.toString(2), "title": "BIN " + sign + a.toString(2), "glyph": "tools" },
        { "kind": "base", "text": sign + a.toString(8), "title": "OCT " + sign + a.toString(8), "glyph": "tools" }
    ];
}

function evaluateQuery(rawQuery, precision, uppercaseHex, indentSpaces) {
    var q = String(rawQuery || "").trim();
    if (q === "")
        return [];
    var prec = (precision === undefined || precision === null || !isFinite(Number(precision))) ? 6 : Math.max(0, Math.min(10, Math.floor(Number(precision))));
    var indent = (indentSpaces === undefined || indentSpaces === null || !isFinite(Number(indentSpaces))) ? 2 : Math.max(0, Math.min(8, Math.floor(Number(indentSpaces))));

    // 1. Hex colour (#RGB or #RRGGBB)
    var rgb = parseHex(q);
    if (rgb) {
        var normHex = toHex(rgb.r, rgb.g, rgb.b);
        var hsl = toHsl(rgb.r, rgb.g, rgb.b);
        var lum = luminance(rgb.r, rgb.g, rgb.b);
        var cWhite = contrast(1, lum).toFixed(2) + " : 1";
        var cBlack = contrast(0, lum).toFixed(2) + " : 1";
        var rgbStr = "rgb(" + rgb.r + ", " + rgb.g + ", " + rgb.b + ")";
        var hslStr = "hsl(" + hsl.h + ", " + hsl.s + "%, " + hsl.l + "%)";
        return [
            { "kind": "colour", "text": normHex, "title": normHex + " · white " + cWhite + " · black " + cBlack, "glyph": "palette" },
            { "kind": "colour", "text": rgbStr, "title": rgbStr, "glyph": "palette" },
            { "kind": "colour", "text": hslStr, "title": hslStr, "glyph": "palette" }
        ];
    }

    // 2. Date math (YYYY-MM-DD to YYYY-MM-DD | YYYY-MM-DD +/- N)
    var dateRange = /^(\d{4}-\d{2}-\d{2})\s+(?:to|->|-|\.\.)\s+(\d{4}-\d{2}-\d{2})$/i.exec(q);
    if (dateRange) {
        var da = parseDate(dateRange[1]);
        var db = parseDate(dateRange[2]);
        if (da && db) {
            var diff = Math.round((db.getTime() - da.getTime()) / 86400000);
            return [{ "kind": "dates", "text": String(diff), "title": String(diff) + " days (" + dateRange[1] + " → " + dateRange[2] + ")", "glyph": "calendar" }];
        }
    }
    var dateAdd = /^(\d{4}-\d{2}-\d{2})\s*([+-])\s*(\d+)$/.exec(q);
    if (dateAdd) {
        var baseDt = parseDate(dateAdd[1]);
        var delta = Number(dateAdd[3]) * (dateAdd[2] === "-" ? -1 : 1);
        if (baseDt && isFinite(delta)) {
            var outDt = fmtDate(new Date(baseDt.getTime() + delta * 86400000));
            return [{ "kind": "dates", "text": outDt, "title": outDt, "glyph": "calendar" }];
        }
    }

    // 3. Unit conversion (<num> <from> to|in <to>)
    var unitMatch = /^(-?[0-9]+(?:\.[0-9]+)?)\s*([A-Za-z]+)\s+(?:to|in|->)\s+([A-Za-z]+)$/i.exec(q);
    if (unitMatch) {
        var uVal = Number(unitMatch[1]);
        var uFrom = resolveUnit(unitMatch[2]);
        var uTo = resolveUnit(unitMatch[3]);
        if (isFinite(uVal) && uFrom && uTo && uFrom.category === uTo.category) {
            var uRes = convertUnit(uVal, uFrom.category, uFrom.unit, uTo.unit);
            if (isFinite(uRes)) {
                var factor = Math.pow(10, prec);
                var rounded = String(Math.round(uRes * factor) / factor);
                return [{
                    "kind": "units",
                    "text": rounded + " " + uTo.unit,
                    "title": unitMatch[1] + " " + uFrom.unit + " = " + rounded + " " + uTo.unit,
                    "glyph": "arrows-exchange"
                }];
            }
        }
    }

    // 4. Prefixed number bases (0x / 0b / 0o / base N)
    var hexMatch = /^(-?)0x([0-9A-Fa-f]+)$/i.exec(q);
    if (hexMatch) {
        var hVal = parseInt(hexMatch[2], 16) * (hexMatch[1] === "-" ? -1 : 1);
        return formatBaseRows(hVal, uppercaseHex);
    }
    var binMatch = /^(-?)0b([01]+)$/i.exec(q);
    if (binMatch) {
        var bVal = parseInt(binMatch[2], 2) * (binMatch[1] === "-" ? -1 : 1);
        return formatBaseRows(bVal, uppercaseHex);
    }
    var octMatch = /^(-?)0o([0-7]+)$/i.exec(q);
    if (octMatch) {
        var oVal = parseInt(octMatch[2], 8) * (octMatch[1] === "-" ? -1 : 1);
        return formatBaseRows(oVal, uppercaseHex);
    }
    var baseDecMatch = /^base\s+(-?[0-9]+)$/i.exec(q);
    if (baseDecMatch) {
        return formatBaseRows(Number(baseDecMatch[1]), uppercaseHex);
    }

    // 5. JSON format & minify (when input starts with { or [)
    if (q.charAt(0) === "{" || q.charAt(0) === "[") {
        try {
            var parsedJson = JSON.parse(q);
            var minified = JSON.stringify(parsedJson);
            var pretty = JSON.stringify(parsedJson, null, indent);
            return [
                { "kind": "json", "text": minified, "title": minified, "glyph": "code" },
                { "kind": "json", "text": pretty, "title": "JSON formatted (" + indent + " spaces)", "glyph": "code" }
            ];
        } catch (e) {
            return [];
        }
    }

    // 6. Explicit text transforms (upper / lower / title / reverse / count)
    var textCmd = /^(upper|lower|title|reverse|count)\s+(.+)$/i.exec(q);
    if (textCmd) {
        var cmd = textCmd[1].toLowerCase();
        var body = textCmd[2];
        if (cmd === "count") {
            var words = body.trim() === "" ? 0 : body.trim().split(/\s+/).length;
            var summary = body.length + " chars, " + words + " words";
            return [{ "kind": "text", "text": summary, "title": summary, "glyph": "typography" }];
        }
        var mode = cmd === "upper" ? "uppercase" : cmd === "lower" ? "lowercase" : cmd;
        var out = transformText(body, mode);
        return [{ "kind": "text", "text": out, "title": out, "glyph": "typography" }];
    }

    // 7. Plain integer -> calculator or base conversions
    if (/^-?[0-9]+$/.test(q)) {
        return formatBaseRows(Number(q), uppercaseHex);
    }

    // 8. Arithmetic expression
    var calc = calcText(q);
    if (calc.ok) {
        return [{ "kind": "calculator", "text": calc.text, "title": q + " = " + calc.text, "glyph": "calculator" }];
    }

    return [];
}
// TOOLBOX-LAUNCHER-END
