import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit

// Hornero Gaming Readiness (dashboard surface): workstation readiness
// card for GameMode, Gamescope, MangoHud, active SCX/power profile,
// kernel/EAC local readiness, controllers, and Gaming mode.
// Strictly non-injecting and never fabricates FPS/latency metrics.
Item {
    id: root

    property string hostOrientation: "horizontal"
    property string hostEdge: "none"
    property string hostSurface: "dashboard"
    property int hostAvailableWidth: 0
    property int hostAvailableHeight: 0
    property bool hostCompact: false
    property string hostScreenName: ""

    readonly property int contentWidth: hostAvailableWidth > 0 ? Math.min(420, hostAvailableWidth) : 360

    implicitWidth: contentWidth
    implicitHeight: card.implicitHeight

    Subscription {
        domain: "power"
    }

    Translations {
        id: i18n

        pluginId: "hornero-gaming-hud"
    }

    GamingHudData {
        id: hud

        active: root.visible && !hud.gamingExperience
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

    function secureBootSummary(): string {
        if (hud.doctor.eacSignature === "ok")
            return i18n.tr("EAC signed");
        if (hud.doctor.secureBoot === "ok")
            return i18n.tr("Ready");
        if (hud.doctor.secureBoot === "warn")
            return i18n.tr("Firmware action");
        if (hud.doctor.secureBoot === "fail")
            return i18n.tr("Attention");
        return "";
    }

    UiCard {
        id: card

        anchors.fill: parent
        title: i18n.tr("Gaming Readiness")
        glyph: "device-gamepad"
        channel: 14
        Accessible.name: i18n.tr("Gaming Readiness")

        Column {
            width: parent.width
            spacing: Theme.spacing.small

            RowLayout {
                width: parent.width
                spacing: Theme.spacing.small

                UiChip {
                    text: hud.gamingExperience ? i18n.tr("GAMING MODE") : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? i18n.tr("CHECK") : i18n.tr("READY"))
                    tone: hud.gamingExperience ? "signal" : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? "cue" : "neutral")
                }

                Item {
                    Layout.fillWidth: true
                }

                UiButton {
                    variant: hud.gamingExperience ? "secondary" : "primary"
                    glyph: "device-gamepad"
                    enabled: !hud.switchingExperience
                    text: hud.gamingExperience ? i18n.tr("Exit Gaming") : i18n.tr("Gaming Mode")
                    tooltipText: hud.gamingExperience ? i18n.tr("Return to Everyday experience") : i18n.tr("Switch shell to Gaming experience")
                    accessibleName: hud.gamingExperience ? i18n.tr("Exit Gaming experience") : i18n.tr("Enter Gaming experience")
                    onClicked: hud.toggleGamingExperience()
                }

                UiButton {
                    variant: "quiet"
                    glyph: "refresh"
                    tooltipText: i18n.tr("Check gaming tools and controllers now")
                    accessibleName: i18n.tr("Refresh gaming readiness")
                    onClicked: hud.refresh(true)
                }
            }

            UiState {
                visible: !hud.loaded && !hud.gamingExperience
                width: parent.width
                kind: "loading"
                message: i18n.tr("Checking gaming stack…")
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
                visible: hud.showReadiness && hud.loaded
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    role: "eyebrow"
                    text: i18n.tr("SYSTEM & READINESS")
                }

                UiDetailRow {
                    visible: (hud.perfProfile || Power.profile) !== ""
                    width: parent.width
                    label: i18n.tr("Power profile")
                    value: hud.perfProfile || Power.profile
                }

                UiSegmentedControl {
                    visible: Power.profile !== ""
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

                UiDetailRow {
                    visible: root.secureBootSummary().length > 0
                    width: parent.width
                    label: i18n.tr("EAC / Secure Boot")
                    value: root.secureBootSummary()
                }
            }

            Column {
                visible: hud.showControllers && hud.loaded
                width: parent.width
                spacing: Theme.spacing.small

                UiText {
                    role: "eyebrow"
                    text: i18n.tr("CONTROLLERS")
                }

                UiState {
                    visible: hud.controllers.length === 0
                    width: parent.width
                    kind: "empty"
                    glyph: "device-gamepad"
                    message: i18n.tr("No wireless controllers reporting battery right now.")
                }

                Repeater {
                    model: hud.controllers

                    UiMeterRow {
                        required property var modelData

                        width: parent.width
                        label: modelData.model.length > 0 ? modelData.model : i18n.tr("Game controller")
                        labelWidth: 150
                        value: modelData.percent >= 0 ? modelData.percent / 100 : 0
                        valueText: modelData.percent >= 0 ? (modelData.percent + "%") : i18n.tr("Connected")
                        threshold: 1.01
                    }
                }
            }

            UiText {
                width: parent.width
                role: "caption"
                wrapMode: Text.WordWrap
                color: Theme.palette.inkMuted
                text: i18n.tr("Local telemetry only: no overlay injection, no fabricated FPS/latency, and zero background polling while Gaming mode is active or hidden.")
            }
        }
    }
}
