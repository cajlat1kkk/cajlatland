// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   H E A D P H O N E   P O P U P   S E R V I C E                          │
// │   detects Bluetooth headphones and drives the connection animation       │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell

import "../theme"

Singleton {
    id: root

    // Catalog of supported custom-drawn headphone models.
    readonly property var catalog: [
        {
            id: "yandex-drops",
            shortLabel: "Yandex Drops",
            displayName: "Yandex Drops",
            brand: "Yandex",
            accent: "#a78bfa",
            defaultCodec: "AAC",
            defaultBattery: 85,
            isOverEar: false
        },
        {
            id: "airpods",
            shortLabel: "AirPods",
            displayName: "Apple AirPods Pro",
            brand: "Apple",
            accent: "#7dd3fc",
            defaultCodec: "AAC",
            defaultBattery: 94,
            isOverEar: false
        },
        {
            id: "airpods-max",
            shortLabel: "AirPods Max",
            displayName: "Apple AirPods Max",
            brand: "Apple",
            accent: "#cbd5e1",
            defaultCodec: "AAC",
            defaultBattery: 88,
            isOverEar: true
        },
        {
            id: "sony-xm3",
            shortLabel: "Sony XM3",
            displayName: "Sony WF-1000XM3",
            brand: "Sony",
            accent: "#d4a276",
            defaultCodec: "AAC",
            defaultBattery: 82,
            isOverEar: false
        },
        {
            id: "sony-xm4",
            shortLabel: "Sony XM4",
            displayName: "Sony WF-1000XM4",
            brand: "Sony",
            accent: "#c99a6b",
            defaultCodec: "LDAC",
            defaultBattery: 91,
            isOverEar: false
        },
        {
            id: "sony-xm5",
            shortLabel: "Sony XM5",
            displayName: "Sony WF-1000XM5",
            brand: "Sony",
            accent: "#dfc298",
            defaultCodec: "LDAC",
            defaultBattery: 96,
            isOverEar: false
        }
    ]

    property bool shown: false
    property bool previewMode: false
    property bool tourActive: false
    property int tourIndex: 0
    property bool hovered: false
    property string modelId: "yandex-drops"
    property string deviceName: "Yandex Drops"
    property string deviceAddress: ""
    property int battery: -1
    property string codecLabel: "A2DP · AAC"
    property int playSeq: 0

    // Prevents firing a popup during initial shell startup.
    property bool armed: false
    property var knownConnected: []

    readonly property var activeSpec: {
        for (const item of root.catalog)
            if (item.id === root.modelId)
                return item
        return {
            id: "generic",
            shortLabel: "Bluetooth",
            displayName: root.deviceName || "Bluetooth Headphones",
            brand: "Bluetooth",
            accent: Theme.accent,
            defaultCodec: "A2DP",
            defaultBattery: -1,
            isOverEar: false
        }
    }

    function normalizeModelId(raw: string): string {
        const s = (raw || "").trim().toLowerCase().replace(/_/g, "-")
        if (s === "airpods-max" || s === "airpodsmax" || s === "max")
            return "airpods-max"
        if (s === "airpods" || s === "airpods-pro" || s === "apple")
            return "airpods"
        if (s === "yandex-drops" || s === "yandex" || s === "drops"
                || s === "\u044f\u043d\u0434\u0435\u043a\u0441-\u0434\u0440\u043e\u043f\u0441"
                || s === "\u0434\u0440\u043e\u043f\u0441")
            return "yandex-drops"
        if (s === "sony-xm3" || s === "xm3" || s === "wf-1000xm3")
            return "sony-xm3"
        if (s === "sony-xm4" || s === "xm4" || s === "wf-1000xm4")
            return "sony-xm4"
        if (s === "sony-xm5" || s === "xm5" || s === "wf-1000xm5")
            return "sony-xm5"
        if (s === "generic")
            return "generic"
        return ""
    }

    function detectModel(name: string): string {
        const n = (name || "").toLowerCase()
        if (/airpods\s*max/.test(n))
            return "airpods-max"
        if (/airpods/.test(n))
            return "airpods"
        if (/\u044f\u043d\u0434\u0435\u043a\u0441\s*\u0434\u0440\u043e\u043f\u0441|yandex\s*drops|\u0434\u0440\u043e\u043f\u0441|yd-?drops/.test(n))
            return "yandex-drops"
        if (/wf-?1000\s*xm3|xm3/.test(n))
            return "sony-xm3"
        if (/wf-?1000\s*xm4|xm4/.test(n))
            return "sony-xm4"
        if (/wf-?1000\s*xm5|xm5/.test(n))
            return "sony-xm5"
        return "generic"
    }

    function isHeadphoneDevice(device: var): bool {
        if (!device)
            return false
        const icon = (device.icon || "").toLowerCase()
        if (icon === "audio-headset" || icon === "audio-headphones")
            return true
        return root.detectModel(device.name || device.deviceName || "") !== "generic"
    }

    function codecTextForAddress(address: string, fallbackCodec: string): string {
        if (!address)
            return fallbackCodec ? `A2DP · ${fallbackCodec}` : "A2DP"
        const card = BluetoothService.cardFor(address)
        if (!card || !card.active)
            return fallbackCodec ? `A2DP · ${fallbackCodec}` : "Bluetooth Audio"
        const active = (card.active || "").toLowerCase()
        if (active.indexOf("ldac") >= 0) return "A2DP · LDAC"
        if (active.indexOf("aptx_hd") >= 0) return "A2DP · aptX HD"
        if (active.indexOf("aptx") >= 0) return "A2DP · aptX"
        if (active.indexOf("sbc_xq") >= 0) return "A2DP · SBC-XQ"
        if (active.indexOf("aac") >= 0) return "A2DP · AAC"
        if (active.indexOf("sbc") >= 0) return "A2DP · SBC"
        if (active === "a2dp-sink") return "A2DP · AAC"
        if (active.indexOf("headset") >= 0 || active.indexOf("handsfree") >= 0)
            return Tr.t("HFP · Headset")
        return "Bluetooth Audio"
    }

    function showForDevice(device: var): void {
        if (!device)
            return
        tourTimer.stop()
        root.tourActive = false
        const name = device.name || device.deviceName || "Bluetooth"
        const detected = root.detectModel(name)
        root.previewMode = false
        root.modelId = detected
        root.deviceName = name
        root.deviceAddress = device.address || ""
        root.battery = device.batteryAvailable ? Math.round(device.battery * 100) : -1
        root.codecLabel = root.codecTextForAddress(root.deviceAddress, root.activeSpec.defaultCodec)
        root.playSeq += 1
        root.shown = true
        BluetoothService.refreshAudioProfiles()
        codecRefreshTimer.restart()
        dismissTimer.interval = 5000
        dismissTimer.restart()
    }

    function showPreview(requestedModel: string): void {
        tourTimer.stop()
        root.tourActive = false
        let id = root.normalizeModelId(requestedModel)
        if (!id) {
            // If a real supported headphone is connected right now, open on it.
            const live = BluetoothService.connectedDevices.find(d => root.isHeadphoneDevice(d))
            id = live ? root.detectModel(live.name || "") : "yandex-drops"
            if (id === "generic")
                id = "yandex-drops"
        }

        const spec = root.catalog.find(item => item.id === id) ?? root.catalog[0]
        const liveMatch = BluetoothService.connectedDevices.find(
            d => root.detectModel(d.name || "") === spec.id)

        root.previewMode = true
        root.modelId = spec.id
        root.deviceName = liveMatch ? (liveMatch.name || spec.displayName) : spec.displayName
        root.deviceAddress = liveMatch ? (liveMatch.address || "") : ""
        root.battery = liveMatch && liveMatch.batteryAvailable
            ? Math.round(liveMatch.battery * 100) : spec.defaultBattery
        root.codecLabel = liveMatch
            ? root.codecTextForAddress(liveMatch.address, spec.defaultCodec)
            : `A2DP · ${spec.defaultCodec}`
        root.playSeq += 1
        root.shown = true
        dismissTimer.stop()
    }

    function startTour(): void {
        root.tourIndex = 0
        root.showPreview(root.catalog[0].id)
        root.tourActive = true
        tourTimer.restart()
    }

    function stopTour(): void {
        tourTimer.stop()
        root.tourActive = false
    }

    function replay(): void {
        root.playSeq += 1
        if (!root.previewMode)
            dismissTimer.restart()
    }

    function hide(): void {
        dismissTimer.stop()
        tourTimer.stop()
        root.tourActive = false
        root.shown = false
        root.previewMode = false
    }

    readonly property Timer armTimer: Timer {
        interval: 800
        running: true
        onTriggered: {
            root.knownConnected = BluetoothService.connectedDevices.map(d => d.address)
            root.armed = true
        }
    }

    readonly property Timer dismissTimer: Timer {
        interval: 5000
        onTriggered: {
            if (!root.previewMode)
                root.hide()
        }
    }

    readonly property Timer tourTimer: Timer {
        interval: 2800
        repeat: true
        onTriggered: {
            if (!root.shown || !root.tourActive) {
                tourTimer.stop()
                return
            }
            const next = root.tourIndex + 1
            if (next >= root.catalog.length) {
                // End on the first / currently connected model
                tourTimer.stop()
                root.tourActive = false
                root.showPreview("")
                return
            }
            root.tourIndex = next
            const spec = root.catalog[next]
            const liveMatch = BluetoothService.connectedDevices.find(
                d => root.detectModel(d.name || "") === spec.id)
            root.modelId = spec.id
            root.deviceName = liveMatch ? (liveMatch.name || spec.displayName) : spec.displayName
            root.deviceAddress = liveMatch ? (liveMatch.address || "") : ""
            root.battery = liveMatch && liveMatch.batteryAvailable
                ? Math.round(liveMatch.battery * 100) : spec.defaultBattery
            root.codecLabel = liveMatch
                ? root.codecTextForAddress(liveMatch.address, spec.defaultCodec)
                : `A2DP · ${spec.defaultCodec}`
            root.playSeq += 1
        }
    }

    // PipeWire card profile appears ~1s after BlueZ reports connected.
    readonly property Timer codecRefreshTimer: Timer {
        interval: 1100
        onTriggered: {
            BluetoothService.refreshAudioProfiles()
            if (root.shown && root.deviceAddress)
                root.codecLabel = root.codecTextForAddress(root.deviceAddress, root.activeSpec.defaultCodec)
        }
    }

    readonly property Connections btConnections: Connections {
        target: BluetoothService

        function onConnectedDevicesChanged(): void {
            const devices = BluetoothService.connectedDevices
            const added = devices.find(device => !root.knownConnected.includes(device.address))
            root.knownConnected = devices.map(device => device.address)

            if (added && root.armed && root.isHeadphoneDevice(added)) {
                root.showForDevice(added)
            } else if (root.shown && !root.previewMode && root.deviceAddress) {
                const stillThere = devices.find(d => d.address === root.deviceAddress)
                if (!stillThere)
                    root.hide()
                else if (stillThere.batteryAvailable)
                    root.battery = Math.round(stillThere.battery * 100)
            }
        }

        function onAudioCardsChanged(): void {
            if (root.shown && root.deviceAddress)
                root.codecLabel = root.codecTextForAddress(root.deviceAddress, root.activeSpec.defaultCodec)
        }
    }
}
