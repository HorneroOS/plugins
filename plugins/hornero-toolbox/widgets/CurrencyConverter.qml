import QtQuick
import Hornero.PluginKit

// Hornero Toolbox Currency Converter widget: per-instance currency pair
// and amount with shared offline-graceful daily ECB cache.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 280
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Currency")
    readonly property string widgetContext: root.codes[root.fromIdx] + " → " + root.codes[root.toIdx]

    readonly property var codes: ["USD", "EUR", "GBP", "JPY", "CAD", "AUD", "CHF", "CNY", "BRL", "MXN", "INR", "KRW"]
    readonly property int precision: Math.max(0, Math.min(10, Number(sharedSettings.value("precision", 6)) || 0))

    property bool fetching: false
    property string fetchError: ""
    property double clockNowMs: Date.now()
    property string cacheRaw: String(sharedSettings.value("currencyCache", ""))
    readonly property var cache: root.parseCurrencyCache(cacheRaw, root.clockNowMs)
    property int fromIdx: 0
    property int toIdx: 1
    property bool loading: true

    implicitWidth: Math.max(190, hostAvailableWidth)
    implicitHeight: Math.max(160, hostAvailableHeight)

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

    function parseCurrencyCache(raw, nowMs) {
        if (!raw || typeof raw !== "string" || raw.trim() === "")
            return { "ok": false, "date": "", "fetchedAtMs": 0, "stale": false, "rates": null };
        try {
            const obj = JSON.parse(raw);
            if (!obj || typeof obj !== "object" || !obj.rates || typeof obj.rates !== "object")
                return { "ok": false, "date": "", "fetchedAtMs": 0, "stale": false, "rates": null };
            const rates = Object.assign({ "EUR": 1 }, obj.rates);
            const fetchedAt = Number(obj.fetchedAtMs || 0);
            const age = isFinite(fetchedAt) && fetchedAt > 0 ? Math.max(0, nowMs - fetchedAt) : 86400001;
            return {
                "ok": true,
                "date": String(obj.date || ""),
                "fetchedAtMs": fetchedAt,
                "stale": age > 86400000,
                "rates": rates
            };
        } catch (e) {
            return { "ok": false, "date": "", "fetchedAtMs": 0, "stale": false, "rates": null };
        }
    }

    function convertCurrencyText(amountText, fromCode, toCode, rates, precision) {
        if (!rates || typeof rates !== "object")
            return { "ok": false, "text": "" };
        const s = String(amountText).trim();
        const val = Number(s);
        const rf = Number(rates[fromCode]);
        const rt = Number(rates[toCode]);
        if (s === "" || !isFinite(val) || !isFinite(rf) || !isFinite(rt) || rf <= 0)
            return { "ok": false, "text": "" };
        const res = val * (rt / rf);
        if (!isFinite(res))
            return { "ok": false, "text": "" };
        const p = (precision === undefined || precision === null || !isFinite(Number(precision))) ? 2 : Math.max(0, Math.min(6, Math.floor(Number(precision))));
        const factor = Math.pow(10, p);
        return { "ok": true, "text": String(Math.round(res * factor) / factor) + " " + toCode };
    }

    function refreshRates() {
        if (root.fetching)
            return;
        root.fetching = true;
        root.fetchError = "";
        const req = new XMLHttpRequest();
        req.open("GET", "https://api.frankfurter.app/latest?from=EUR&to=USD,GBP,JPY,CAD,AUD,CHF,CNY,BRL,MXN,INR,KRW");
        req.onreadystatechange = () => {
            if (req.readyState !== XMLHttpRequest.DONE)
                return;
            root.fetching = false;
            if (req.status >= 200 && req.status < 300) {
                try {
                    const data = JSON.parse(req.responseText);
                    if (data && data.rates && typeof data.rates === "object") {
                        const payload = JSON.stringify({
                            "date": String(data.date || ""),
                            "fetchedAtMs": Date.now(),
                            "rates": Object.assign({ "EUR": 1 }, data.rates)
                        });
                        root.clockNowMs = Date.now();
                        root.cacheRaw = payload;
                        sharedSettings.setValue("currencyCache", payload);
                        return;
                    }
                } catch (e) {
                }
            }
            root.fetchError = i18n.tr("Could not reach api.frankfurter.app; keeping any cached rates.");
        };
        req.send();
    }

    Component.onCompleted: {
        root.loading = true;
        const fromCode = String(pluginSettings.value("currencyFrom", "USD"));
        const toCode = String(pluginSettings.value("currencyTo", "EUR"));
        const amt = String(pluginSettings.value("currencyAmount", "100"));
        const fi = root.codes.indexOf(fromCode);
        const ti = root.codes.indexOf(toCode);
        root.fromIdx = fi >= 0 ? fi : 0;
        root.toIdx = ti >= 0 ? ti : 1;
        currAmount.text = amt;
        root.loading = false;
    }

    Connections {
        target: sharedSettings

        function onChanged(key, value) {
            if (key === "currencyCache")
                root.cacheRaw = String(sharedSettings.value("currencyCache", ""));
        }
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.visible && root.cache.ok && !root.cache.stale && Theme.experience !== "gaming"
        onTriggered: root.clockNowMs = Date.now()
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Currency")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiTextField {
                id: currAmount

                width: parent.width
                mono: true
                text: "100"
                placeholderText: i18n.tr("Amount")
                tooltipText: i18n.tr("Amount to convert")
                accessibleName: i18n.tr("Currency amount")
                onTextChanged: {
                    if (!root.loading)
                        pluginSettings.setValue("currencyAmount", text.substring(0, 32));
                }
            }

            Row {
                width: parent.width
                spacing: Theme.spacing.small

                UiComboBox {
                    width: (parent.width - parent.spacing) / 2
                    model: root.codes
                    currentIndex: root.fromIdx
                    tooltipText: i18n.tr("From currency")
                    accessibleName: i18n.tr("From currency")
                    onActivated: {
                        root.fromIdx = currentIndex;
                        pluginSettings.setValue("currencyFrom", root.codes[currentIndex]);
                    }
                }

                UiComboBox {
                    width: (parent.width - parent.spacing) / 2
                    model: root.codes
                    currentIndex: root.toIdx
                    tooltipText: i18n.tr("To currency")
                    accessibleName: i18n.tr("To currency")
                    onActivated: {
                        root.toIdx = currentIndex;
                        pluginSettings.setValue("currencyTo", root.codes[currentIndex]);
                    }
                }
            }

            UiMetric {
                width: parent.width
                size: root.hostCompact ? "value" : "readout"
                label: i18n.tr("RESULT")
                readonly property var conv: root.convertCurrencyText(currAmount.text, root.codes[root.fromIdx], root.codes[root.toIdx], root.cache.rates, Math.min(4, root.precision))
                value: conv.ok ? conv.text : ""
                available: conv.ok
            }

            UiState {
                visible: !root.cache.ok && !root.fetching
                width: parent.width
                kind: "empty"
                message: i18n.tr("No exchange rates cached yet. Click Refresh rates to fetch daily ECB rates.")
            }

            UiButton {
                width: parent.width
                glyph: "refresh"
                variant: "secondary"
                enabled: !root.fetching
                text: root.fetching ? i18n.tr("Refreshing…") : i18n.tr("Refresh rates")
                tooltipText: i18n.tr("Fetch daily exchange rates from api.frankfurter.app")
                accessibleName: i18n.tr("Refresh exchange rates")
                onClicked: root.refreshRates()
            }

            UiText {
                visible: root.fetchError.length > 0
                width: parent.width
                role: "caption"
                color: Theme.palette.alert
                text: root.fetchError
            }
        }
    }
}
