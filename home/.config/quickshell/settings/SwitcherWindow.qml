// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S W I T C H E R   W I N D O W                                          │
// │   Cajlatland Switcher · native QML UI in Graphite Studio                 │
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

FloatingWindow {
    id: root
    CornerGuard {}

    property bool shown: false
    property string section: "general"
    property bool collapsed: false
    property bool confirmReset: false
    property string testInputText: ""
    property string dictWord: ""
    property string dictRepl: ""
    property string dictFilter: ""
    property string appFilter: ""

    readonly property bool themedWindow: true

    function open(): void {
        SwitcherService.refresh()
        SwitcherService.loadState()
        root.shown = true
    }
    function close(): void { root.shown = false }
    function toggle(): void {
        if (root.shown) root.close()
        else root.open()
    }

    title: "Cajlatland Switcher"
    implicitWidth: 960
    implicitHeight: 680
    color: "transparent"
    visible: root.shown

    onVisibleChanged: {
        if (!root.visible) {
            if (root.shown)
                root.shown = false
            Qt.callLater(() => gc())
        }
    }

    readonly property var navItems: [
        { id: "general",   icon: "sliders",    label: Tr.t("General") },
        { id: "languages", icon: "languages",  label: Tr.t("Languages") },
        { id: "shortcuts", icon: "command",    label: Tr.t("Shortcuts") },
        { id: "dictionary",icon: "book",       label: Tr.t("Dictionary") },
        { id: "learning",  icon: "brain",      label: Tr.t("Learning") },
        { id: "apps",      icon: "app-window", label: Tr.t("Apps") }
    ]

    readonly property var layoutOptions: [
        { id: "us", label: "English (QWERTY)" },
        { id: "ru", label: "Russian (JCUKEN)" },
        { id: "fr", label: "French (AZERTY)" },
        { id: "de", label: "German (QWERTZ)" },
        { id: "es", label: "Spanish (QWERTY)" }
    ]

    readonly property var filteredDict: {
        const q = root.dictFilter.trim().toLowerCase()
        const src = SwitcherService.userDict ?? []
        if (!q) return src
        return src.filter(item =>
            item.word.toLowerCase().includes(q) || (item.replacement ?? "").toLowerCase().includes(q))
    }

    readonly property var filteredApps: {
        const q = root.appFilter.trim().toLowerCase()
        const apps = LauncherService.applications ?? []
        const seen = new Set()
        const rows = []
        for (const app of apps) {
            const cls = (app.wmclass || app.id.replace(/\.desktop$/i, "")).trim()
            if (!cls || seen.has(cls.toLowerCase())) continue
            seen.add(cls.toLowerCase())
            const row = {
                cls: cls,
                name: app.name || cls,
                icon: app.icon || "",
                isProtected: SwitcherService.isProtectedClass(cls),
                excluded: SwitcherService.isClassExcluded(cls)
            }
            if (!q || row.name.toLowerCase().includes(q) || row.cls.toLowerCase().includes(q))
                rows.push(row)
        }
        return rows.sort((a, b) => a.name.localeCompare(b.name))
    }

    readonly property string bestInspectSummary: {
        const info = SwitcherService.lastInspect
        if (!info) return ""
        const scores = [
            ["US", info.us ?? 0], ["RU", info.ru ?? 0],
            ["FR", info.fr ?? 0], ["DE", info.de ?? 0],
            ["ES", info.es ?? 0], ["Wrong layout", info.gibberish ?? 0]
        ].sort((a, b) => b[1] - a[1])
        const top = scores[0]
        return `${top[0]} (${Math.round(top[1] * 100)}%)`
    }

    Loader {
        id: switcherLoader
        anchors.fill: parent
        active: root.visible
        sourceComponent: switcherBody
    }

    Component {
        id: switcherBody

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(Theme.bgDeep, Theme.settingsAlpha) }
                GradientStop { position: 1.0; color: Qt.alpha(Theme.bgElevated, Theme.settingsAlpha) }
            }
        border.color: Theme.borderSubtle
        border.width: 1

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ── SIDEBAR ─────────────────────────────────────────────────────
            Rectangle {
                Layout.preferredWidth: root.collapsed ? 72 : 248
                Layout.fillHeight: true
                color: Qt.alpha(Theme.sidebarBg, Theme.settingsAlpha)
                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }

                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: Theme.cardBorder
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: root.collapsed ? 12 : 16
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Theme.accent

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "languages"
                                size: 20
                                color: Theme.accentText
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: root.collapsed
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.collapsed = false
                            }
                        }

                        ColumnLayout {
                            visible: !root.collapsed
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: "Switcher"
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Theme.panelText
                            }

                            Text {
                                text: SwitcherService.pairLabel
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                color: Theme.panelDim
                            }
                        }

                        Rectangle {
                            visible: !root.collapsed
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: Theme.controlBg
                            border.color: Theme.cardBorder
                            border.width: 1

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "chevron-left"
                                size: 15
                                color: Theme.panelMuted
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.collapsed = true
                            }
                        }
                    }

                    // Status pill
                    Rectangle {
                        visible: !root.collapsed
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: Theme.radiusPill
                        color: Theme.cardBg
                        border.color: Theme.cardBorder
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Rectangle {
                                width: 8; height: 8; radius: 4
                                color: !SwitcherService.running ? Theme.panelDim
                                    : (SwitcherService.paused ? Theme.yellow : Theme.green)
                            }

                            Text {
                                Layout.fillWidth: true
                                text: SwitcherService.statusLabel
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                color: Theme.panelText
                            }
                        }
                    }

                    Text {
                        visible: !root.collapsed
                        Layout.leftMargin: 10
                        Layout.topMargin: 4
                        text: Tr.t("WORKSPACE")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaps
                        font.weight: Font.DemiBold
                        font.letterSpacing: Theme.letterSpacingCaps
                        font.capitalization: Font.AllUppercase
                        color: Theme.panelDim
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 3
                        model: root.navItems

                        delegate: Rectangle {
                            id: navRow
                            required property var modelData
                            readonly property bool active: root.section === navRow.modelData.id

                            width: ListView.view.width
                            height: 44
                            radius: root.collapsed ? 12 : Theme.radiusPill
                            color: navRow.active ? Theme.accent
                                : (navMouse.containsMouse ? Theme.hoverWash : "transparent")
                            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: root.collapsed ? 0 : 14
                                anchors.rightMargin: root.collapsed ? 0 : 12
                                spacing: 11

                                Item {
                                    Layout.preferredWidth: root.collapsed ? navRow.width : 20
                                    Layout.preferredHeight: 20

                                    LucideIcon {
                                        anchors.centerIn: parent
                                        name: navRow.modelData.icon
                                        size: 20
                                        color: navRow.active ? Theme.accentText
                                            : (navMouse.containsMouse ? Theme.panelText : Theme.panelMuted)
                                    }
                                }

                                Text {
                                    visible: !root.collapsed
                                    Layout.fillWidth: true
                                    text: navRow.modelData.label
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: navRow.active ? Font.DemiBold : Font.Normal
                                    color: navRow.active ? Theme.accentText
                                        : (navMouse.containsMouse ? Theme.panelText : Theme.panelMuted)
                                }
                            }

                            MouseArea {
                                id: navMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.section = navRow.modelData.id
                            }
                        }
                    }
                }
            }

            // ── MAIN CONTENT ────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 24
                spacing: 18

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: root.navItems.find(n => n.id === root.section)?.label ?? "Switcher"
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                        color: Theme.panelText
                    }

                    IconButton {
                        lucideIcon: "x"
                        iconSize: 17
                        onClicked: root.close()
                    }
                }

                // ── GENERAL ─────────────────────────────────────────────────
                Flickable {
                    visible: root.section === "general"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: genCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: genCol
                        width: parent.width
                        spacing: 20

                        SettingGroup {
                            title: Tr.t("Auto-switching")

                            SettingRow {
                                label: Tr.t("Enable Switcher")
                                reading: SwitcherService.running ? SwitcherService.pairLabel : Tr.t("Service stopped")
                                ToggleSwitch {
                                    checked: SwitcherService.running
                                    onToggled: SwitcherService.toggleService()
                                }
                            }

                            SettingRow {
                                label: Tr.t("Pause temporarily")
                                reading: Tr.t("Suspend automatic replacements without stopping the service")
                                locked: !SwitcherService.running
                                ToggleSwitch {
                                    checked: SwitcherService.paused
                                    onToggled: SwitcherService.togglePause()
                                }
                            }
                        }

                        SettingGroup {
                            title: Tr.t("Test input")
                            note: Tr.t("Type in the wrong layout and click Check or pick a sample.")

                            SettingBlock {
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 42
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceNested
                                    border.color: testField.activeFocus ? Theme.accent : Theme.cardBorder
                                    border.width: 1

                                    TextInput {
                                        id: testField
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeRegular
                                        color: Theme.panelText
                                        selectByMouse: true
                                        onTextEdited: {
                                            root.testInputText = text
                                            if (text.endsWith(" "))
                                                SwitcherService.testConvert(text.trim())
                                        }
                                        Keys.onReturnPressed: SwitcherService.testConvert(testField.text)

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: testField.text === ""
                                            text: "ghbdtn"
                                            font: testField.font
                                            color: Theme.panelDim
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: ["ghbdtn", "z yt pyf.", "xnj,s"]
                                        PillButton {
                                            required property string modelData
                                            text: modelData
                                            horizontalPadding: 12
                                            onClicked: {
                                                testField.text = modelData
                                                root.testInputText = modelData
                                                SwitcherService.testConvert(modelData)
                                            }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    PillButton {
                                        text: Tr.t("Clear")
                                        onClicked: {
                                            testField.text = ""
                                            root.testInputText = ""
                                            SwitcherService.lastTestResult = ""
                                        }
                                    }
                                }

                                Text {
                                    visible: SwitcherService.lastTestResult !== ""
                                    Layout.fillWidth: true
                                    text: `→  ${SwitcherService.lastTestResult}`
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeRegular
                                    font.weight: Font.DemiBold
                                    color: Theme.panelAccent
                                }
                            }
                        }
                    }
                }

                // ── LANGUAGES ───────────────────────────────────────────────
                ColumnLayout {
                    visible: root.section === "languages"
                    Layout.fillWidth: true
                    spacing: 20

                    SettingGroup {
                        title: Tr.t("Keyboard layouts")

                        SettingRow {
                            label: Tr.t("Primary layout")
                            SelectField {
                                minWidth: 220
                                options: root.layoutOptions
                                current: SwitcherService.prefs.primary ?? "us"
                                onSelected: id => SwitcherService.setPref("primary", id)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Secondary layout")
                            SelectField {
                                minWidth: 220
                                options: root.layoutOptions
                                current: SwitcherService.prefs.secondary ?? "ru"
                                onSelected: id => SwitcherService.setPref("secondary", id)
                            }
                        }
                    }

                    SettingGroup {
                        title: Tr.t("Text correction")

                        SettingRow {
                            label: Tr.t("Correction engine")
                            reading: (SwitcherService.prefs.engine ?? "lm") === "lite"
                                ? Tr.t("Instant offline engine for layout, typos, caps, spacing and grammar")
                                : Tr.t("Adds phrase context, second-look fixes and optional commas")
                            SegmentedControl {
                                current: SwitcherService.prefs.engine ?? "lm"
                                options: [
                                    { id: "lite", label: Tr.t("Lightweight (fast)") },
                                    { id: "lm", label: Tr.t("Context LM (smart)") }
                                ]
                                onSelected: id => SwitcherService.setPref("engine", id)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Fix keyboard layout")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.layout
                                onToggled: v => SwitcherService.setPref("layout", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Fix typos")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.typos
                                onToggled: v => SwitcherService.setPref("typos", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Mixed layout & Caps")
                            reading: Tr.t("Repairs mixed Cyrillic/Latin words and Shift slips")
                            ToggleSwitch {
                                checked: SwitcherService.prefs.mixed_caps !== false
                                onToggled: v => SwitcherService.setPref("mixed_caps", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Spacing, hyphens & duplicates")
                            reading: Tr.t("Joins split words, separates glued words and fixes hyphens")
                            ToggleSwitch {
                                checked: SwitcherService.prefs.spacing !== false
                                onToggled: v => SwitcherService.setPref("spacing", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Grammar fixes")
                            reading: Tr.t("Careful fixes for common non-standard word forms")
                            ToggleSwitch {
                                checked: SwitcherService.prefs.grammar !== false
                                onToggled: v => SwitcherService.setPref("grammar", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Context commas")
                            reading: Tr.t("Adds high-confidence commas in Context LM mode")
                            locked: (SwitcherService.prefs.engine ?? "lm") !== "lm"
                            ToggleSwitch {
                                checked: SwitcherService.prefs.commas !== false
                                onToggled: v => SwitcherService.setPref("commas", v)
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // ── SHORTCUTS ───────────────────────────────────────────────
                ColumnLayout {
                    visible: root.section === "shortcuts"
                    Layout.fillWidth: true
                    spacing: 20

                    SettingGroup {
                        title: Tr.t("Shift keys")

                        SettingRow {
                            label: Tr.t("Switch layout")
                            reading: Tr.t("Short tap on Shift")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.single
                                onToggled: v => SwitcherService.setPref("single", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Undo or convert last word")
                            reading: Tr.t("Double tap on Shift")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.double
                                onToggled: v => SwitcherService.setPref("double", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Pause auto-switching")
                            reading: Tr.t("Press both Shift keys together")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.chord
                                onToggled: v => SwitcherService.setPref("chord", v)
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // ── DICTIONARY ──────────────────────────────────────────────
                ColumnLayout {
                    visible: root.section === "dictionary"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 16

                    SettingGroup {
                        title: Tr.t("Your dictionary")

                        SettingBlock {
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceNested
                                    border.color: dictWordField.activeFocus ? Theme.accent : Theme.cardBorder
                                    border.width: 1

                                    TextInput {
                                        id: dictWordField
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.panelText
                                        onTextEdited: {
                                            root.dictWord = text
                                            SwitcherService.inspectWord(text)
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: dictWordField.text === ""
                                            text: Tr.t("Word or abbreviation")
                                            font: dictWordField.font
                                            color: Theme.panelDim
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: Theme.radiusSmall
                                    color: Theme.surfaceNested
                                    border.color: dictReplField.activeFocus ? Theme.accent : Theme.cardBorder
                                    border.width: 1

                                    TextInput {
                                        id: dictReplField
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.panelText
                                        onTextEdited: root.dictRepl = text
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: dictReplField.text === ""
                                            text: Tr.t("Replacement (optional)")
                                            font: dictReplField.font
                                            color: Theme.panelDim
                                        }
                                    }
                                }

                                PillButton {
                                    text: Tr.t("Save")
                                    active: true
                                    enabled: root.dictWord.trim() !== ""
                                    onClicked: {
                                        SwitcherService.saveDictEntry(root.dictWord, root.dictRepl)
                                        dictWordField.text = ""
                                        dictReplField.text = ""
                                        root.dictWord = ""
                                        root.dictRepl = ""
                                    }
                                }
                            }

                            Text {
                                visible: root.bestInspectSummary !== ""
                                text: root.bestInspectSummary
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeLabel
                                color: Theme.panelMuted
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        radius: Theme.radiusPill
                        color: Theme.surfaceNested
                        border.color: dictSearch.activeFocus ? Theme.accent : Theme.cardBorder
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8
                            LucideIcon { name: "search"; size: 16; color: Theme.panelDim }
                            TextInput {
                                id: dictSearch
                                Layout.fillWidth: true
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.panelText
                                onTextEdited: root.dictFilter = text
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: dictSearch.text === ""
                                    text: Tr.t("Search saved words")
                                    font: dictSearch.font
                                    color: Theme.panelDim
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radiusMedium
                        color: Theme.cardBg
                        border.color: Theme.cardBorder
                        border.width: 1
                        clip: true

                        ListView {
                            anchors.fill: parent
                            anchors.margins: 8
                            clip: true
                            spacing: 2
                            model: ScriptModel { values: root.filteredDict }

                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width
                                height: Theme.listRowHeight
                                radius: Theme.radiusSmall
                                color: dMouse.containsMouse ? Theme.hoverWash : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 12

                                    Avatar {
                                        width: Theme.avatarListSize
                                        height: Theme.avatarListSize
                                        initials: (modelData.word || "?").slice(0, 2).toUpperCase()
                                        toneSeed: modelData.word
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: modelData.word
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeRegular
                                            font.weight: Font.Medium
                                            color: Theme.panelText
                                        }
                                        Text {
                                            text: modelData.replacement ? `→ ${modelData.replacement}` : Tr.t("Keep as-is")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeLabel
                                            color: Theme.panelMuted
                                        }
                                    }

                                    IconButton {
                                        lucideIcon: "trash"
                                        iconSize: 15
                                        onClicked: SwitcherService.deleteDictEntry(modelData.word)
                                    }
                                }

                                MouseArea {
                                    id: dMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                }
                            }
                        }
                    }
                }

                // ── LEARNING ────────────────────────────────────────────────
                ColumnLayout {
                    visible: root.section === "learning"
                    Layout.fillWidth: true
                    spacing: 20

                    SettingGroup {
                        title: Tr.t("Adaptive model")

                        SettingRow {
                            label: Tr.t("Word forms and endings")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.ai
                                onToggled: v => SwitcherService.setPref("ai", v)
                            }
                        }

                        SettingRow {
                            label: Tr.t("Learn from actions")
                            ToggleSwitch {
                                checked: !!SwitcherService.prefs.ai_learning
                                onToggled: v => SwitcherService.setPref("ai_learning", v)
                            }
                        }
                    }

                    SettingGroup {
                        title: Tr.t("Activity")

                        SettingRow {
                            label: Tr.t("Learning updates")
                            Text {
                                text: String(SwitcherService.aiStats.updates ?? 0)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeRegular
                                color: Theme.panelAccent
                            }
                        }

                        SettingRow {
                            label: Tr.t("Acceptance rate")
                            Text {
                                text: `${Number(SwitcherService.aiStats.accuracy ?? 100).toFixed(1)}%`
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeRegular
                                color: Theme.panelText
                            }
                        }

                        SettingRow {
                            label: Tr.t("Learned exceptions")
                            Text {
                                text: String(SwitcherService.learnedExceptions)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeRegular
                                color: Theme.panelText
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Item { Layout.fillWidth: true }

                        PillButton {
                            visible: root.confirmReset
                            text: Tr.t("Cancel")
                            onClicked: root.confirmReset = false
                        }

                        PillButton {
                            destructive: true
                            text: root.confirmReset ? Tr.t("Reset") : Tr.t("Reset learning data")
                            onClicked: {
                                if (!root.confirmReset) {
                                    root.confirmReset = true
                                } else {
                                    root.confirmReset = false
                                    SwitcherService.resetLearning()
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // ── APPS (EXCLUSIONS) ───────────────────────────────────────
                ColumnLayout {
                    visible: root.section === "apps"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: Theme.radiusPill
                            color: Theme.surfaceNested
                            border.color: appSearch.activeFocus ? Theme.accent : Theme.cardBorder
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8
                                LucideIcon { name: "search"; size: 16; color: Theme.panelDim }
                                TextInput {
                                    id: appSearch
                                    Layout.fillWidth: true
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.panelText
                                    onTextEdited: root.appFilter = text
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: appSearch.text === ""
                                        text: Tr.t("Filter apps or enter a window class")
                                        font: appSearch.font
                                        color: Theme.panelDim
                                    }
                                }
                            }
                        }

                        PillButton {
                            visible: root.appFilter.trim() !== ""
                            text: Tr.t("Exclude")
                            active: true
                            onClicked: {
                                SwitcherService.setClassExcluded(root.appFilter.trim(), true)
                                appSearch.text = ""
                                root.appFilter = ""
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radiusMedium
                        color: Theme.cardBg
                        border.color: Theme.cardBorder
                        border.width: 1
                        clip: true

                        ListView {
                            anchors.fill: parent
                            anchors.margins: 8
                            clip: true
                            spacing: 2
                            model: ScriptModel { values: root.filteredApps }

                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width
                                height: Theme.listRowHeight
                                radius: Theme.radiusSmall
                                color: aMouse.containsMouse ? Theme.hoverWash : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Avatar {
                                        width: Theme.avatarListSize
                                        height: Theme.avatarListSize
                                        initials: (modelData.name || "?").slice(0, 2).toUpperCase()
                                        toneSeed: modelData.cls
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: modelData.name
                                            elide: Text.ElideRight
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeRegular
                                            font.weight: Font.Medium
                                            color: Theme.panelText
                                        }
                                        Text {
                                            text: modelData.cls
                                            elide: Text.ElideRight
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.fontSizeLabel
                                            color: Theme.panelDim
                                        }
                                    }

                                    ToggleSwitch {
                                        checked: modelData.isProtected || modelData.excluded
                                        enabled: !modelData.isProtected
                                        onToggled: v => SwitcherService.setClassExcluded(modelData.cls, v)
                                    }
                                }

                                MouseArea {
                                    id: aMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                }
                            }
                        }
                    }
                }
            }
        }
        }
    }
}
