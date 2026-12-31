// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   W I N D O W                                          │
// │   Graphite Studio settings window · regular movable window               │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell

import "../components"
import "../theme"

FloatingWindow {
    id: root
    CornerGuard {}

    property bool shown: false

    property var requestedPage: null
    function showRequestedPage(): void {
        if (!content.item || !root.requestedPage)
            return
        content.item.go(root.requestedPage.section, root.requestedPage.tab)
        root.requestedPage = null
    }
    function openPage(section: string, tab: string): void {
        root.requestedPage = { section: section, tab: tab }
        open()
        root.showRequestedPage()
    }
    function openKeys(): void { root.openPage("keys", "all") }
    function open(): void { root.shown = true }
    function close(): void { root.shown = false }
    function toggle(): void { root.shown = !root.shown }

    signal panelRequested(string panel)

    title: Tr.t("Settings")

    readonly property bool themedWindow: true

    implicitWidth: 1240
    implicitHeight: 820

    color: "transparent"
    visible: root.shown

    onVisibleChanged: {
        if (!root.visible) {
            if (root.shown)
                root.shown = false
            Qt.callLater(() => gc())
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(Theme.bgDeep, Theme.settingsAlpha) }
            GradientStop { position: 1.0; color: Qt.alpha(Theme.bgElevated, Theme.settingsAlpha) }
        }
        border.color: Theme.borderSubtle
        border.width: 1

        Loader {
            id: content
            anchors.fill: parent
            active: root.visible
            source: Qt.resolvedUrl("./SettingsPanel.qml")
            onLoaded: {
                if (content.item) {
                    content.item.closed.connect(root.close)
                    content.item.panelRequested.connect(root.panelRequested)
                }
                root.showRequestedPage()
            }
        }
    }
}
