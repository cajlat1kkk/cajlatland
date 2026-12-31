// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   A N T I G R A V I T Y   M O D U L E                                    │
// │   antigravity usage · quota limits from `agy usage`                      │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick

import "../../theme"
import "../../services"
import "../../components"

Item {
    id: root

    property bool compact: false

    implicitWidth: holder.implicitWidth
    implicitHeight: holder.implicitHeight

    Component.onCompleted: AntigravityService.subscribe()
    Component.onDestruction: AntigravityService.release()

    Loader {
        id: holder
        anchors.fill: parent
        sourceComponent: root.compact ? chip : detail
    }

    Component {
        id: chip

        Item {
            RingIndicator {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.capsuleHeight
                height: Theme.capsuleHeight
                thickness: 2.5
                progress: AntigravityService.gauge
                trackColor: Theme.indicatorDim
                fillColor: AntigravityService.tint

                AntigravityMark {
                    anchors.centerIn: parent
                    width: Math.round(Theme.capsuleHeight * 0.53)
                    height: Math.round(Theme.capsuleHeight * 0.53)
                    color: Theme.indicator
                }
            }
        }
    }

    Component {
        id: detail

        ModuleCard {
            title: "Antigravity"
            subtitle: [AntigravityService.plan, AntigravityService.age].filter(part => part !== "").join(" · ")

            mark: RingIndicator {
                anchors.fill: parent
                thickness: 3
                progress: AntigravityService.gauge
                trackColor: Theme.indicatorDim
                fillColor: AntigravityService.tint

                AntigravityMark {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    color: Theme.indicator
                }
            }

            Repeater {
                model: AntigravityService.limits

                CardLimit {
                    required property var modelData

                    readonly property bool running: AntigravityService.current(modelData)

                    name: modelData.name
                    fraction: modelData.used
                    known: running
                    resets: modelData.resets
                    tint: modelData.used >= 0.85 ? Theme.indicatorBad
                        : modelData.used >= 0.6 ? Theme.indicatorWarn : Theme.indicator
                }
            }
        }
    }
}
