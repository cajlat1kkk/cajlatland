pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../theme"

Singleton {
    id: root

    readonly property string bin: `${Quickshell.env("HOME")}/.local/bin/cajlatland-switcher`
    readonly property string configDir: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/cajlatland-switcher`
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    property bool installed: false
    property bool running: false
    property bool paused: false
    property var excludedClasses: []

    readonly property string focusedClass: HyprlandService.focusedWindow?.class ?? ""
    readonly property bool focusedExcluded: {
        const cls = root.focusedClass.toLowerCase()
        if (!cls)
            return false
        if (root.excludedClasses.some(item => item.toLowerCase() === cls))
            return true
        return root.excludedClasses.some(item => item.toLowerCase() === "jetbrains-*")
            && cls.startsWith("jetbrains-")
    }

    readonly property string statusLabel: {
        if (!root.running)
            return Tr.t("Off")
        if (root.paused)
            return Tr.t("Paused")
        if (root.focusedExcluded)
            return Tr.t("Excluded")
        return Tr.t("Active")
    }

    readonly property Process statusProc: Process {
        command: ["sh", "-c",
            `test -x "${root.bin}" && echo installed=1 || echo installed=0; `
            + `systemctl --user is-active --quiet cajlatland-switcher.service && echo running=1 || echo running=0; `
            + `test -e "${root.runtimeDir}/cajlatland-switcher.paused" && echo paused=1 || echo paused=0`]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.installed = text.includes("installed=1")
                root.running = text.includes("running=1")
                root.paused = text.includes("paused=1")
            }
        }
    }

    readonly property FileView excludedFile: FileView {
        path: `${root.configDir}/excluded-apps.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text())
                const list = Array.isArray(parsed) ? parsed : (parsed.applications ?? [])
                root.excludedClasses = Array.isArray(list) ? list : []
            } catch (err) {
                root.excludedClasses = []
            }
        }
    }

    readonly property Process actionProc: Process {
        onExited: root.refresh()
    }

    function refresh(): void {
        if (!root.statusProc.running)
            root.statusProc.running = true
        root.excludedFile.reload()
    }

    function toggleService(): void {
        const next = !root.running
        root.actionProc.command = ["python3", "-c",
            `import configparser, pathlib, subprocess; `
            + `p = pathlib.Path(${JSON.stringify(root.configDir)}) / "switcher.ini"; `
            + `p.parent.mkdir(parents=True, exist_ok=True); `
            + `c = configparser.ConfigParser(); c.read(p); `
            + `s = c.setdefault("Switcher", {}); s["enabled"] = "${next ? "true" : "false"}"; `
            + `p.write_text("\\n".join(f"[{sec}]\\n" + "\\n".join(f"{k}={v}" for k, v in c.items(sec)) for sec in c.sections()) + "\\n"); `
            + `subprocess.run(["systemctl", "--user", "${next ? "restart" : "stop"}", "cajlatland-switcher.service"])`]
        root.actionProc.running = true
    }

    function togglePause(): void {
        root.actionProc.command = ["sh", "-c",
            `pipe="${root.runtimeDir}/cajlatland-switcher.shift"; `
            + `test -p "$pipe" && printf 'p' > "$pipe"`]
        root.actionProc.running = true
    }

    function toggleExcludeFocused(): void {
        const cls = root.focusedClass.trim()
        if (!cls)
            return
        root.actionProc.command = ["python3", "-c",
            `import sys; sys.path.insert(0, ${JSON.stringify(Quickshell.env("HOME") + "/.local/share/cajlatland-switcher")}); `
            + `import excluded; items = excluded.load(); key = ${JSON.stringify(cls.toLowerCase())}; `
            + `has = any(i.casefold() == key for i in items); `
            + `items = [i for i in items if i.casefold() != key] if has else items + [key]; `
            + `excluded.store(items)`]
        root.actionProc.running = true
    }

    function openGui(): void {
        Quickshell.execDetached([root.bin, "gui"])
    }
}
