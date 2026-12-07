pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/ambient.py")

    property bool available: false
    property string activePreset: ""
    readonly property bool playing: player.running

    readonly property var presets: [
        { id: "rain",  icon: "󰖗", label: "Rain" },
        { id: "fire",  icon: "󰈸", label: "Fire" },
        { id: "waves", icon: "󰖌", label: "Waves" },
        { id: "brown", icon: "󰕾", label: "Focus noise" }
    ]

    readonly property Process probe: Process {
        command: ["python3", root.script, "status"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    root.available = Boolean(data.available)
                } catch (err) {
                    root.available = false
                }
            }
        }
    }

    readonly property Process player: Process {}

    function play(presetId: string): void {
        if (!root.available || !presetId)
            return
        if (root.playing && root.activePreset === presetId) {
            root.stop()
            return
        }
        root.activePreset = presetId
        root.player.running = false
        root.player.command = ["python3", root.script, "play", presetId]
        root.player.running = true
    }

    function stop(): void {
        root.player.running = false
        root.activePreset = ""
    }

    function syncTimer(running: bool, paused: bool): void {
        if (!SettingsService.ambientWithTimer)
            return
        const chosen = SettingsService.ambientPreset
        if (!chosen)
            return
        if (running && !paused) {
            if (!root.playing || root.activePreset !== chosen)
                root.play(chosen)
        } else if (root.playing) {
            root.player.running = false
        }
    }
}
