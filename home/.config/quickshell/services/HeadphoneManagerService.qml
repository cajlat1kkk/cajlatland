// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   H E A D P H O N E   M A N A G E R   S E R V I C E                      │
// │   ANC control & live 6-band PipeWire parametric equalizer                │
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

    property bool open: false

    // ── EQUALIZER PRESETS & BANDS ───────────────────────────────────────────
    readonly property var bandLabels: ["60", "230", "910", "3.6k", "8k", "14k"]

    readonly property var presets: [
        { id: "flat",   label: Tr.t("Flat"),   bands: [0.0,  0.0,  0.0,  0.0,  0.0,  0.0] },
        { id: "bass",   label: Tr.t("Bass"),   bands: [5.5,  3.5,  0.0,  0.5,  1.0,  0.5] },
        { id: "vocal",  label: Tr.t("Vocal"),  bands: [-2.0, -0.5, 2.5,  4.0,  2.0,  0.5] },
        { id: "pop",    label: Tr.t("Pop"),    bands: [2.5,  1.5, -0.5,  2.0,  2.5,  1.5] },
        { id: "rock",   label: Tr.t("Rock"),   bands: [4.0,  1.5, -1.5,  2.5,  3.5,  2.0] },
        { id: "edm",    label: "EDM",          bands: [6.0,  2.5, -1.0,  1.5,  3.5,  3.0] },
        { id: "jazz",   label: Tr.t("Jazz"),   bands: [2.0,  1.0,  1.5,  1.0,  2.5,  2.0] },
        { id: "cinema", label: Tr.t("Cinema"), bands: [4.5,  2.0,  1.0,  3.0,  1.5,  2.5] }
    ]

    property bool eqEnabled: false
    property string eqPreset: "flat"
    property var eqBands: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    property bool eqBusy: false

    // ── ANC & DETAILED BATTERY STATE ────────────────────────────────────────
    property bool ancSupported: false
    property string ancReason: ""
    property var ancModes: ["anc", "off", "transparency"]
    property string ancMode: "anc"   // "anc" | "off" | "transparency" | "adaptive"
    property string pendingAncMode: ""
    property bool ancBusy: false
    property string ancError: ""
    property int batteryLeft: -1
    property int batteryRight: -1
    property int batteryCase: -1
    readonly property bool hasSplitBattery: root.batteryLeft >= 0 || root.batteryRight >= 0

    // ── CONNECTED HEADPHONE TELEMETRY ───────────────────────────────────────
    readonly property var activeDevice: {
        for (const dev of BluetoothService.connectedDevices) {
            if (HeadphonePopupService.isHeadphoneDevice(dev))
                return dev
        }
        return null
    }

    readonly property bool hasDevice: root.activeDevice !== null
    readonly property string deviceName: root.activeDevice
        ? (root.activeDevice.name || root.activeDevice.deviceName || "Bluetooth")
        : Tr.t("No headphones connected")
    readonly property string deviceAddress: root.activeDevice ? (root.activeDevice.address || "") : ""
    readonly property string modelId: root.activeDevice
        ? HeadphonePopupService.detectModel(root.deviceName)
        : "yandex-drops"
    readonly property int battery: root.activeDevice && root.activeDevice.batteryAvailable
        ? Math.round(root.activeDevice.battery * 100) : -1
    readonly property var audioCard: root.deviceAddress ? BluetoothService.cardFor(root.deviceAddress) : null
    readonly property string codecLabel: root.deviceAddress
        ? HeadphonePopupService.codecTextForAddress(root.deviceAddress, "")
        : ""
    readonly property color modelAccent: {
        for (const item of HeadphonePopupService.catalog)
            if (item.id === root.modelId)
                return item.accent
        return Theme.accent
    }

    // ── SCRIPTS ─────────────────────────────────────────────────────────────
    readonly property string eqScript: Quickshell.shellPath("scripts/headphone_eq.py")
    readonly property string ancScript: Quickshell.shellPath("scripts/headphone_anc.py")

    property int artPlaySeq: 0

    function togglePanel(): void {
        if (root.open) {
            root.closePanel()
        } else {
            root.openPanel()
        }
    }

    function openPanel(): void {
        // Hide connection toast if it's currently up so they don't overlap
        if (HeadphonePopupService.shown)
            HeadphonePopupService.hide()
        root.open = true
        root.artPlaySeq += 1
        BluetoothService.refreshAudioProfiles()
        root.refreshEqStatus()
        root.probeAnc()
    }

    function closePanel(): void {
        root.open = false
    }

    // ── EQUALIZER ACTIONS ───────────────────────────────────────────────────

    function refreshEqStatus(): void {
        eqStatusProc.command = [root.eqScript, "status"]
        if (!eqStatusProc.running)
            eqStatusProc.running = true
    }

    function restoreEqOnStartup(): void {
        eqStatusProc.command = [root.eqScript, "restore"]
        if (!eqStatusProc.running)
            eqStatusProc.running = true
    }

    function setEqEnabled(on: bool): void {
        root.eqEnabled = on
        eqApplyTimer.restart()
    }

    function selectPreset(presetId: string): void {
        const found = root.presets.find(p => p.id === presetId)
        if (!found)
            return
        root.eqPreset = found.id
        root.eqBands = found.bands.slice()
        // Automatically enable EQ when picking a non-flat preset
        if (presetId !== "flat" && !root.eqEnabled)
            root.eqEnabled = true
        eqApplyTimer.restart()
    }

    function setBand(index: int, value: real): void {
        if (index < 0 || index >= 6)
            return
        const clamped = Math.round(Math.max(-12, Math.min(12, value)) * 2) / 2
        const next = root.eqBands.slice()
        if (next[index] === clamped)
            return
        next[index] = clamped
        root.eqBands = next
        root.eqPreset = "custom"
        if (!root.eqEnabled)
            root.eqEnabled = true
        eqApplyTimer.restart()
    }

    function resetEq(): void {
        root.eqPreset = "flat"
        root.eqBands = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        eqApplyTimer.restart()
    }

    function flushEq(): void {
        const b = root.eqBands
        eqApplyProc.command = [
            root.eqScript, "apply",
            root.eqEnabled ? "1" : "0",
            root.eqPreset || "custom",
            String(b[0] ?? 0), String(b[1] ?? 0), String(b[2] ?? 0),
            String(b[3] ?? 0), String(b[4] ?? 0), String(b[5] ?? 0)
        ]
        if (eqApplyProc.running) {
            root.pendingEqFlush = true
            return
        }
        root.eqBusy = true
        eqApplyProc.running = true
    }

    property bool pendingEqFlush: false

    readonly property Timer eqApplyTimer: Timer {
        interval: 90
        onTriggered: root.flushEq()
    }

    readonly property Process eqStatusProc: Process {
        command: [root.eqScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data && data.ok) {
                        root.eqEnabled = !!data.enabled
                        root.eqPreset = data.preset || "flat"
                        if (Array.isArray(data.bands) && data.bands.length === 6)
                            root.eqBands = data.bands.map(v => Number(v) || 0)
                    }
                } catch (e) {
                    console.warn("EQ status parse failed:", e)
                }
            }
        }
    }

    readonly property Process eqApplyProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.eqBusy = false
                if (root.pendingEqFlush) {
                    root.pendingEqFlush = false
                    root.flushEq()
                }
            }
        }
        onExited: {
            root.eqBusy = false
        }
    }

    // ── ANC ACTIONS ─────────────────────────────────────────────────────────

    function probeAnc(): void {
        root.ancError = ""
        if (!root.hasDevice) {
            root.ancSupported = false
            root.ancReason = ""
            root.batteryLeft = -1
            root.batteryRight = -1
            root.batteryCase = -1
            return
        }
        ancProbeProc.command = [root.ancScript, "probe", root.deviceAddress, root.modelId, root.deviceName]
        if (!ancProbeProc.running)
            ancProbeProc.running = true
    }

    function setAncMode(mode: string): void {
        if (!root.hasDevice || !root.ancSupported)
            return
        root.ancMode = mode
        root.ancError = ""
        if (root.ancBusy) {
            root.pendingAncMode = mode
            return
        }
        root.pendingAncMode = ""
        root.ancBusy = true
        ancSetProc.command = [root.ancScript, "set", root.deviceAddress, root.modelId, mode, root.deviceName]
        ancSetProc.running = true
    }

    function flushPendingAnc(): void {
        if (root.pendingAncMode !== "" && !root.ancBusy) {
            const next = root.pendingAncMode
            root.pendingAncMode = ""
            root.setAncMode(next)
        }
    }

    readonly property Process ancProbeProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data && data.ok) {
                        root.ancSupported = !!data.supported
                        root.ancReason = data.reason || ""
                        if (Array.isArray(data.modes) && data.modes.length > 0
                                && data.modes.join(",") !== root.ancModes.join(","))
                            root.ancModes = data.modes
                        if (data.currentMode && !root.ancBusy && root.pendingAncMode === "")
                            root.ancMode = data.currentMode
                        root.batteryLeft = typeof data.batteryLeft === "number" ? data.batteryLeft : -1
                        root.batteryRight = typeof data.batteryRight === "number" ? data.batteryRight : -1
                        root.batteryCase = typeof data.batteryCase === "number" ? data.batteryCase : -1
                    }
                } catch (e) {
                    console.warn("ANC probe parse failed:", e)
                }
            }
        }
    }

    readonly property Process ancSetProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.ancBusy = false
                try {
                    const data = JSON.parse(text)
                    if (data && data.ok && data.mode && root.pendingAncMode === "") {
                        root.ancMode = data.mode
                    } else if (data && !data.ok) {
                        root.ancError = data.error || Tr.t("Could not switch ANC")
                        ancErrorClearTimer.restart()
                    }
                } catch (e) {
                    root.ancError = Tr.t("Invalid ANC response")
                    ancErrorClearTimer.restart()
                }
                root.flushPendingAnc()
            }
        }
        onExited: {
            root.ancBusy = false
            root.flushPendingAnc()
        }
    }

    readonly property Timer ancErrorClearTimer: Timer {
        interval: 3500
        onTriggered: root.ancError = ""
    }

    onDeviceAddressChanged: {
        root.probeAnc()
        // If EQ is enabled and a headphone connects/disconnects, re-route EQ cleanly
        if (root.eqEnabled)
            rerouteTimer.restart()
    }

    readonly property Timer rerouteTimer: Timer {
        interval: 1400
        onTriggered: {
            if (root.eqEnabled)
                root.flushEq()
        }
    }

    Component.onCompleted: {
        root.restoreEqOnStartup()
        root.probeAnc()
    }
}
