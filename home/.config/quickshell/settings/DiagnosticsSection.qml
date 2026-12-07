import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import "../theme"
import "../components"

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: 16

    readonly property string cli: Quickshell.env("HOME") + "/.local/bin/cajlatland"
    readonly property string language: Tr.language || "en"
    property var report: null
    property bool failed: false
    property bool copied: false

    onLanguageChanged: {
        if (diagnostic.running) {
            root.pendingRefresh = true
            return
        }
        root.refresh()
    }
    property bool pendingRefresh: false

    function refresh(): void {
        if (diagnostic.running)
            return
        root.failed = false
        root.copied = false
        diagnostic.running = true
    }

    Component.onCompleted: refresh()

    Process {
        id: diagnostic
        command: [root.cli, "doctor", "--json", "--language", root.language]
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                root.failed = true
            if (root.pendingRefresh) {
                root.pendingRefresh = false
                root.refresh()
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const value = JSON.parse(text)
                    if (value.ok && Array.isArray(value.checks))
                        root.report = value
                    else
                        root.failed = true
                } catch (error) {
                    root.failed = true
                }
            }
        }
    }

    SettingGroup {
        title: Tr.t("Desktop diagnostics")
        note: Tr.t("Check the shell, input, audio and connectivity.")

        Repeater {
            model: root.report?.checks ?? []

            SettingRow {
                required property var modelData
                label: modelData.name
                reading: [modelData.version, modelData.message].filter(Boolean).join(" · ")
                alarm: modelData.status === "warning"
            }
        }

        SettingRow {
            visible: diagnostic.running || root.failed
            label: diagnostic.running ? Tr.t("Checking…") : Tr.t("Could not run diagnostics")
            reading: root.failed ? "cajlatland doctor" : ""
            alarm: root.failed
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        PillButton {
            text: Tr.t("Refresh diagnostics")
            horizontalPadding: 14
            implicitHeight: 34
            enabled: !diagnostic.running
            onClicked: root.refresh()
        }

        PillButton {
            text: root.copied ? Tr.t("Report copied") : Tr.t("Copy diagnostic report")
            horizontalPadding: 14
            implicitHeight: 34
            enabled: !!root.report && !diagnostic.running && !root.failed
            onClicked: {
                clipboard.selectAll()
                clipboard.copy()
                clipboard.select(0, 0)
                root.copied = true
            }
        }
    }

    SettingGroup {
        visible: root.report?.needsRepair === true
        title: Tr.t("Recover the panel")

        SettingRow {
            label: Tr.t("Show the panel and restore missing files")
            reading: Tr.t("Existing configuration files and profiles are preserved.")

            PillButton {
                text: Tr.t("Recover")
                implicitWidth: 130
                implicitHeight: 34
                onClicked: Quickshell.execDetached([
                    "kitty", "--hold", root.cli, "doctor", "--repair-panel", "--language", root.language
                ])
            }
        }
    }

    TextEdit {
        id: clipboard
        visible: false
        readOnly: true
        textFormat: TextEdit.PlainText
        text: root.report?.report ?? ""
    }
}
