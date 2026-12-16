// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   W I N D O W                                          │
// │   settings window · a regular, movable window                            │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell

import "../components"
import "../theme"

// Settings is a window rather than an island panel, so the bar and island stay
// visible and react live while their own settings change.
//
// It is an xdg-shell toplevel, not a layer surface: Hyprland moves, resizes,
// focuses and closes it like any other window, and draws its rounding and
// shadow. `windowrules.lua` floats and sizes it, matched on the title.
FloatingWindow {
    id: root
    CornerGuard {}

    // Kept in sync with `visible` both ways, so closing the window from the
    // compositor resets it and it can be opened again.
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

    // Island panels are opened by the shell, not by this window.
    signal panelRequested(string panel)

    // Matched by the window rule in `windowrules.lua`.
    title: Tr.t("Settings")

    readonly property bool themedWindow: true

    implicitWidth: 1240
    implicitHeight: 820

    color: Qt.alpha(Theme.windowBg, Theme.settingsAlpha)
    visible: root.shown

    onVisibleChanged: {
        if (!root.visible && root.shown)
            root.shown = false
    }

    // Built on open and destroyed on close, so pages query state when created
    // and release their subscriptions when gone.
    Loader {
        id: content
        onLoaded: root.showRequestedPage()
        anchors.fill: parent
        active: root.visible
        sourceComponent: panel
    }

    Component {
        id: panel

        SettingsPanel {
            onClosed: root.close()
            onPanelRequested: name => root.panelRequested(name)
        }
    }
}
