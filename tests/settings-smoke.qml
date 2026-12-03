import QtQuick
import Quickshell
import "settings"
import "services"

ShellRoot {
    SettingsWindow {
        id: settings
        Component.onCompleted: openKeys()
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (!settings.visible || !SettingsService.arrived || !ShortcutService.canChooseApplications)
                return
            const browser = ShortcutService.launchRoles.find(role => role.id === "browser")
            const browsers = ShortcutService.applicationChoices(browser)
            const chosen = ShortcutService.preferredApplications.browser
            if (chosen === "cajlatland-smoke-browser"
                    && browsers.some(app => app.id === chosen && app.label === "Cajlatland Smoke Browser")
                    && WallpaperService.chosen === Quickshell.env("CI_TEST_WALLPAPER")
                    && SettingsService.keys["Shell · Open the launcher"] === "SUPER + F10") {
                console.log("CAJLATLAND_SETTINGS_SMOKE_OK")
                Qt.quit()
            }
        }
    }
}
