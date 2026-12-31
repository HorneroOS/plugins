import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Toolbox Colour & Contrast widget: per-instance foreground/background
// hex contrast checker, RGB/HSL readout, and WCAG AA/AAA status.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 280
    property int hostAvailableHeight: 250
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Colour & Contrast")
    readonly property string widgetContext: root.pairRatio > 0 ? root.pairRatio.toFixed(2) + " : 1" : ""

    property bool loading: true
    readonly property var fgRgb: root.parseHex(fgInput.text)
    readonly property var bgRgb: root.parseHex(bgInput.text)
    readonly property var fgHsl: fgRgb ? root.toHsl(fgRgb.r, fgRgb.g, fgRgb.b) : null
    readonly property real fgLum: fgRgb ? root.luminance(fgRgb.r, fgRgb.g, fgRgb.b) : 0
    readonly property real bgLum: bgRgb ? root.luminance(bgRgb.r, bgRgb.g, bgRgb.b) : 0
    readonly property real pairRatio: (fgRgb && bgRgb) ? root.contrast(fgLum, bgLum) : 0

    implicitWidth: Math.max(180, hostAvailableWidth)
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

    function parseHex(t) {
        const m = /^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$/.exec(String(t).trim());
        if (!m) return null;
        let h = m[1];
        if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
        return {
            "r": parseInt(h.substring(0, 2), 16),
            "g": parseInt(h.substring(2, 4), 16),
            "b": parseInt(h.substring(4, 6), 16)
        };
    }

    function toHsl(r, g, b) {
        const rn = r / 255, gn = g / 255, bn = b / 255;
        const mx = Math.max(rn, gn, bn), mn = Math.min(rn, gn, bn);
        const l = (mx + mn) / 2, d = mx - mn;
        let h = 0, s = 0;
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
        function ch(v) {
            const c = v / 255;
            return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        }
        return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b);
    }

    function contrast(l1, l2) {
        const a = Math.max(l1, l2), b = Math.min(l1, l2);
        return (a + 0.05) / (b + 0.05);
    }

    Component.onCompleted: {
        root.loading = true;
        fgInput.text = String(pluginSettings.value("fgHex", sharedSettings.value("defaultHex", String(Theme.palette.signal).toUpperCase())));
        bgInput.text = String(pluginSettings.value("bgHex", String(Theme.palette.ground).toUpperCase()));
        root.loading = false;
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Colour & Contrast")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            Row {
                width: parent.width
                spacing: Theme.spacing.small

                UiTextField {
                    id: fgInput

                    width: (parent.width - parent.spacing) / 2
                    mono: true
                    placeholderText: "#RRGGBB"
                    tooltipText: i18n.tr("Foreground hex colour")
                    accessibleName: i18n.tr("Foreground hex colour")
                    onTextChanged: {
                        if (!root.loading && root.parseHex(text))
                            pluginSettings.setValue("fgHex", text.trim());
                    }
                }

                UiTextField {
                    id: bgInput

                    width: (parent.width - parent.spacing) / 2
                    mono: true
                    placeholderText: "#RRGGBB"
                    tooltipText: i18n.tr("Background hex colour")
                    accessibleName: i18n.tr("Background hex colour")
                    onTextChanged: {
                        if (!root.loading && root.parseHex(text))
                            pluginSettings.setValue("bgHex", text.trim());
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 48
                radius: Theme.personalityMeta ? Theme.personalityMeta.cardRadius : Theme.rounding.small
                border.width: 1
                border.color: Theme.palette.ruleStrong
                color: root.bgRgb ? Qt.rgba(root.bgRgb.r / 255, root.bgRgb.g / 255, root.bgRgb.b / 255, 1) : Theme.palette.sunken

                Text {
                    anchors.centerIn: parent
                    text: root.fgRgb && root.bgRgb ? i18n.tr("Sample Aa") : i18n.tr("Use #RGB or #RRGGBB.")
                    font.family: Theme.font.family.sans
                    font.pointSize: Theme.font.size.normal
                    font.weight: Font.Medium
                    color: root.fgRgb ? Qt.rgba(root.fgRgb.r / 255, root.fgRgb.g / 255, root.fgRgb.b / 255, 1) : Theme.palette.inkMuted
                }
            }

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiMetric {
                    Layout.fillWidth: true
                    size: "value"
                    label: i18n.tr("Contrast ratio")
                    value: root.pairRatio > 0 ? root.pairRatio.toFixed(2) + " : 1" : ""
                    available: root.pairRatio > 0
                }

                UiChip {
                    visible: root.pairRatio > 0
                    text: root.pairRatio >= 7 ? "AAA" : root.pairRatio >= 4.5 ? "AA" : root.pairRatio >= 3 ? "AA Large" : i18n.tr("Fail")
                    tone: root.pairRatio >= 4.5 ? "phosphor" : root.pairRatio >= 3 ? "cue" : "alert"
                }
            }

            UiDetailRow {
                width: parent.width
                label: "RGB"
                value: root.fgRgb ? root.fgRgb.r + ", " + root.fgRgb.g + ", " + root.fgRgb.b : ""
                available: !!root.fgRgb
            }

            UiDetailRow {
                width: parent.width
                label: "HSL"
                value: root.fgHsl ? root.fgHsl.h + ", " + root.fgHsl.s + "%, " + root.fgHsl.l + "%" : ""
                available: !!root.fgHsl
            }
        }
    }
}
