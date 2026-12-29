// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   C O R E   S E R V I C E                                                │
// │   persistent IPC bridge to Rust cajlatland-core daemon                   │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string xdgCacheBin: {
        const xdg = Quickshell.env("XDG_CACHE_HOME")
        return xdg ? `${xdg}/cajlatland-core/build/release/cajlatland-core` : ""
    }
    readonly property string homeCacheBin: `${Quickshell.env("HOME")}/.cache/cajlatland-core/build/release/cajlatland-core`
    readonly property string shellRelBin: String(Quickshell.shellPath("../../.local/bin/cajlatland-core")).replace(/^file:\/\//, "")
    readonly property string bin: `${Quickshell.env("HOME")}/.local/bin/cajlatland-core`

    property bool ready: false
    property int nextId: 1
    property var pending: ({})

    signal indexUpdated(int apps, int wallpapers, int files)
    signal fsChanged(int count, var paths)

    readonly property Process daemon: Process {
        id: daemon
        stdinEnabled: true
        command: ["sh", "-c",
            `for cand in "${root.xdgCacheBin}" "${root.homeCacheBin}" "${root.shellRelBin}" "${root.bin}"; do `
            + `if [ -n "$cand" ] && [ -x "$cand" ]; then exec "$cand" daemon; fi; `
            + `done; exit 1`]
        running: true

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => root.handleLine(line)
        }

        onExited: {
            root.ready = false
            root.pending = ({})
        }
    }

    function handleLine(raw: string): void {
        if (!raw || raw.trim() === "")
            return
        let msg
        try {
            msg = JSON.parse(raw)
        } catch (err) {
            return
        }
        if (msg.event === "ready") {
            root.ready = true
            return
        }
        if (msg.event === "index_updated") {
            root.indexUpdated(msg.apps ?? 0, msg.wallpapers ?? 0, msg.files ?? 0)
            return
        }
        if (msg.event === "fs_changed") {
            root.fsChanged(msg.count ?? 0, msg.paths ?? [])
            return
        }
        const id = msg.id
        if (id !== undefined && root.pending[id]) {
            const cb = root.pending[id]
            delete root.pending[id]
            cb(msg)
        }
    }

    function request(payload: var, callback: var): int {
        if (!root.daemon.running || !root.ready)
            return -1
        const id = root.nextId++
        const frame = Object.assign({}, payload, { id: id })
        if (callback)
            root.pending[id] = callback
        root.daemon.write(JSON.stringify(frame) + "\n")
        return id
    }
}
