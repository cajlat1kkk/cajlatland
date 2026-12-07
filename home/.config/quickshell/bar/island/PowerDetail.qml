// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P O W E R   D E T A I L                                                │
// │   the power profile · every one the machine has, one press each          │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../../theme"
import "../../services"

// Opened from the power tile, whose press goes between balanced and the last
// other profile picked: here every profile the daemon offers, the night
// light's presets in shape. Sizes are `SystemService`'s.
ColumnLayout {
    id: root

    signal back()

    spacing: Theme.detailGap

    DetailHeading {
        title: Tr.t("Power")
        detail: Tr.t(SystemService.powerLabel)
        onBack: root.back()
    }

    DetailSection {
        title: Tr.t("Profile")

        Repeater {
            model: SystemService.powerProfiles

            DetailChoice {
                required property var modelData

                text: `${modelData.icon}   ${Tr.t(modelData.label)}`
                chosen: SystemService.powerProfile === modelData.id
                onPicked: SystemService.setPowerProfile(modelData.id)
            }
        }
    }

    DetailSection {
        visible: SystemService.batteryLimitSupported
        title: Tr.t("Charge limit")

        DetailChoice {
            text: `󰂄   ${Tr.t("Conservation (80%)")}`
            chosen: SystemService.batteryLimit <= 85
            onPicked: SystemService.setBatteryLimit(80)
        }

        DetailChoice {
            text: `󰁹   ${Tr.t("Full charge (100%)")}`
            chosen: SystemService.batteryLimit > 85
            onPicked: SystemService.setBatteryLimit(100)
        }
    }

    Item { Layout.fillHeight: true }
}
