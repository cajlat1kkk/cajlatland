import QtQuick
import Quickshell
import "settings"
import "services"
import "theme"

ShellRoot {
    FloatingWindow {
        visible: true
        implicitWidth: 720
        implicitHeight: 560
        DiagnosticsSection {
            id: diagnostics
            anchors.fill: parent
        }
    }

    SettingsWindow {
        id: settings
        Component.onCompleted: openKeys()
    }

    Timer {
        property int stage: 0
        readonly property var pages: [
            ["appearance", "surfaces"], ["appearance", "file-manager"],
            ["appearance", "looks"], ["controls", ""], ["session", "lock"],
            ["appearance", "type"], ["dock", ""], ["island", "notifications"]
        ]
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (!settings.visible || !SettingsService.arrived || !ShortcutService.canChooseApplications
                    || diagnostics.report?.checks.length !== 10 || diagnostics.failed)
                return
            const browser = ShortcutService.launchRoles.find(role => role.id === "browser")
            const browsers = ShortcutService.applicationChoices(browser)
            const chosen = ShortcutService.preferredApplications.browser
            if (chosen === "cajlatland-smoke-browser"
                    && browsers.some(app => app.id === chosen && app.label === "Cajlatland Smoke Browser")
                    && WallpaperService.chosen === Quickshell.env("CI_TEST_WALLPAPER")
                    && SettingsService.keys["Shell · Open the launcher"] === "SUPER + F10") {
                if (stage < pages.length) {
                    const page = pages[stage++]
                    settings.openPage(page[0], page[1])
                    return
                }
                if (Theme.mutedOn("classic") !== Theme.paletteMuted
                        || Theme.desktopRadius < 6 || Theme.desktopRadius > 32
                        || Theme.shadowOpacity < 0 || Theme.shadowOpacity > 1)
                    throw new Error("Invalid surface theme")
                const fixed = ThemeService.colorsFor("cyberpunk", null)
                const wallpaper = {accent: "#ce8e36", accentHover: "#fcb050", accentText: "#141210"}
                const mixed = ThemeService.colorsFor("cyberpunk", wallpaper)
                const adaptive = ThemeService.colorsFor("adaptive", wallpaper)
                if (mixed.background !== fixed.background || mixed.accent !== fixed.accent
                        || adaptive.accent !== wallpaper.accent
                        || String(Theme.text).toLowerCase() !== "#ede8e3"
                        || String(Theme.surfaceCard).toLowerCase() !== "#1a1816")
                    throw new Error("Graphite Studio fixed palette and adaptive wallpaper tokens check failed")
                console.log("CAJLATLAND_SETTINGS_SMOKE_OK")
                Qt.quit()
            }
        }
    }
}
