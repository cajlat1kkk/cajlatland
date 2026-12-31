// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   L A P T O P   P O W E R   S E R V I C E                                │
// │   universal Linux sensors & optional Thunderobot profiles                │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../theme"

Singleton {
    id: root

    readonly property var profiles: [
        { id: "2", label: Tr.t("Office"), glyph: "󰌪" },
        { id: "1", label: Tr.t("Gaming"), glyph: "󰊗" },
        { id: "0", label: Tr.t("Performance"), glyph: "󰓅" }
    ]
    readonly property var startupOptions: root.profiles.concat([
        { id: "firmware", label: Tr.t("Firmware default") }
    ])

    property int viewers: 0
    property var sample: ({})
    property string error: ""

    readonly property bool ready: root.sample.available !== undefined
    readonly property bool available: root.sample.available === true
    readonly property bool thunderobotAvailable: root.sample.thunderobot === true
    readonly property bool busy: setter.running
    readonly property string currentProfile: root.sample.profile ?? ""
    readonly property string startupProfile: root.sample.startup ?? ""
    readonly property string currentLabel:
        root.profiles.find(profile => profile.id === root.currentProfile)?.label ?? "—"

    readonly property bool gpuSleeping: root.sample.gpuSleeping === true
    readonly property var cpuTemp: root.sample.cpu ?? null
    readonly property var gpuTemp: root.sample.gpu ?? null
    readonly property var ssdTemp: root.sample.ssd ?? null

    readonly property string thermalSummary: {
        const parts = []
        if (root.cpuTemp !== null)
            parts.push(`CPU ${root.cpuTemp} °C`)
        if (root.ssdTemp !== null)
            parts.push(`SSD ${root.ssdTemp} °C`)
        if (root.gpuSleeping)
            parts.push(Tr.t("GPU asleep"))
        else if (root.gpuTemp !== null)
            parts.push(`GPU ${root.gpuTemp} °C`)
        return parts.length > 0 ? parts.join(" · ") : Tr.t("Reading sensors…")
    }

    readonly property var readings: {
        const list = []
        if (root.sample.fans && root.sample.fans.length > 0) {
            for (let i = 0; i < root.sample.fans.length; i++) {
                if (root.sample.fans[i] !== null && root.sample.fans[i] !== undefined) {
                    list.push({
                        label: Tr.t("Fan %1").arg(i + 1),
                        value: root.rpm(root.sample.fans[i]),
                        glyph: "󰈐"
                    })
                }
            }
        }
        list.push({ label: Tr.t("Processor"), value: root.degrees(root.sample.cpu), glyph: "󰻠" })
        list.push({
            label: Tr.t("Graphics"),
            value: root.gpuSleeping
                ? (root.sample.gpu == null ? Tr.t("Asleep") : `${root.degrees(root.sample.gpu)} · ${Tr.t("asleep")}`)
                : root.degrees(root.sample.gpu),
            glyph: "󰢮"
        })
        list.push({ label: "SSD", value: root.degrees(root.sample.ssd), glyph: "󰋊" })
        if (root.sample.battery && root.sample.battery.present) {
            list.push({ label: root.batteryLabel(), value: root.batteryValue(), glyph: "󰁹" })
        }
        return list
    }

    function rpm(value: var): string {
        return value == null ? "—" : Tr.t("%1 rpm").arg(value)
    }

    function degrees(value: var): string {
        return value == null ? "—" : `${value} °C`
    }

    function batteryLabel(): string {
        if (root.sample.battery?.status === "Charging")
            return Tr.t("Battery · charging")
        if (root.sample.battery?.status === "Discharging")
            return Tr.t("Battery · discharging")
        return Tr.t("Battery")
    }

    function batteryValue(): string {
        const percent = root.sample.battery?.percent
        const watts = root.sample.battery?.watts
        if (percent == null)
            return "—"
        return watts == null ? `${percent}%` : `${percent}% · ${Number(watts).toFixed(1)} W`
    }

    function subscribe(): void {
        root.viewers += 1
        root.refresh()
    }

    function release(): void {
        root.viewers = Math.max(0, root.viewers - 1)
    }

    function refresh(): void {
        if (!reader.running)
            reader.running = true
    }

    function change(action: string, profile: string): void {
        if (root.busy || !root.thunderobotAvailable)
            return
        const oldProfile = action === "set-current" ? root.currentProfile : root.startupProfile
        if (oldProfile === profile)
            return
        root.error = ""
        setter.command = ["/usr/bin/pkexec", "--disable-internal-agent",
            "/usr/local/libexec/thunderobot-power", action, profile]
        setter.running = true
    }

    Timer {
        interval: SettingsService.lowRamMode ? 6000 : 2500
        running: root.viewers > 0
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: reader
        command: ["/usr/bin/python3", Quickshell.shellPath("scripts/laptop_power.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.sample = JSON.parse(text)
                } catch (err) {
                    root.sample = { available: false, thunderobot: false }
                }
            }
        }
    }

    Process {
        id: setter
        stderr: StdioCollector {
            onStreamFinished: {
                const message = text.trim()
                if (message !== "")
                    root.error = message
            }
        }
        onExited: root.refresh()
    }
}
