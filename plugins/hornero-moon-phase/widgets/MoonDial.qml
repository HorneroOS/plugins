pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit
import "../MoonUtils.js" as MoonUtils

Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 320
    property int hostAvailableHeight: 240
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""
    property string hostScreenName: ""

    readonly property string widgetTitle: i18n.tr("Moon Dial")
    readonly property string widgetContext: i18n.tr("Approximate")

    readonly property int contentWidth: hostAvailableWidth > 0 ? hostAvailableWidth : 280
    readonly property int contentHeight: hostAvailableHeight > 0 ? hostAvailableHeight : 170
    readonly property bool compactMode: hostCompact || hostVariant === "compact" || contentWidth < 210

    implicitWidth: contentWidth
    implicitHeight: row.implicitHeight

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-moon-phase"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-moon-phase"
    }

    readonly property bool showIllumination: pluginSettings.value("showIllumination", true) !== false
    readonly property string dataDensity: {
        const value = String(pluginSettings.value("dataDensity", "standard"));
        return (value === "compact" || value === "detailed") ? value : "standard";
    }
    readonly property bool southern: pluginSettings.value("hemisphere", "north") === "south"
    readonly property bool compactDensity: dataDensity === "compact" || root.compactMode

    property real ageDays: MoonUtils.computeAgeDays(Time.date)
    readonly property real illumination: MoonUtils.illumination(ageDays)
    readonly property int phaseIndex: MoonUtils.phaseIndex(ageDays)
    readonly property bool waxing: MoonUtils.isWaxing(ageDays)
    readonly property int discSize: Math.max(56, Math.min(112, Math.round(Math.min(contentHeight - 8, contentWidth * 0.36) * Math.max(0.85, Math.min(1.3, hostScale)))))
    readonly property string _personality: Theme.personality ? String(Theme.personality) : ""

    function phaseName() {
        switch (phaseIndex) {
        case 0:
            return i18n.tr("New Moon");
        case 1:
            return i18n.tr("Waxing Crescent");
        case 2:
            return i18n.tr("First Quarter");
        case 3:
            return i18n.tr("Waxing Gibbous");
        case 4:
            return i18n.tr("Full Moon");
        case 5:
            return i18n.tr("Waning Gibbous");
        case 6:
            return i18n.tr("Last Quarter");
        default:
            return i18n.tr("Waning Crescent");
        }
    }

    function refresh() {
        ageDays = MoonUtils.computeAgeDays(Time.date);
    }

    Component.onCompleted: refresh()
    onVisibleChanged: if (visible)
        refresh()

    Connections {
        target: Time

        function onHoursChanged() {
            root.refresh();
        }
    }

    Connections {
        target: Theme

        function onRevisionChanged() {
            disc.requestPaint();
        }
    }

    onIlluminationChanged: disc.requestPaint()
    onWaxingChanged: disc.requestPaint()
    onSouthernChanged: disc.requestPaint()
    on_PersonalityChanged: disc.requestPaint()
    onDiscSizeChanged: disc.requestPaint()

    Row {
        id: row

        width: root.contentWidth
        spacing: Theme.spacing.normal

        Canvas {
            id: disc

            anchors.verticalCenter: parent.verticalCenter
            width: root.discSize
            height: root.discSize
            Accessible.name: i18n.tr("Moon phase %1, approximately %2 percent illuminated").arg(root.phaseName()).arg(String(Math.round(root.illumination * 100)))
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const r = width / 2 - 1;
                const cx = width / 2;
                const cy = height / 2;
                ctx.fillStyle = Theme.palette.sunken;
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, 2 * Math.PI);
                ctx.fill();
                const f = root.illumination;
                const k = 1 - 2 * f;
                ctx.fillStyle = Theme.palette.ink;
                for (let y = -r; y <= r; y++) {
                    const w = Math.sqrt(Math.max(0, r * r - y * y));
                    const t = w * k;
                    const litRight = root.waxing !== root.southern;
                    const x0 = litRight ? t : -w;
                    const x1 = litRight ? w : -t;
                    if (x1 > x0)
                        ctx.fillRect(cx + x0, cy + y, x1 - x0, 1);
                }
                ctx.strokeStyle = Theme.palette.ruleStrong;
                ctx.lineWidth = Theme.personalityMeta ? Math.max(1, Theme.personalityMeta.borderWidth) : 1;
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, 2 * Math.PI);
                ctx.stroke();
            }
            Component.onCompleted: requestPaint()
        }

        Column {
            width: Math.max(72, root.contentWidth - root.discSize - Theme.spacing.normal)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            UiText {
                width: parent.width
                role: "subtitle"
                elide: Text.ElideRight
                text: root.phaseName()
            }

            UiText {
                visible: root.showIllumination
                width: parent.width
                role: root.compactDensity ? "value" : "readout"
                text: "~" + String(Math.round(root.illumination * 100)) + " %"
            }

            UiText {
                visible: root.showIllumination && !root.compactDensity
                width: parent.width
                role: "caption"
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                text: i18n.tr("Illumination (approximate)")
            }
        }
    }
}
