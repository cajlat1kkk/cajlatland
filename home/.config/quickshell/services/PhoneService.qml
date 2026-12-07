pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/phone.py")

    property bool available: false
    property bool ready: false
    property var devices: []

    readonly property int panelWidth: 520
    readonly property int panelHeight: 340

    readonly property Process query: Process {
        command: ["python3", root.script, "list"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    root.available = Boolean(data.available)
                    root.devices = Array.isArray(data.devices) ? data.devices : []
                } catch (err) {
                    root.available = false
                    root.devices = []
                }
                root.ready = true
            }
        }
    }

    readonly property Process action: Process {
        onExited: root.refresh()
    }

    function refresh(): void {
        if (!root.query.running)
            root.query.running = true
    }

    function ring(deviceId: string): void {
        Quickshell.execDetached(["python3", root.script, "ring", deviceId])
    }

    function ping(deviceId: string): void {
        Quickshell.execDetached(["python3", root.script, "ping", deviceId])
    }

    function sendClipboard(deviceId: string): void {
        Quickshell.execDetached(["python3", root.script, "clipboard", deviceId])
    }

    function shareFile(deviceId: string, path: string): void {
        if (!path)
            return
        Quickshell.execDetached(["python3", root.script, "share", deviceId, path])
    }
}
