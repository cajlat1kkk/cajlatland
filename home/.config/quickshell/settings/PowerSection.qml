// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P O W E R   S E C T I O N                                              │
// │   Windows 11 Power & battery + Memory & performance dashboard            │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import "../theme"
import "../services"
import "../components"

SettingsSection {
    id: root

    property string tab: "power"

    property var memReport: ({
        memory: { total: 0, used: 0, available: 0, swapTotal: 0, swapUsed: 0 },
        shellRss: 0,
        helpersRss: 0,
        coreRss: 0,
        top: []
    })
    property string trimNote: ""
    property bool trimming: false

    Component.onCompleted: {
        LaptopPowerService.subscribe()
        if (root.tab === "memory")
            root.refreshMemory()
    }
    Component.onDestruction: LaptopPowerService.release()

    onTabChanged: {
        if (root.tab === "memory")
            root.refreshMemory()
    }

    function fmtMib(bytes: real): string {
        return `${(Math.max(0, bytes) / 1048576).toFixed(0)} MiB`
    }

    function fmtGib(bytes: real): string {
        return `${(Math.max(0, bytes) / 1073741824).toFixed(1)} GiB`
    }

    function refreshMemory(): void {
        if (memProc.running)
            return
        memProc.command = ["/usr/bin/python3", Quickshell.shellPath("scripts/memory_manager.py"), "status"]
        memProc.running = true
    }

    function trimCache(): void {
        if (root.trimming)
            return
        root.trimming = true
        root.trimNote = ""
        try {
            gc()
        } catch (err) {}
        trimProc.command = ["/usr/bin/python3", Quickshell.shellPath("scripts/memory_manager.py"), "trim"]
        trimProc.running = true
    }

    Timer {
        interval: 4000
        repeat: true
        running: root.visible && root.tab === "memory"
        onTriggered: root.refreshMemory()
    }

    Process {
        id: memProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data && data.memory)
                        root.memReport = data
                } catch (err) {}
            }
        }
    }

    Process {
        id: trimProc
        onExited: root.trimming = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data && data.memory) {
                        root.memReport = data
                        const freed = Number(data.freedBytes) || 0
                        root.trimNote = freed > 0
                            ? Tr.t("Freed %1 of cached files").arg(root.fmtMib(freed))
                            : Tr.t("Cache trimmed")
                    }
                } catch (err) {
                    root.trimNote = Tr.t("Cache trimmed")
                }
            }
        }
    }

    readonly property var serviceStates: [
        { name: Tr.t("Weather"), active: WeatherService.watchers > 0 },
        { name: Tr.t("Markets"), active: MarketsService.watchers > 0 },
        { name: "GitHub", active: GithubService.watchers > 0 },
        { name: Tr.t("Containers"), active: ContainersService.watchers > 0 },
        { name: Tr.t("Virtual machines"), active: VmService.watchers > 0 || VmService.running.length > 0 },
        { name: Tr.t("AI quota"), active: ClaudeService.watchers > 0 || CodexService.watchers > 0 || AntigravityService.watchers > 0 }
    ]

    readonly property var idleChoices: [
        { id: "0", label: Tr.t("Never") },
        { id: "5", label: Tr.t("5 min") },
        { id: "10", label: Tr.t("10 min") },
        { id: "15", label: Tr.t("15 min") },
        { id: "30", label: Tr.t("30 min") }
    ]

    // ── POWER & BATTERY TAB ─────────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.tab === "power"
        spacing: 20

        // Windows 11 Battery Hero Card + 24-bar usage chart
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: heroCol.implicitHeight + 36
            radius: 10
            color: Theme.cardBg
            border.color: Theme.cardBorder
            border.width: 1

            ColumnLayout {
                id: heroCol
                anchors.fill: parent
                anchors.margins: 18
                spacing: 16

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        Layout.preferredWidth: 54
                        Layout.preferredHeight: 54
                        radius: 12
                        color: BatteryService.available && BatteryService.low
                            ? Qt.alpha(Theme.indicatorBad, 0.16)
                            : Theme.accentWash
                        border.color: BatteryService.available && BatteryService.low
                            ? Qt.alpha(Theme.indicatorBad, 0.45)
                            : Theme.accentBorder
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: BatteryService.available ? BatteryService.icon : "󰚥"
                            font.family: Theme.fontMono
                            font.pixelSize: 26
                            color: BatteryService.available
                                ? (BatteryService.low ? Theme.indicatorBad : Theme.panelAccent)
                                : Theme.panelAccent
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            spacing: 10

                            Text {
                                text: BatteryService.available
                                    ? `${BatteryService.percent}%`
                                    : Tr.t("AC power")
                                font.family: Theme.fontFamily
                                font.pixelSize: 26
                                font.weight: Font.DemiBold
                                color: Theme.panelText
                            }

                            Rectangle {
                                visible: BatteryService.available && BatteryService.watts > 0.1
                                implicitWidth: wattText.implicitWidth + 14
                                implicitHeight: 22
                                radius: Theme.radiusPill
                                color: Theme.controlBg
                                border.color: Theme.cardBorder
                                border.width: 1

                                Text {
                                    id: wattText
                                    anchors.centerIn: parent
                                    text: `${BatteryService.watts.toFixed(1)} W`
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    color: Theme.panelAccent
                                }
                            }
                        }

                        Text {
                            text: {
                                if (!BatteryService.available)
                                    return Tr.t("Running on external power")
                                const bits = [BatteryService.stateWord]
                                if (BatteryService.estimate !== "")
                                    bits.push(BatteryService.estimate)
                                if (BatteryService.healthKnown)
                                    bits.push(Tr.t("Health %1%").arg(BatteryService.health))
                                return bits.filter(b => b !== "").join(" · ")
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.panelMuted
                        }
                    }

                    PillButton {
                        lucideIcon: "zap"
                        text: PowerSaverService.quietNightActive ? Tr.t("Quiet night: On") : Tr.t("Quiet night")
                        active: PowerSaverService.quietNightActive
                        onClicked: PowerSaverService.toggleQuietNight()
                    }
                }

                // Battery bar + 24-sample discharge history
                ColumnLayout {
                    visible: BatteryService.available
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        height: 8
                        radius: 4
                        color: Theme.controlBg

                        Rectangle {
                            width: parent.width * Math.max(0.02, Math.min(1, BatteryService.percent / 100))
                            height: parent.height
                            radius: 4
                            color: BatteryService.low ? Theme.indicatorBad
                                : (BatteryService.charging ? Theme.indicatorGood : Theme.accent)
                            Behavior on width { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }
                        }
                    }

                    Item {
                        visible: PowerSaverService.batteryHistory.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62

                        Row {
                            anchors.fill: parent
                            anchors.topMargin: 6
                            spacing: 4

                            Repeater {
                                model: PowerSaverService.batteryHistory

                                Item {
                                    required property var modelData
                                    width: Math.max(6, (parent.width - 4 * Math.max(0, 23)) / 24)
                                    height: parent.height

                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        width: parent.width
                                        height: Math.max(4, parent.height * Math.max(0.04, Math.min(1, modelData.percent / 100)))
                                        radius: 3
                                        color: modelData.charging ? Theme.indicatorGood : Theme.accent
                                        opacity: 0.85
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: PowerSaverService.batteryHistory.length > 0
                        text: Tr.t("Recent battery level history (%1 samples)").arg(PowerSaverService.batteryHistory.length)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.panelDim
                    }
                }
            }
        }

        // Power Mode & Battery Care
        SettingGroup {
            title: Tr.t("Power mode")

            SettingRow {
                icon: "zap"
                label: Tr.t("Power profile")
                reading: SystemService.powerAvailable
                    ? Tr.t("Balances performance and battery life")
                    : Tr.t("power-profiles-daemon not available")
                locked: !SystemService.powerAvailable

                SegmentedControl {
                    options: SystemService.powerProfiles.map(entry => ({ id: entry.id, label: Tr.t(entry.label) }))
                    current: SystemService.powerProfile
                    onSelected: id => SystemService.setPower(id)
                }
            }

            SettingRow {
                visible: SystemService.batteryLimitSupported
                icon: "shield"
                label: Tr.t("Battery charge limit (80%)")
                reading: Tr.t("Protects battery health when plugged in most of the time")

                ToggleSwitch {
                    checked: SystemService.batteryLimit <= 85
                    onToggled: on => SystemService.setBatteryLimit(on ? 80 : 100)
                }
            }
        }

        // Optional Thunderobot Hardware Profiles (auto-hidden on other hardware)
        SettingGroup {
            visible: LaptopPowerService.thunderobotAvailable
            title: Tr.t("Hardware power profiles")

            SettingTiles {
                label: Tr.t("Active profile")
                reading: LaptopPowerService.error || Tr.t("Applied immediately")
                locked: !LaptopPowerService.thunderobotAvailable || LaptopPowerService.busy

                SegmentedControl {
                    options: LaptopPowerService.profiles
                    current: LaptopPowerService.currentProfile
                    onSelected: profile => LaptopPowerService.change("set-current", profile)
                }
            }

            SettingTiles {
                label: Tr.t("Startup profile")
                reading: Tr.t("Applied before desktop login")
                locked: !LaptopPowerService.thunderobotAvailable || LaptopPowerService.busy

                SegmentedControl {
                    options: LaptopPowerService.startupOptions
                    current: LaptopPowerService.startupProfile
                    onSelected: profile => LaptopPowerService.change("set-default", profile)
                }
            }
        }

        // Display Refresh Rate & Screen Sleep
        SettingGroup {
            title: Tr.t("Display & energy saving")

            SettingRow {
                visible: PowerSaverService.canLowerRefresh
                icon: "monitors"
                label: Tr.t("Lower refresh rate on battery")
                reading: Tr.t("Automatically switch %1 down to 60 Hz when unplugged").arg(PowerSaverService.nativeHzLabel)

                ToggleSwitch {
                    checked: SettingsService.autoBatteryRefreshRate
                    onToggled: on => {
                        SettingsService.set("autoBatteryRefreshRate", on)
                        PowerSaverService.syncRefreshRate()
                    }
                }
            }

            SettingRow {
                visible: PowerSaverService.canLowerRefresh
                icon: "power"
                label: Tr.t("60 Hz saver")
                reading: Tr.t("Current display refresh rate: %1").arg(PowerSaverService.currentHzLabel)

                ToggleSwitch {
                    checked: SettingsService.battery60HzActive
                    onToggled: () => PowerSaverService.toggle60Hz()
                }
            }

            SettingRow {
                icon: "datetime"
                label: Tr.t("Turn screen off after")
                SelectField {
                    minWidth: 132
                    options: root.idleChoices
                    current: String(SettingsService.idleScreen)
                    onSelected: id => SettingsService.set("idleScreen", Number(id))
                }
            }

            SettingRow {
                icon: "session"
                label: Tr.t("Put device to sleep after")
                SelectField {
                    minWidth: 132
                    options: root.idleChoices
                    current: String(SettingsService.idleSuspend)
                    onSelected: id => SettingsService.set("idleSuspend", Number(id))
                }
            }
        }

        // Hardware & Thermal Telemetry
        SettingGroup {
            visible: LaptopPowerService.available
            bare: true
            title: Tr.t("Temperatures & cooling")
            note: Tr.t("Live readings never wake a sleeping discrete GPU.")

            PowerTelemetry {}
        }
    }

    // ── MEMORY & PERFORMANCE TAB ────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.tab === "memory"
        spacing: 20

        // Memory Hero Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: memHero.implicitHeight + 36
            radius: 10
            color: Theme.cardBg
            border.color: Theme.cardBorder
            border.width: 1

            ColumnLayout {
                id: memHero
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            text: root.memReport.memory.total > 0
                                ? `${root.fmtGib(root.memReport.memory.used)} / ${root.fmtGib(root.memReport.memory.total)}`
                                : Tr.t("Reading memory…")
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            color: Theme.panelText
                        }

                        Text {
                            text: root.trimNote !== "" ? root.trimNote
                                : Tr.t("Quickshell: %1 · Helpers: %2 · Core: %3")
                                    .arg(root.fmtMib(root.memReport.shellRss))
                                    .arg(root.fmtMib(root.memReport.helpersRss))
                                    .arg(root.fmtMib(root.memReport.coreRss))
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: root.trimNote !== "" ? Theme.panelAccent : Theme.panelMuted
                        }
                    }

                    PillButton {
                        lucideIcon: "refresh"
                        text: root.trimming ? Tr.t("Trimming…") : Tr.t("Trim shell cache")
                        active: true
                        enabled: !root.trimming
                        onClicked: root.trimCache()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 8
                    radius: 4
                    color: Theme.controlBg

                    Rectangle {
                        readonly property real frac: root.memReport.memory.total > 0
                            ? Math.min(1, root.memReport.memory.used / root.memReport.memory.total) : 0
                        width: parent.width * frac
                        height: parent.height
                        radius: 4
                        color: frac > 0.85 ? Theme.indicatorBad : Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }
                    }
                }
            }
        }

        // Optimization Toggles
        SettingGroup {
            title: Tr.t("Shell optimization")

            SettingRow {
                icon: "power"
                label: Tr.t("Low-RAM mode")
                reading: Tr.t("Slower sensor polling, no empty desktop surfaces, single-screen dock")

                ToggleSwitch {
                    checked: SettingsService.lowRamMode
                    onToggled: on => SettingsService.set("lowRamMode", on)
                }
            }

            SettingRow {
                icon: "zap"
                label: Tr.t("Game mode")
                reading: Tr.t("Disable blur, shadows and animations for maximum performance")

                ToggleSwitch {
                    checked: SettingsService.gameMode
                    onToggled: on => SettingsService.set("gameMode", on)
                }
            }
        }

        // Background Services Status (active vs sleeping)
        SettingGroup {
            bare: true
            title: Tr.t("Background services")
            note: Tr.t("Unused modules stay asleep until placed on the bar, desktop or opened.")

            Flow {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: root.serviceStates

                    Rectangle {
                        required property var modelData
                        implicitWidth: srvRow.implicitWidth + 22
                        implicitHeight: 34
                        radius: Theme.radiusPill
                        color: Theme.cardBg
                        border.color: modelData.active ? Theme.accentBorder : Theme.cardBorder
                        border.width: 1

                        RowLayout {
                            id: srvRow
                            anchors.centerIn: parent
                            spacing: 7

                            Rectangle {
                                width: 7
                                height: 7
                                radius: 4
                                color: modelData.active ? Theme.indicatorGood : Theme.panelDim
                            }

                            Text {
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.panelText
                            }

                            Text {
                                text: modelData.active ? Tr.t("Active") : Tr.t("Sleeping")
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: modelData.active ? Theme.panelAccent : Theme.panelDim
                            }
                        }
                    }
                }
            }
        }

        // Top Memory Consumers
        SettingGroup {
            title: Tr.t("Top memory consumers")

            Repeater {
                model: root.memReport.top ?? []

                SettingRow {
                    required property var modelData
                    label: modelData.name
                    reading: modelData.count > 1
                        ? Tr.count(modelData.count, "%1 process", "%1 processes")
                        : Tr.t("1 process")

                    Text {
                        text: root.fmtMib(modelData.rssBytes)
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.panelAccent
                    }
                }
            }
        }
    }
}
