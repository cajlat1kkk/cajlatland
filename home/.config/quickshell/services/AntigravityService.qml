// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   A N T I G R A V I T Y   S E R V I C E                                  │
// │   Antigravity quota limits via `agy usage --json`                        │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../theme"

Singleton {
    id: root

    readonly property int pollInterval: 300000

    property int watchers: 0
    property bool available: false
    property string plan: ""
    property real observed: 0
    // `{ name, minutes, used, resets }`, shorter windows first.
    property var limits: []

    // Stay idle until a bar/desktop/panel consumer subscribes.

    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
        enabled: root.watchers > 0
    }

    // `resets === 0` means the bucket is at 100% remaining (0% used, window
    // hasn't started yet), so it is still a known live reading.
    function current(limit: var): bool {
        if (!limit)
            return false
        if (limit.resets <= 0)
            return true
        return limit.resets * 1000 > root.clock.date.getTime()
    }

    readonly property var live: root.limits.filter(limit => root.current(limit))

    readonly property real gauge: root.live.reduce((worst, limit) => Math.max(worst, limit.used), 0)
    readonly property bool measured: root.live.length > 0

    readonly property var fullest: root.live.reduce(
        (worst, limit) => worst === null || limit.used > worst.used ? limit : worst, null)

    readonly property string fullestName: root.fullest ? root.fullest.name.toLowerCase() : ""

    // "77%", or a dash when nothing is available.
    readonly property string figure: root.measured ? `${Math.round(root.gauge * 100)}%` : "—"

    function windowLine(limit: var): string {
        if (!limit)
            return ""
        if (limit.resets <= 0)
            return limit.name.toLowerCase()
        const left = limit.resets * 1000 - root.clock.date.getTime()
        const minutes = Math.ceil(left / 60000)
        const when = minutes <= 0 ? Tr.t("renewed")
            : minutes < 60 ? Tr.t("resets in %1 min").arg(minutes)
            : minutes < 24 * 60 ? Tr.t("resets in %1 h").arg(Math.floor(minutes / 60))
            : Tr.t("resets %1").arg(Tr.date(new Date(Math.round(limit.resets / 60) * 60000), "ddd HH:mm"))
        return `${limit.name.toLowerCase()} · ${when}`
    }

    readonly property color tint: {
        if (!root.measured)
            return Theme.indicator
        if (root.gauge >= 0.85)
            return Theme.indicatorBad
        if (root.gauge >= 0.6)
            return Theme.indicatorWarn
        return Theme.indicator
    }

    readonly property string age: {
        if (root.observed <= 0)
            return ""
        const minutes = Math.floor((root.clock.date.getTime() - root.observed * 1000) / 60000)
        if (minutes < 1)
            return Tr.t("read just now")
        if (minutes < 60)
            return Tr.t("read %1 min ago").arg(minutes)
        if (minutes < 24 * 60)
            return Tr.t("read %1 h ago").arg(Math.floor(minutes / 60))
        return Tr.t("read %1").arg(Tr.date(new Date(root.observed * 1000), "ddd d MMM"))
    }

    function subscribe(): void {
        root.watchers += 1
        root.refresh()
    }

    function release(): void {
        root.watchers = Math.max(0, root.watchers - 1)
    }

    function refresh(): void {
        root.query.running = true
    }

    readonly property Timer poller: Timer {
        interval: root.pollInterval
        repeat: true
        running: root.watchers > 0
        onTriggered: root.refresh()
    }

    readonly property Process query: Process {
        command: [Quickshell.shellPath("scripts/antigravity_usage.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                let report = null
                try {
                    report = JSON.parse(text)
                } catch (error) {
                    console.warn("Cannot parse the Antigravity usage report:", error)
                    return
                }
                root.available = report.available === true
                if (!root.available)
                    return
                root.plan = report.plan ?? ""
                root.observed = report.observed ?? 0
                root.limits = (report.limits ?? []).slice()
            }
        }
    }
}
