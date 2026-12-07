// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   K E Y B O A R D   M O D U L E                                          │
// │   the layouts the keyboard has · one row each, a click switches          │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick

import "../../theme"
import "../../services"
import "../../components"

// The keyboard's layouts, opened from the layout piece on the bar: a row for
// each layout the compositor has, the one in use marked, a click switching to
// another. The card's height is declared in `ModuleService.openSize` from the
// layout count.
Item {
    id: root

    property bool compact: false

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight

    // A keyboard plugged in since the shell started brings its own layouts.
    Component.onCompleted: KeyboardService.refresh()

    ModuleCard {
        id: card

        anchors.fill: parent
        title: Tr.t("Keyboard")
        subtitle: KeyboardService.layout
        figure: KeyboardService.shortCode

        mark: Text {
            anchors.centerIn: parent
            text: "󰌌"
            font.family: Theme.fontMono
            font.pixelSize: 20
            color: Theme.indicator
        }

        Repeater {
            model: KeyboardService.layoutList

            CardChoice {
                required property var modelData
                required property int index

                text: modelData.name
                chosen: index === KeyboardService.activeIndex
                onPicked: KeyboardService.select(index)
            }
        }

        Rectangle {
            visible: SwitcherService.installed
            width: parent.width
            height: 1
            color: Theme.islandBorder
        }

        CardChoice {
            visible: SwitcherService.installed
            text: SwitcherService.running
                ? `${Tr.t("Switcher")}: ${SwitcherService.statusLabel}`
                : Tr.t("Turn on Switcher")
            chosen: SwitcherService.running && !SwitcherService.paused
            onPicked: SwitcherService.running ? SwitcherService.togglePause() : SwitcherService.toggleService()
        }

        CardChoice {
            visible: SwitcherService.installed && SwitcherService.focusedClass !== ""
            text: SwitcherService.focusedExcluded
                ? Tr.t("Allow in %1").arg(SwitcherService.focusedClass)
                : Tr.t("Exclude %1").arg(SwitcherService.focusedClass)
            chosen: SwitcherService.focusedExcluded
            onPicked: SwitcherService.toggleExcludeFocused()
        }

        CardChoice {
            visible: SwitcherService.installed
            text: Tr.t("Switcher preferences")
            chosen: false
            onPicked: SwitcherService.openGui()
        }
    }
}
