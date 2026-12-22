import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Gaming Readiness (bar surface): compact bar status indicator and
// popover showing GameMode, Gamescope, MangoHud, active SCX/power profile,
// kernel/EAC readiness summary, connected controllers, and Gaming mode toggle.
// Zero overlays, zero notifications, zero process/memory injection, zero
// fabricated FPS/latency metrics, and zero background polling in Gaming mode or while hidden.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "top"
    property string hostSurface: "bar"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    implicitWidth: indicator.implicitWidth
    implicitHeight: indicator.implicitHeight

    Subscription {
        domain: "power"
    }

    Translations {
        id: i18n

        pluginId: "hornero-gaming-hud"
    }

    GamingHudData {
        id: hud

        active: (root.visible || popover.hostOpen || popover.opened) && !hud.gamingExperience
    }

    readonly property var powerProfileOptions: [
        { "id": "power-saver", "label": i18n.tr("Saver") },
        { "id": "balanced", "label": i18n.tr("Balanced") },
        { "id": "performance", "label": i18n.tr("Perf") }
    ]

    function powerProfileIndex(profile: string): int {
        if (profile === "power-saver")
            return 0;
        if (profile === "performance")
            return 2;
        return 1;
    }

    function scxText(): string {
        if (hud.scxState === "enabled")
            return hud.scxScheduler.length > 0 ? hud.scxScheduler : i18n.tr("Active");
        if (hud.scxState === "disabled")
            return i18n.tr("Native (EEVDF)");
        return i18n.tr("Unavailable");
    }

    function kernelText(): string {
        if (hud.kernelRelease.length === 0)
            return i18n.tr("Unavailable");
        let suffix = "";
        if (hud.kernelEacSigned)
            suffix = " · EAC";
        else if (hud.doctor.ntsync === "ok" || hud.kernelNtsync)
            suffix = " · NTSYNC";
        return hud.kernelRelease + suffix;
    }

    function readinessText(): string {
        if (!hud.doctor.available)
            return i18n.tr("Unavailable");
        const base = i18n.tr("%1/%2 checks ok").arg(hud.doctor.passed).arg(hud.doctor.total);
        if (hud.doctor.eacSignature === "ok")
            return base + " · " + i18n.tr("EAC signed");
        if (hud.doctor.failed > 0)
            return base + " · " + i18n.tr("Attention");
        return base;
    }

    UiButton {
        id: indicator

        variant: hud.gamingExperience ? "primary" : "quiet"
        glyph: "device-gamepad"
        text: (root.hostCompact || root.hostOrientation === "vertical") ? "" : (hud.gamingExperience ? i18n.tr("Gaming") : (hud.controllers.length > 0 ? i18n.formatNumber(hud.controllers.length) : ""))
        tooltipText: (popover.hostOpen || popover.opened) ? "" : (hud.gamingExperience ? i18n.tr("Gaming mode active (polling paused)") : i18n.tr("Gaming readiness: activate for tools and controllers"))
        accessibleName: i18n.tr("Gaming readiness")
        onClicked: {
            if (!hud.loaded && !hud.gamingExperience)
                hud.refresh(true);
            popover.toggle();
        }
    }

    UiPopover {
        id: popover

        target: indicator
        accessibleName: i18n.tr("Gaming readiness")

        Column {
            width: 320
            spacing: Theme.spacing.small

            UiStack {
                width: parent.width
                orientation: "horizontal"

                UiText {
                    Layout.fillWidth: true
                    role: "subtitle"
                    text: i18n.tr("Gaming Readiness")
                }

                UiChip {
                    text: hud.gamingExperience ? i18n.tr("GAMING MODE") : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? i18n.tr("CHECK") : i18n.tr("READY"))
                    tone: hud.gamingExperience ? "signal" : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? "cue" : "neutral")
                }
            }

            UiState {
                visible: !hud.loaded && !hud.gamingExperience
                width: parent.width
                kind: "loading"
                message: i18n.tr("Checking gaming stack…")
            }

            UiText {
                visible: hud.gamingExperience
                width: parent.width
                role: "caption"
                wrapMode: Text.WordWrap
                color: Theme.palette.inkMuted
                text: i18n.tr("Gaming experience is active: background polling and notifications are paused.")
            }

            Column {
                visible: hud.showTools && hud.loaded
                width: parent.width
                spacing: Theme.spacing.small

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("GameMode")
                    value: !hud.gameModeAvailable ? i18n.tr("Not installed") : (hud.gameModeActive ? i18n.tr("Active") : i18n.tr("Available"))
                }

                UiDetailRow {
                    width: parent.width
                    label: "Gamescope"
                    value: hud.gamescopeVersion.length > 0 ? hud.gamescopeVersion : i18n.tr("Not installed")
                }

                UiDetailRow {
                    width: parent.width
                    label: "MangoHud"
                    value: hud.mangohudVersion.length > 0 ? hud.mangohudVersion : i18n.tr("Not installed")
                }
            }

            Column {
                visible: Power.profile !== ""
                width: parent.width
                spacing: Theme.spacing.smaller

                UiText {
                    role: "eyebrow"
                    text: i18n.tr("POWER PROFILE")
                }

                UiSegmentedControl {
                    width: parent.width
                    model: root.powerProfileOptions
                    currentIndex: root.powerProfileIndex(Power.profile)
                    enabled: Power.profile !== ""
                    accessibleName: i18n.tr("Power profile")
                    onActivated: index => {
                        const item = root.powerProfileOptions[index];
                        if (item)
                            Power.setProfile(item.id);
                    }
                }
            }

            Column {
                visible: hud.showReadiness && hud.loaded
                width: parent.width
                spacing: Theme.spacing.small

                UiDetailRow {
                    visible: (Power.profile || hud.perfProfile) !== ""
                    width: parent.width
                    label: i18n.tr("Power profile")
                    value: Power.profile || hud.perfProfile
                }

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("Scheduler")
                    value: root.scxText()
                }

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("Kernel")
                    value: root.kernelText()
                }

                UiDetailRow {
                    width: parent.width
                    label: i18n.tr("Local readiness")
                    value: root.readinessText()
                }
            }

            Column {
                visible: hud.showControllers && hud.loaded
                width: parent.width
                spacing: Theme.spacing.small

                UiDetailRow {
                    visible: hud.controllers.length === 0
                    width: parent.width
                    label: i18n.tr("Controllers")
                    value: i18n.tr("None reporting battery")
                }

                Repeater {
                    model: hud.controllers.slice(0, 4)

                    UiDetailRow {
                        required property var modelData

                        width: parent.width
                        label: modelData.model.length > 0 ? modelData.model : i18n.tr("Game controller")
                        value: modelData.percent >= 0 ? (modelData.percent + "%" + (modelData.state === "charging" ? " · " + i18n.tr("Charging") : "")) : i18n.tr("Connected")
                    }
                }
            }

            UiActionRow {
                width: parent.width
                glyph: "device-gamepad"
                enabled: !hud.switchingExperience
                text: hud.gamingExperience ? i18n.tr("Exit Gaming experience") : i18n.tr("Enter Gaming experience")
                tooltipText: hud.gamingExperience ? i18n.tr("Return to Everyday experience") : i18n.tr("Switch shell to Gaming experience")
                accessibleName: hud.gamingExperience ? i18n.tr("Exit Gaming experience") : i18n.tr("Enter Gaming experience")
                onClicked: {
                    hud.toggleGamingExperience();
                    popover.dismiss();
                }
            }

            UiActionRow {
                width: parent.width
                glyph: "refresh"
                text: i18n.tr("Refresh")
                tooltipText: i18n.tr("Check gaming tools and controllers now")
                accessibleName: i18n.tr("Refresh gaming readiness")
                onClicked: hud.refresh(true)
            }
        }
    }
}
