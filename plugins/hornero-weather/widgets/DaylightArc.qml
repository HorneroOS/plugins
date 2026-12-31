import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Weather Daylight Arc widget: sunrise, sunset, day length, and
// visual daylight arc over the shared Weather and Time facades.
Item {
    id: root

    property string hostSurface: "desktop"
    property int hostAvailableWidth: 260
    property int hostAvailableHeight: 180
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: i18n.tr("Daylight")
    readonly property string widgetContext: root.sunTimesValid ? root.durationText(root.sunsetMinutes - root.sunriseMinutes) : ""

    implicitWidth: Math.max(160, hostAvailableWidth)
    implicitHeight: Math.max(120, hostAvailableHeight)

    Subscription {
        domain: "weather"
    }

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-weather"
    }

    function parseMinutes(value) {
        const match = /^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$/i.exec(String(value || "").trim());
        if (!match)
            return -1;
        let hours = Number(match[1]);
        const minutes = Number(match[2]);
        const marker = match[3] ? match[3].toUpperCase() : "";
        if (minutes > 59)
            return -1;
        if (marker) {
            if (hours < 1 || hours > 12)
                return -1;
            hours = marker === "AM" ? (hours === 12 ? 0 : hours) : (hours === 12 ? 12 : hours + 12);
        } else if (hours > 23) {
            return -1;
        }
        return hours * 60 + minutes;
    }

    readonly property int sunriseMinutes: parseMinutes(Weather.sunrise)
    readonly property int sunsetMinutes: parseMinutes(Weather.sunset)
    readonly property int nowMinutes: Time.hours * 60 + Time.minutes
    readonly property bool sunTimesValid: sunriseMinutes >= 0 && sunsetMinutes > sunriseMinutes
    readonly property real sunProgress: sunTimesValid ? Math.max(0, Math.min(1, (nowMinutes - sunriseMinutes) / (sunsetMinutes - sunriseMinutes))) : 0

    function durationText(totalMinutes) {
        if (totalMinutes < 0)
            return i18n.tr("Unavailable");
        return i18n.tr("%1 h %2 min").arg(String(Math.floor(totalMinutes / 60))).arg(String(totalMinutes % 60));
    }

    function nextEventText() {
        if (!sunTimesValid)
            return i18n.tr("Unavailable");
        if (nowMinutes < sunriseMinutes)
            return i18n.tr("Sunrise in %1").arg(durationText(sunriseMinutes - nowMinutes));
        if (nowMinutes < sunsetMinutes)
            return i18n.tr("Sunset in %1").arg(durationText(sunsetMinutes - nowMinutes));
        return i18n.tr("Unavailable today");
    }

    UiScrollArea {
        id: scroll

        anchors.fill: parent
        accessibleName: i18n.tr("Daylight arc")

        Column {
            width: scroll.width
            spacing: Theme.spacing.small

            UiState {
                visible: !Weather.locationConfigured || !Weather.ready || !root.sunTimesValid
                width: parent.width
                kind: !Weather.locationConfigured ? "empty" : (Weather.lastError || "").length > 0 ? "error" : "loading"
                message: !Weather.locationConfigured ? i18n.tr("No location set") : (Weather.lastError || "").length > 0 ? i18n.tr("Weather unavailable: %1").arg(Weather.lastError || "") : i18n.tr("Loading weather...")
            }

            Column {
                visible: Weather.locationConfigured && Weather.ready && root.sunTimesValid
                width: parent.width
                spacing: Theme.spacing.small

                Connections {
                    target: Theme

                    function onRevisionChanged() {
                        arcCanvas.requestPaint();
                    }
                }

                Canvas {
                    id: arcCanvas

                    readonly property real progress: root.sunProgress
                    readonly property string _personality: Theme.personality

                    width: parent.width
                    height: Math.max(48, Math.min(84, root.hostAvailableHeight * 0.42))

                    onProgressChanged: requestPaint()
                    on_PersonalityChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        if (width <= 20 || height <= 20)
                            return;
                        const padX = 12;
                        const baseY = height - 8;
                        const rx = (width - padX * 2) / 2;
                        const ry = Math.max(18, baseY - 10);
                        const cx = width / 2;

                        // Horizon rule
                        ctx.strokeStyle = String(Theme.palette.rule);
                        ctx.lineWidth = Theme.personalityMeta ? Math.max(1, Theme.personalityMeta.borderWidth) : 1;
                        ctx.beginPath();
                        ctx.moveTo(padX, baseY);
                        ctx.lineTo(width - padX, baseY);
                        ctx.stroke();

                        // Full daylight arc track
                        ctx.strokeStyle = String(Theme.palette.ruleStrong);
                        ctx.lineWidth = 2;
                        ctx.beginPath();
                        const steps = 40;
                        for (let i = 0; i <= steps; i++) {
                            const t = i / steps;
                            const angle = Math.PI * (1 - t);
                            const px = cx + Math.cos(angle) * rx;
                            const py = baseY - Math.sin(angle) * ry;
                            if (i === 0) ctx.moveTo(px, py);
                            else ctx.lineTo(px, py);
                        }
                        ctx.stroke();

                        // Elapsed daylight arc
                        const p = Math.max(0, Math.min(1, root.sunProgress));
                        if (p > 0) {
                            ctx.strokeStyle = String(Theme.palette.signal);
                            ctx.lineWidth = 3;
                            ctx.beginPath();
                            const doneSteps = Math.max(1, Math.round(steps * p));
                            for (let i = 0; i <= doneSteps; i++) {
                                const t = (i / doneSteps) * p;
                                const angle = Math.PI * (1 - t);
                                const px = cx + Math.cos(angle) * rx;
                                const py = baseY - Math.sin(angle) * ry;
                                if (i === 0) ctx.moveTo(px, py);
                                else ctx.lineTo(px, py);
                            }
                            ctx.stroke();
                        }

                        // Sun marker dot
                        const sunAngle = Math.PI * (1 - p);
                        const sx = cx + Math.cos(sunAngle) * rx;
                        const sy = baseY - Math.sin(sunAngle) * ry;
                        ctx.fillStyle = String(Theme.palette.signal);
                        ctx.beginPath();
                        ctx.arc(sx, sy, 5, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: Theme.spacing.small

                    UiDetailRow {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        glyph: "sun"
                        label: root.hostCompact ? "" : i18n.tr("Sunrise")
                        value: Weather.sunrise
                    }

                    UiDetailRow {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        glyph: "sunset"
                        label: root.hostCompact ? "" : i18n.tr("Sunset")
                        value: Weather.sunset
                    }
                }

                UiText {
                    width: parent.width
                    role: "caption"
                    elide: Text.ElideRight
                    text: i18n.tr("Next sun event") + ": " + root.nextEventText()
                }
            }
        }
    }
}
