pragma ComponentBehavior: Bound

import QtQuick
import Hornero.PluginKit

// Battery desktop widget: 1-click Power Saver / Balanced / Performance
// switcher over the shared PluginKit Power facade.
Item {
    id: root

    property int hostAvailableWidth: 300
    property int hostAvailableHeight: 116
    property bool hostCompact: false
    property real hostScale: 1.0
    property string hostDensity: "cozy"
    property string hostVariant: ""

    readonly property int contentWidth: Math.max(180, root.hostAvailableWidth > 0 ? root.hostAvailableWidth : 300)
    readonly property int contentHeight: Math.max(80, root.hostAvailableHeight > 0 ? root.hostAvailableHeight : 116)
    readonly property bool compactLayout: root.hostCompact || root.hostVariant === "compact" || root.contentWidth < 250

    readonly property var profileOptions: [
        { "id": "power-saver", "label": root.compactLayout ? i18n.tr("Saver") : i18n.tr("Power Saver") },
        { "id": "balanced", "label": i18n.tr("Balanced") },
        { "id": "performance", "label": root.compactLayout ? i18n.tr("Perf") : i18n.tr("Performance") }
    ]

    function profileIndex(profile: string): int {
        if (profile === "power-saver")
            return 0;
        if (profile === "performance")
            return 2;
        return 1;
    }

    readonly property string widgetTitle: i18n.tr("Power Profile")
    readonly property string widgetContext: Power.profile !== "" ? root.profileOptions[root.profileIndex(Power.profile)].label : ""

    implicitWidth: 300
    implicitHeight: Math.max(96, mainCol.implicitHeight)

    Subscription {
        domain: "power"
    }

    Translations {
        id: i18n

        pluginId: "hornero-battery"
    }

    Column {
        id: mainCol

        width: root.contentWidth
        spacing: root.hostDensity === "compact" ? Theme.spacing.small : Theme.spacing.smaller
        Accessible.name: i18n.tr("Power Profile")

        UiState {
            visible: Power.profile === ""
            width: parent.width
            kind: "unavailable"
            message: i18n.tr("Power profiles unavailable.")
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
                model: root.profileOptions
                currentIndex: root.profileIndex(Power.profile)
                enabled: Power.profile !== ""
                tooltipText: i18n.tr("Switch between Power Saver, Balanced, and Performance profiles")
                accessibleName: i18n.tr("Power profile")
                onActivated: index => {
                    const item = root.profileOptions[index];
                    if (item)
                        Power.setProfile(item.id);
                }
            }
        }
    }
}
