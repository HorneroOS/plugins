pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hornero.PluginKit
import ".." as Plugin

// Gaming HUD desktop widget: GameMode / Gamescope / MangoHud readiness chips,
// power profile switcher, and connected controllers summary.
Item {
    id: root

    property int hostAvailableWidth: 340
    property int hostAvailableHeight: 230
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 340)
    readonly property int contentHeight: Math.max(120, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 230)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 260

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

    readonly property string widgetTitle: i18n.tr("Gaming Readiness")
    readonly property string widgetContext: hud.gamingExperience ? i18n.tr("GAMING MODE") : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? i18n.tr("CHECK") : i18n.tr("READY"))

    implicitWidth: 340
    implicitHeight: Math.max(140, mainCol.implicitHeight)

    Subscription {
        domain: "power"
    }

    Translations {
        id: i18n

        pluginId: "hornero-gaming-hud"
    }

    Plugin.GamingHudData {
        id: hud

        active: root.visible && !hud.gamingExperience
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Gaming Readiness")

        RowLayout {
            width: parent.width
            spacing: Theme.spacing.small

            UiChip {
                text: hud.gamingExperience ? i18n.tr("GAMING MODE") : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? i18n.tr("CHECK") : i18n.tr("READY"))
                tone: hud.gamingExperience ? "signal" : (hud.loaded && hud.doctor.available && !hud.doctor.ok ? "cue" : "phosphor")
            }

            Item {
                Layout.fillWidth: true
            }

            UiButton {
                variant: hud.gamingExperience ? "secondary" : "primary"
                glyph: "device-gamepad"
                enabled: !hud.switchingExperience
                text: root.compactLayout ? "" : (hud.gamingExperience ? i18n.tr("Exit Gaming") : i18n.tr("Gaming Mode"))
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

        Flow {
            visible: hud.showTools && hud.loaded
            width: parent.width
            spacing: Theme.spacing.small

            UiChip {
                text: i18n.tr("GameMode") + ": " + (!hud.gameModeAvailable ? i18n.tr("Not installed") : (hud.gameModeActive ? i18n.tr("Active") : i18n.tr("Available")))
                tone: hud.gameModeActive ? "signal" : hud.gameModeAvailable ? "phosphor" : "neutral"
            }

            UiChip {
                text: "Gamescope: " + (hud.gamescopeVersion.length > 0 ? hud.gamescopeVersion : i18n.tr("Not installed"))
                tone: hud.gamescopeVersion.length > 0 ? "phosphor" : "neutral"
            }

            UiChip {
                text: "MangoHud: " + (hud.mangohudVersion.length > 0 ? hud.mangohudVersion : i18n.tr("Not installed"))
                tone: hud.mangohudVersion.length > 0 ? "phosphor" : "neutral"
            }
        }

        Column {
            visible: Power.profile !== ""
            width: parent.width
            spacing: Theme.spacing.small

            UiText {
                role: "eyebrow"
                text: i18n.tr("POWER PROFILE")
            }

            UiSegmentedControl {
                width: parent.width
                model: root.powerProfileOptions
                currentIndex: root.powerProfileIndex(Power.profile)
                enabled: Power.profile !== ""
                tooltipText: i18n.tr("Power profile")
                accessibleName: i18n.tr("Power profile")
                onActivated: index => {
                    const item = root.powerProfileOptions[index];
                    if (item)
                        Power.setProfile(item.id);
                }
            }
        }

        UiDetailRow {
            visible: hud.showReadiness && hud.loaded
            width: parent.width
            label: i18n.tr("Local readiness")
            value: root.readinessText()
        }

        UiDetailRow {
            visible: hud.showControllers && hud.loaded
            width: parent.width
            label: i18n.tr("Controllers")
            value: hud.controllers.length > 0 ? i18n.tr("%1 connected").arg(i18n.formatNumber(hud.controllers.length)) : i18n.tr("None reporting battery")
        }
    }
}
