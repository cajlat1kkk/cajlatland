// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   C O N T A I N E R S   S E R V I C E                                    │
// │   docker and podman containers · list, start, stop, restart, logs        │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Polls local Docker/Podman containers while the panel is open and dispatches
// start/stop/restart actions via `scripts/containers.py`.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/containers.py")

    property string runtime: ""
    property bool available: false
    property var containers: []
    property bool loaded: false
    property string busyId: ""
    property string error: ""
    property int watchers: 0

    readonly property int runningCount: root.containers.filter(item => item.running).length

    readonly property int panelWidth: 560
    readonly property int rowHeight: 74
    readonly property int panelHeight: 86 + Math.max(2, Math.min(6, root.containers.length)) * (root.rowHeight + 8)

    function subscribe(): void {
        root.watchers += 1
        root.error = ""
        root.refresh()
    }

    function release(): void {
        root.watchers = Math.max(0, root.watchers - 1)
    }

    function applyPayload(text: string): void {
        try {
            const payload = JSON.parse(text)
            root.runtime = payload.runtime ?? ""
            root.available = Boolean(payload.available)
            root.containers = payload.containers ?? []
            root.error = payload.error ?? ""
            root.loaded = true
        } catch (err) {
            console.warn("Cannot parse containers payload:", err)
        }
    }

    readonly property Process lister: Process {
        command: [root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: root.applyPayload(text)
        }
    }

    readonly property Process actor: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyId = ""
                root.applyPayload(text)
            }
        }
        onExited: code => {
            root.busyId = ""
            if (code !== 0)
                root.refresh()
        }
    }

    function refresh(): void {
        if (!root.lister.running)
            root.lister.running = true
    }

    function perform(action: string, id: string): void {
        if (!id || root.actor.running)
            return
        root.busyId = id
        root.error = ""
        root.actor.command = [root.script, action, id]
        root.actor.running = true
    }

    function start(id: string): void { root.perform("start", id) }
    function stop(id: string): void { root.perform("stop", id) }
    function restart(id: string): void { root.perform("restart", id) }

    function openShell(id: string): void {
        if (!root.runtime || !id)
            return
        Quickshell.execDetached(["kitty", "-e", root.runtime, "exec", "-it", id, "sh"])
    }

    function openLogs(id: string): void {
        if (!root.runtime || !id)
            return
        Quickshell.execDetached(["kitty", "-e", root.runtime, "logs", "-f", "--tail", "100", id])
    }

    readonly property Timer tick: Timer {
        interval: 4000
        repeat: true
        running: root.watchers > 0
        onTriggered: root.refresh()
    }
}
