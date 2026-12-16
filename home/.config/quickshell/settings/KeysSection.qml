// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   K E Y S   S E C T I O N                                                │
// │   every binding hyprland has, with what it does                          │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls

import "../theme"
import "../services"
import "../components"

// Bindings are read from the running compositor. Lua binds are closures, so
// hyprctl reports their dispatcher as `__lua`; the description every bind in
// keybinds.lua carries is what identifies it.
//
// Every profile holds a combination for every bind and keybinds.lua binds the
// active profile's (`ShortcutService`), so the shell's and the compositor's
// keys are both edited here. Mouse binds are shown but not editable.
SettingsSection {
    id: root

    // The visible part; set by `SettingsPanel`.
    property string tab: "all"

    Component.onCompleted: {
        HyprlandService.loadBinds()
        ShortcutService.refreshLaunchApplications()
    }

    // The filter stays in place when switching tabs.
    property string filter: ""

    // ── SEARCH ──────────────────────────────────────────────────────────────
    //
    // Placed on both parts. Kept visually quieter than the sidebar's search,
    // which moves between sections rather than within one.
    component BindSearch: Rectangle {
        Layout.fillWidth: true
        Layout.maximumWidth: 280
        Layout.leftMargin: 4
        implicitHeight: 26
        radius: Theme.radiusSmall
        color: field.activeFocus ? Theme.panelField : "transparent"
        border.color: field.activeFocus ? Theme.accent : Theme.hairline
        border.width: 1

        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 8

            Text {
                text: "󰍉"
                font.family: Theme.fontMono
                font.pixelSize: 11
                color: Theme.panelMuted
            }

            TextInput {
                id: field

                Layout.fillWidth: true
                text: root.filter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLabel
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
                    color: Theme.panelMuted
                }
            }

            Text {
                visible: root.filter !== ""
                text: "󰅖"
                font.family: Theme.fontMono
                font.pixelSize: 10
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

    // The part's heading over the search field, closer to it than the gap
    // between groups.
    component PartHead: ColumnLayout {
        property alias title: heading.title
        property alias note: heading.note
        property alias hint: heading.hint

        Layout.fillWidth: true
        spacing: 7

        GroupHeading { id: heading }
        BindSearch {}
    }

    component NoMatch: Text {
        Layout.fillWidth: true
        Layout.topMargin: 12
        Layout.bottomMargin: 12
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

                Controls.ComboBox {
                    id: chooser
                    width: 240
                    height: 36
                    model: ShortcutService.applicationChoices(appRow.modelData)
                    textRole: "label"
                    valueRole: "id"
                    currentIndex: model.findIndex(option => option.id ===
                        (ShortcutService.preferredApplications[appRow.modelData.id] ?? ""))
                    onActivated: index => ShortcutService.chooseApplication(appRow.modelData.id, valueAt(index))

                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: chooser.hovered ? Theme.panelHover : Theme.panelField
                        border.color: chooser.activeFocus ? Theme.accent : Theme.islandBorder
                        border.width: 1
                    }

                    delegate: Controls.ItemDelegate {
                        required property int index
                        required property var modelData
                        width: chooser.width - 10
                        highlighted: chooser.highlightedIndex === index
                        contentItem: Text {
                            text: modelData.label
                            textFormat: Text.PlainText
                            color: Theme.panelText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        background: Rectangle {
                            radius: Theme.radiusSmall
                            color: parent.highlighted || parent.hovered ? Theme.panelHover : "transparent"
                        }
                    }

                    popup: Controls.Popup {
                        y: chooser.height + 4
                        width: chooser.width
                        padding: 5
                        background: Rectangle {
                            radius: Theme.radiusSmall
                            color: Theme.panelField
                            border.color: Theme.islandBorder
                        }
                        contentItem: ListView {
                            implicitHeight: Math.min(contentHeight, 260)
                            clip: true
                            model: chooser.popup.visible ? chooser.delegateModel : null
                            currentIndex: chooser.highlightedIndex
                        }
                    }

                    contentItem: Text {
                        text: chooser.displayText
                        textFormat: Text.PlainText
                        color: Theme.panelText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 11
                        rightPadding: 24
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Text {
            visible: ShortcutService.applicationSaveFailed
            text: Tr.t("Could not save the application choice.")
            color: Theme.yellow
            font.pixelSize: Theme.fontSizeSmall
            Layout.fillWidth: true
            Layout.margins: 12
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

    Repeater {
        model: root.tab === "applications" ? [] : root.groups

        SettingGroup {
            id: group
            required property var modelData
            title: Tr.t(group.modelData.name)

            Repeater {
                model: group.modelData.items

                ShortcutRow {
                    required property var modelData
                    description: modelData.description
                    label: modelData.action
                    activeCombination: modelData.combination
                    readOnly: modelData.readOnly
                    detail: modelData.details
                    application: modelData.application ?? ""
                }
            }
        }
    }
}
