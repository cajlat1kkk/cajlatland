// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   K E Y S   S E C T I O N                                                │
// │   Graphite Studio shortcut editor with custom SelectField & ListView     │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"
import "../services"
import "../components"

SettingsSection {
    id: root

    property string tab: "all"
    property string filter: ""

    Component.onCompleted: {
        HyprlandService.loadBinds()
        ShortcutService.refreshLaunchApplications()
    }

    component BindSearch: Rectangle {
        Layout.fillWidth: true
        Layout.maximumWidth: 320
        implicitHeight: 36
        radius: Theme.radiusPill
        color: Theme.surfaceNested
        border.color: field.activeFocus ? Theme.accent : Theme.cardBorder
        border.width: 1

        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 8

            LucideIcon {
                name: "search"
                size: 16
                color: field.activeFocus ? Theme.panelAccent : Theme.panelDim
            }

            TextInput {
                id: field

                Layout.fillWidth: true
                text: root.filter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.panelText
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                clip: true

                onTextEdited: root.filter = field.text
                Keys.onEscapePressed: { field.text = ""; root.filter = "" }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text === ""
                    text: Tr.t("Find a key or an action")
                    font: field.font
                    color: Theme.panelDim
                }
            }

            LucideIcon {
                visible: root.filter !== ""
                name: "x"
                size: 14
                color: Theme.panelMuted

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { field.text = ""; root.filter = "" }
                }
            }
        }
    }

    component PartHead: ColumnLayout {
        property alias title: heading.title
        property alias note: heading.note
        property alias hint: heading.hint

        Layout.fillWidth: true
        spacing: 10

        GroupHeading { id: heading }
        BindSearch {}
    }

    component NoMatch: Text {
        Layout.fillWidth: true
        Layout.topMargin: 16
        Layout.bottomMargin: 16
        horizontalAlignment: Text.AlignHCenter
        text: Tr.t("No binding matches that")
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.panelMuted
    }

    function matches(row: var): bool {
        const terms = root.filter.toLowerCase().split(/[\s+]+/).filter(Boolean)
        const label = `${row.action} ${Tr.t(row.action)} ${row.category} ${Tr.t(row.category)} ${row.details} ${row.application ?? ""}`
        const keys = row.combination.replace(/\bSUPER\b/gi, "SUPER Win")
        const haystack = `${label} ${keys} ${ShortcutService.prettyCombination(row.combination)}`.toLowerCase()
        return terms.every(term => haystack.includes(term))
    }

    readonly property var layoutRows: {
        const options = HyprlandService.keyboardOptions.split(",").map(value => value.trim())
        const rows = []
        if (options.includes("grp:alt_shift_toggle"))
            rows.push({description: "", action: "Switch keyboard layout", category: "Keyboard",
                       combination: "Alt + Shift", details: "", shell: false, readOnly: true})
        return rows
    }

    readonly property var groups: {
        const actual = ShortcutService.liveRows.concat(root.layoutRows)
        const assigned = new Set(ShortcutService.liveRows.map(row => row.description))
        const catalogue = new Map(ShortcutService.catalogue.map(item => [item.description, item]))
        const buckets = new Map()
        const append = (row, group) => {
            if (!root.matches(row))
                return
            if (!buckets.has(group))
                buckets.set(group, [])
            buckets.get(group).push(row)
        }
        for (const row of actual) {
            if (root.tab === "shell" && !row.shell || root.tab === "compositor" && row.shell)
                continue
            append(row, row.category)
        }
        for (const row of ShortcutService.table) {
            if (assigned.has(row.description))
                continue
            const entry = catalogue.get(row.description)
            const parts = ShortcutService.sheetParts(row.description)
            const shell = !!entry || parts.category === "Shell"
            if (root.tab === "shell" && !shell || root.tab === "compositor" && shell)
                continue
            append({description: row.description, action: entry?.label ?? parts.action,
                    category: "Unassigned shortcuts", combination: row.combination,
                    details: "", readOnly: false}, "Unassigned shortcuts")
        }
        return Array.from(buckets, ([name, items]) => ({name: name, items: items}))
    }

    SettingGroup {
        visible: root.tab === "applications"
        title: Tr.t("Default applications")
        note: Tr.t("Choose which apps open from Cajlatland’s shortcuts.")

        Repeater {
            model: ShortcutService.launchRoles
            SettingRow {
                id: appRow
                required property var modelData
                label: Tr.t(modelData.label)
                reading: [ShortcutService.prettyCombination(ShortcutService.current(modelData.description)),
                          ShortcutService.applicationFor(modelData.description)].filter(Boolean).join(" · ")
                locked: !ShortcutService.canChooseApplications

                SelectField {
                    minWidth: 240
                    options: ShortcutService.applicationChoices(appRow.modelData)
                    current: ShortcutService.preferredApplications[appRow.modelData.id] ?? ""
                    onSelected: id => ShortcutService.chooseApplication(appRow.modelData.id, id)
                }
            }
        }

        Text {
            visible: ShortcutService.applicationSaveFailed
            text: Tr.t("Could not save the application choice.")
            color: Theme.yellow
            font.pixelSize: Theme.fontSizeSmall
            Layout.fillWidth: true
            Layout.margins: 14
            wrapMode: Text.WordWrap
        }
    }

    PartHead {
        visible: root.tab !== "applications"
        title: Tr.t("Keyboard shortcuts")
        note: root.tab === "shell" ? Tr.t("The shell's own") : root.tab === "compositor"
            ? Tr.t("Hyprland and system") : Tr.t("Active bindings in Hyprland")
        hint: Tr.t("Click an editable combination to change it for the current profile.")
    }

    Text {
        Layout.fillWidth: true
        visible: root.tab !== "applications" && HyprlandService.bindStatus !== "ready"
        text: HyprlandService.bindStatus === "loading" ? Tr.t("Reading Hyprland shortcuts…")
            : Tr.t("Could not read Hyprland shortcuts.")
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.panelMuted
    }

    PillButton {
        visible: root.tab !== "applications" && HyprlandService.bindStatus === "error"
        text: Tr.t("Reload shortcuts")
        onClicked: HyprlandService.loadBinds()
    }

    NoMatch {
        visible: root.tab !== "applications" && HyprlandService.bindStatus === "ready" && root.groups.length === 0
    }

    // Virtualized flattened rows for fast rendering even with 100+ shortcuts
    readonly property var flatRows: {
        const out = []
        for (const group of root.groups) {
            out.push({ kind: "head", name: group.name })
            for (const item of group.items)
                out.push({ kind: "row", item: item })
        }
        return out
    }

    Rectangle {
        visible: root.tab !== "applications" && root.flatRows.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(540, Math.max(200, keysList.contentHeight + 16))
        radius: Theme.radiusMedium
        color: Theme.cardBg
        border.color: Theme.cardBorder
        border.width: 1
        clip: true

        ListView {
            id: keysList
            anchors.fill: parent
            anchors.margins: 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: root.flatRows }

            delegate: Item {
                required property var modelData
                width: keysList.width
                height: modelData.kind === "head" ? 36 : shortcutItem.implicitHeight

                Text {
                    visible: modelData.kind === "head"
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: modelData.kind === "head" ? Tr.t(modelData.name) : ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaps
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.letterSpacingCaps
                    font.capitalization: Font.AllUppercase
                    color: Theme.panelDim
                }

                ShortcutRow {
                    id: shortcutItem
                    visible: modelData.kind === "row"
                    width: parent.width
                    description: modelData.item?.description ?? ""
                    label: modelData.item?.action ?? ""
                    activeCombination: modelData.item?.combination ?? ""
                    readOnly: modelData.item?.readOnly ?? true
                    detail: modelData.item?.details ?? ""
                    application: modelData.item?.application ?? ""
                }
            }
        }
    }
}
