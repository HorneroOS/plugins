import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Elsewhen Overlap Timeline widget: per-instance team timezone
// overlap bar with hour scrubbing and working-hour highlights.
Item {
    id: root

    property string hostSurface: "desktop"
    property string hostInstanceId: ""
    property int hostAvailableWidth: 360
    property int hostAvailableHeight: 280
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property string widgetTitle: root.timelineTitle.trim().length > 0 ? root.timelineTitle.trim() : i18n.tr("Team Overlap")
    readonly property string widgetContext: root.shiftLabel().toUpperCase()

    readonly property bool twentyFourHour: pluginSettings.value("twentyFourHour", true) !== false
    readonly property int workStartHour: Math.max(0, Math.min(23, Number(pluginSettings.value("workStartHour", 9)) || 9))
    readonly property int workEndHour: Math.max(1, Math.min(24, Number(pluginSettings.value("workEndHour", 18)) || 18))
    readonly property bool showOffHours: pluginSettings.value("showOffHours", true) !== false

    property int offsetMinutes: 0
    property string timelineTitle: ""
    property bool loading: true

    readonly property var targetDate: new Date(Time.date.getTime() + offsetMinutes * 60000)

    readonly property var zones: [
        { "key": "utc", "name": "UTC", "stdMin": 0, "dstMin": 0, "rule": "fixed" },
        { "key": "los-angeles", "name": "Los Angeles", "stdMin": -480, "dstMin": -420, "rule": "us" },
        { "key": "new-york", "name": "New York", "stdMin": -300, "dstMin": -240, "rule": "us" },
        { "key": "buenos-aires", "name": "Buenos Aires", "stdMin": -180, "dstMin": -180, "rule": "fixed" },
        { "key": "london", "name": "London", "stdMin": 0, "dstMin": 60, "rule": "eu" },
        { "key": "madrid", "name": "Madrid", "stdMin": 60, "dstMin": 120, "rule": "eu" },
        { "key": "new-delhi", "name": "New Delhi", "stdMin": 330, "dstMin": 330, "rule": "fixed" },
        { "key": "tokyo", "name": "Tokyo", "stdMin": 540, "dstMin": 540, "rule": "fixed" }
    ]

    implicitWidth: Math.max(220, hostAvailableWidth)
    implicitHeight: Math.max(160, hostAvailableHeight)

    Subscription {
        domain: "time"
    }

    Translations {
        id: i18n

        pluginId: "hornero-elsewhen"
    }

    Settings {
        id: pluginSettings

        pluginId: "hornero-elsewhen"
        instanceId: root.hostInstanceId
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
        return false;
    }

    function zonedParts(date, zone) {
        const eff = isDst(date, zone) ? zone.dstMin : zone.stdMin;
        const shifted = new Date(date.getTime() + eff * 60000);
        return {
            "offsetMin": eff,
            "dst": eff !== zone.stdMin,
            "hours": shifted.getUTCHours(),
            "minutes": shifted.getUTCMinutes()
        };
    }

    function pad2(n) {
        return (n < 10 ? "0" : "") + n;
    }

    function fmtHm(hours, minutes) {
        if (root.twentyFourHour)
            return pad2(hours) + ":" + pad2(minutes);
        const suffix = hours < 12 ? i18n.tr("AM") : i18n.tr("PM");
        const h12 = ((hours + 11) % 12) + 1;
        return h12 + ":" + pad2(minutes) + " " + suffix;
    }

    function offsetLabel(minutes) {
        const sign = minutes < 0 ? "-" : "+";
        const absMin = Math.abs(minutes);
        return "UTC" + sign + pad2(Math.floor(absMin / 60)) + ":" + pad2(absMin % 60);
    }

    function inWorkHours(hours) {
        return hours >= root.workStartHour && hours < root.workEndHour;
    }

    function shiftLabel() {
        if (root.offsetMinutes === 0)
            return i18n.tr("Now");
        const sign = root.offsetMinutes > 0 ? "+" : "-";
        const abs = Math.abs(root.offsetMinutes);
        const h = Math.floor(abs / 60);
        const m = abs % 60;
        return sign + h + "h" + (m > 0 ? " " + m + "m" : "");
    }

    function setOffset(minutes: int): void {
        const clamped = Math.max(-720, Math.min(720, Math.round(minutes)));
        root.offsetMinutes = clamped;
        pluginSettings.setValue("timelineOffset", clamped);
    }

    Component.onCompleted: {
        root.loading = true;
        const storedOff = Number(pluginSettings.value("timelineOffset", 0));
        root.offsetMinutes = isFinite(storedOff) ? Math.max(-720, Math.min(720, Math.round(storedOff))) : 0;
        root.timelineTitle = String(pluginSettings.value("timelineTitle", "") || "");
        titleField.text = root.timelineTitle;
        root.loading = false;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.small

        UiTextField {
            id: titleField

            visible: !root.hostCompact
            Layout.fillWidth: true
            placeholderText: i18n.tr("Team name...")
            tooltipText: i18n.tr("Optional label for this overlap timeline")
            accessibleName: i18n.tr("Timeline label")
            onTextChanged: {
                if (!root.loading) {
                    root.timelineTitle = text.substring(0, 48);
                    pluginSettings.setValue("timelineTitle", root.timelineTitle);
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.smaller

            UiButton {
                variant: "quiet"
                text: i18n.tr("-1h")
                tooltipText: i18n.tr("Shift comparison one hour earlier")
                accessibleName: i18n.tr("Shift comparison one hour earlier")
                onClicked: root.setOffset(root.offsetMinutes - 60)
            }

            UiButton {
                Layout.fillWidth: true
                variant: root.offsetMinutes === 0 ? "quiet" : "primary"
                text: root.shiftLabel()
                tooltipText: i18n.tr("Reset comparison to current time")
                accessibleName: i18n.tr("Reset comparison to current time")
                onClicked: root.setOffset(0)
            }

            UiButton {
                variant: "quiet"
                text: i18n.tr("+1h")
                tooltipText: i18n.tr("Shift comparison one hour later")
                accessibleName: i18n.tr("Shift comparison one hour later")
                onClicked: root.setOffset(root.offsetMinutes + 60)
            }
        }

        UiSlider {
            Layout.fillWidth: true
            from: -720
            to: 720
            stepSize: 30
            value: root.offsetMinutes
            tooltipText: i18n.tr("Scrub hours forward or back")
            accessibleName: i18n.tr("Hour offset scrubber")
            onMoved: root.setOffset(value)
        }

        UiScrollArea {
            id: scroll

            Layout.fillWidth: true
            Layout.fillHeight: true
            accessibleName: i18n.tr("Team timezone overlap")

            Column {
                width: scroll.width
                spacing: Theme.spacing.small

                Repeater {
                    model: root.zones

                    delegate: UiWell {
                        required property var modelData

                        readonly property var parts: root.zonedParts(root.targetDate, modelData)
                        readonly property bool working: root.inWorkHours(parts.hours)

                        visible: root.showOffHours || working
                        width: scroll.width
                        padding: Theme.padding.smaller

                        Column {
                            width: parent.width
                            spacing: 4

                            RowLayout {
                                width: parent.width
                                spacing: Theme.spacing.small

                                UiText {
                                    Layout.fillWidth: true
                                    role: "body"
                                    elide: Text.ElideRight
                                    text: root.hostCompact ? modelData.name : (modelData.name + " · " + root.offsetLabel(parts.offsetMin))
                                }

                                UiText {
                                    role: "value"
                                    text: root.fmtHm(parts.hours, parts.minutes)
                                }

                                UiChip {
                                    text: working ? i18n.tr("WORK") : i18n.tr("OFF")
                                    tone: working ? "phosphor" : "neutral"
                                }
                            }

                            // 24h overlap bar showing working hours and active cursor
                            Rectangle {
                                width: parent.width
                                height: 4
                                radius: Theme.personalityMeta ? Math.min(height / 2, Theme.personalityMeta.chipRadius) : Math.min(height / 2, Theme.rounding.small)
                                color: Theme.palette.rule

                                Rectangle {
                                    readonly property real startFrac: root.workStartHour / 24
                                    readonly property real endFrac: Math.max(startFrac, root.workEndHour / 24)

                                    x: parent.width * startFrac
                                    width: Math.max(2, parent.width * (endFrac - startFrac))
                                    height: parent.height
                                    radius: Theme.personalityMeta ? Math.min(height / 2, Theme.personalityMeta.chipRadius) : Math.min(height / 2, Theme.rounding.small)
                                    color: working ? Theme.palette.phosphor : Theme.palette.inkFaint
                                }

                                Rectangle {
                                    x: Math.max(0, Math.min(parent.width - 4, parent.width * ((parts.hours + parts.minutes / 60) / 24) - 2))
                                    y: -1
                                    width: 4
                                    height: 6
                                    radius: Theme.personalityMeta ? Math.min(width / 2, Theme.personalityMeta.chipRadius) : Math.min(width / 2, Theme.rounding.small)
                                    color: Theme.palette.signal
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
