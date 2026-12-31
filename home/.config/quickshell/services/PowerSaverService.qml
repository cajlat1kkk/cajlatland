// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P O W E R   S A V E R   S E R V I C E                                  │
// │   auto-60 Hz battery saver, battery history and Quiet / Night mode       │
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

    // ── DISPLAY REFRESH-RATE SAVER ──────────────────────────────────────────

    readonly property var targetMonitor: {
        const list = MonitorService.monitors ?? []
        if (list.length === 0)
            return null
        const primary = list.find(m => m.name === MonitorService.effectivePrimaryName && !m.disabled)
        const internal = list.find(m => /^(eDP|LVDS|DSI)/i.test(m.name || "") && !m.disabled)
        return internal ?? primary ?? list.find(m => !m.disabled) ?? null
    }

    function parseModes(monitor: var): var {
        if (!monitor || !Array.isArray(monitor.availableModes))
            return []
        const out = []
        for (const raw of monitor.availableModes) {
            const m = /^(\d+)x(\d+)@([\d.]+)/.exec(String(raw))
            if (!m)
                continue
            out.push({ w: Number(m[1]), h: Number(m[2]), hz: Number(m[3]), raw: String(raw) })
        }
        return out
    }

    readonly property var refreshPair: {
        const mon = root.targetMonitor
        if (!mon)
            return { supported: false, currentHz: 0, highHz: 0, lowHz: 0, highMode: "", lowMode: "" }
        const w = Number(mon.width) || 0
        const h = Number(mon.height) || 0
        const currentHz = Number(mon.refreshRate) || 0
        const matching = root.parseModes(mon).filter(m => m.w === w && m.h === h)
        if (matching.length < 2)
            return { supported: false, currentHz: currentHz, highHz: currentHz, lowHz: 0, highMode: "", lowMode: "" }
        const low = matching.find(m => m.hz >= 58 && m.hz <= 62)
            ?? matching.reduce((best, cur) => (!best || cur.hz < best.hz ? cur : best), null)
        const high = matching.reduce((best, cur) => (!best || cur.hz > best.hz ? cur : best), null)
        if (!low || !high || high.hz - low.hz < 15)
            return { supported: false, currentHz: currentHz, highHz: currentHz, lowHz: 0, highMode: "", lowMode: "" }
        return {
            supported: true,
            currentHz: currentHz,
            highHz: Math.round(high.hz),
            lowHz: Math.round(low.hz),
            highMode: `${w}x${h}@${high.hz.toFixed(2)}`,
            lowMode: `${w}x${h}@${low.hz.toFixed(2)}`
        }
    }

    readonly property bool canLowerRefresh: root.refreshPair.supported
    readonly property string currentHzLabel: root.refreshPair.currentHz > 0
        ? `${Math.round(root.refreshPair.currentHz)} Hz` : "—"
    readonly property string nativeHzLabel: root.refreshPair.highHz > 0
        ? `${root.refreshPair.highHz} Hz` : "—"

    readonly property bool onBatteryPower:
        BatteryService.available && !BatteryService.charging && !BatteryService.full

    readonly property bool lowRefreshWanted:
        root.canLowerRefresh && (SettingsService.battery60HzActive
            || (SettingsService.autoBatteryRefreshRate && root.onBatteryPower))

    property bool appliedLowRefresh: false

    function applyRefreshMode(low: bool): void {
        const mon = root.targetMonitor
        if (!mon || !root.canLowerRefresh)
            return
        const targetMode = low ? root.refreshPair.lowMode : root.refreshPair.highMode
        if (!targetMode)
            return
        const target = mon.description ? `desc:${mon.description}` : mon.name
        const escaped = target.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
        const scale = mon.scale || 1
        const chunk = `hl.monitor({ output = "${escaped}", mode = "${targetMode}", scale = ${scale} })`
        refreshProc.command = ["hyprctl", "eval", chunk]
        refreshProc.running = true
        root.appliedLowRefresh = low
        refreshReloadTimer.restart()
    }

    function syncRefreshRate(): void {
        if (!SettingsService.arrived || !MonitorService.loaded || !root.canLowerRefresh)
            return
        if (root.lowRefreshWanted && !root.appliedLowRefresh)
            root.applyRefreshMode(true)
        else if (!root.lowRefreshWanted && root.appliedLowRefresh)
            root.applyRefreshMode(false)
    }

    function toggle60Hz(): void {
        const next = !SettingsService.battery60HzActive
        SettingsService.set("battery60HzActive", next)
        if (root.canLowerRefresh)
            root.applyRefreshMode(next || (SettingsService.autoBatteryRefreshRate && root.onBatteryPower))
    }

    onLowRefreshWantedChanged: root.syncRefreshRate()

    readonly property Timer refreshReloadTimer: Timer {
        interval: 600
        onTriggered: MonitorService.load()
    }

    readonly property Process refreshProc: Process {}

    // ── BATTERY HISTORY RING BUFFER (24 SAMPLES) ────────────────────────────

    property var batteryHistory: []

    function recordBatterySample(): void {
        if (!BatteryService.available)
            return
        const entry = {
            percent: BatteryService.percent,
            watts: Number(BatteryService.watts.toFixed(1)),
            charging: BatteryService.charging || BatteryService.full,
            time: Qt.formatDateTime(new Date(), "HH:mm")
        }
        const next = root.batteryHistory.slice()
        const last = next.length > 0 ? next[next.length - 1] : null
        if (last && last.percent === entry.percent && last.charging === entry.charging
                && Math.abs(last.watts - entry.watts) < 0.8 && next.length > 1) {
            next[next.length - 1] = entry
        } else {
            next.push(entry)
            while (next.length > 24)
                next.shift()
        }
        root.batteryHistory = next
    }

    readonly property Timer historyTimer: Timer {
        interval: SettingsService.lowRamMode ? 180000 : 120000
        repeat: true
        running: BatteryService.available
        onTriggered: root.recordBatterySample()
    }

    readonly property Connections batteryWatch: Connections {
        target: BatteryService
        function onPercentChanged(): void { root.recordBatterySample() }
        function onChargingChanged(): void { root.recordBatterySample() }
    }

    // ── ONE-CLICK QUIET / NIGHT MODE ────────────────────────────────────────

    readonly property bool quietNightActive: SettingsService.quietNightMode

    function toggleQuietNight(): void {
        if (!SettingsService.quietNightMode) {
            const snapshot = {
                nightLight: SunsetService.on,
                dnd: SettingsService.doNotDisturb,
                power: SystemService.powerProfile
            }
            SettingsService.set("quietNightRestore", JSON.stringify(snapshot))
            SettingsService.set("quietNightMode", true)
            if (SunsetService.available && !SunsetService.on)
                SunsetService.toggle()
            if (!SettingsService.doNotDisturb)
                SettingsService.set("doNotDisturb", true)
            if (SystemService.powerAvailable && SystemService.powerProfile !== "power-saver")
                SystemService.setPower("power-saver")
        } else {
            let prev = null
            try {
                prev = JSON.parse(SettingsService.quietNightRestore || "null")
            } catch (err) {
                prev = null
            }
            SettingsService.set("quietNightMode", false)
            if (prev) {
                if (SunsetService.available && SunsetService.on !== !!prev.nightLight)
                    SunsetService.toggle()
                if (typeof prev.dnd === "boolean")
                    SettingsService.set("doNotDisturb", prev.dnd)
                if (SystemService.powerAvailable && prev.power && SystemService.powerProfile !== prev.power)
                    SystemService.setPower(prev.power)
            }
        }
    }

    Component.onCompleted: {
        if (BatteryService.available)
            root.recordBatterySample()
        if (MonitorService.monitors.length === 0)
            MonitorService.load()
        Qt.callLater(root.syncRefreshRate)
    }
}
