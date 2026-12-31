pragma ComponentBehavior: Bound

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
    property int step: 0

    readonly property bool themedWindow: true
    readonly property int totalSteps: 4

    function open(): void {
        root.step = 0
        root.shown = true
    }

    function finish(): void {
        SettingsService.set("welcomed", true)
        SettingsService.welcomeOpen = false
        root.shown = false
    }

    title: Tr.t("Welcome to Cajlatland")
    implicitWidth: 900
    implicitHeight: 600
    color: "transparent"
    visible: root.shown

    onVisibleChanged: {
        if (!root.visible && root.shown) {
            SettingsService.welcomeOpen = false
            root.shown = false
        }
    }

    Connections {
        target: SettingsService
        function onArrivedChanged(): void {
            if (SettingsService.arrived && !SettingsService.welcomed
                    && Quickshell.env("CAJLATLAND_NO_WELCOME") !== "1")
                root.open()
        }
        function onWelcomeOpenChanged(): void {
            if (SettingsService.welcomeOpen)
                root.open()
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(Theme.bgDeep, Theme.settingsAlpha) }
            GradientStop { position: 1.0; color: Qt.alpha(Theme.bgElevated, Theme.settingsAlpha) }
        }
        border.color: Theme.borderSubtle
        border.width: 1
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 28
        spacing: 20

        // ── HEADER ──────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Image {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                source: Qt.resolvedUrl("../theme/cajlatland_logo.png")
                sourceClipRect: Qt.rect(240, 240, 560, 560)
                sourceSize.width: 96
                sourceSize.height: 96
                cache: false
                mipmap: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: Tr.t("Welcome to Cajlatland")
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    color: Theme.panelText
                }

                Text {
                    text: Tr.t("A quick setup for language, appearance, weather and shortcuts.")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.panelMuted
                }
            }

            Row {
                spacing: 6
                Repeater {
                    model: root.totalSteps
                    Rectangle {
                        required property int index
                        width: index === root.step ? 22 : 8
                        height: 8
                        radius: 4
                        color: index === root.step ? Theme.accent : Theme.cardBorder
                        Behavior on width { NumberAnimation { duration: Theme.durationFast } }
                    }
                }
            }
        }

        // ── BODY ────────────────────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Step 0: Language & Switcher
            Flickable {
                anchors.fill: parent
                visible: root.step === 0
                clip: true
                contentWidth: width
                contentHeight: step0Col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: step0Col
                    width: parent.width
                    spacing: 16

                    SettingGroup {
                        title: Tr.t("Interface language")

                        SettingTiles {
                            label: Tr.t("Language")

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: Tr.languages

                                    Rectangle {
                                        id: wLangChip
                                        required property var modelData
                                        readonly property bool taken: SettingsService.language === wLangChip.modelData.id
                                        width: wLangRow.implicitWidth + 24
                                        height: 34
                                        radius: height / 2
                                        color: wLangChip.taken ? Qt.alpha(Theme.accent, 0.16)
                                            : (wLangMouse.containsMouse ? Theme.controlHover : Theme.controlBg)
                                        border.color: wLangChip.taken ? Theme.accent : Theme.cardBorder
                                        border.width: 1

                                        Row {
                                            id: wLangRow
                                            anchors.centerIn: parent
                                            spacing: 7
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: wLangChip.modelData.code ?? ""
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.fontSizeLabel
                                                font.weight: Font.DemiBold
                                                color: wLangChip.taken ? Theme.accent : Theme.panelMuted
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: wLangChip.modelData.label
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeSmall
                                                color: Theme.panelText
                                            }
                                        }

                                        MouseArea {
                                            id: wLangMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: SettingsService.set("language", wLangChip.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingGroup {
                        title: Tr.t("Keyboard & Switcher")

                        SettingRow {
                            label: Tr.t("Keyboard layout")
                            reading: KeyboardService.layout || "us"
                        }

                        SettingRow {
                            visible: SwitcherService.installed
                            label: "Cajlatland Switcher"
                            reading: Tr.t("Automatic RU/EN layout and typo correction")
                            ToggleSwitch {
                                checked: SwitcherService.running
                                onToggled: SwitcherService.toggleService()
                            }
                        }
                    }
                }
            }

            // Step 1: Surface & Palette
            Flickable {
                anchors.fill: parent
                visible: root.step === 1
                clip: true
                contentWidth: width
                contentHeight: step1Col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: step1Col
                    LookGallery {}
                    width: parent.width
                    spacing: 16

                    SettingGroup {
                        title: Tr.t("Surface style")

                        SettingTiles {
                            label: Tr.t("Bar and island surface")

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: [
                                        { id: "classic", label: "Classic" },
                                        { id: "glass",   label: "Glass" },
                                        { id: "liquid",  label: "Liquid" }
                                    ]

                                    PillButton {
                                        required property var modelData
                                        text: Tr.t(modelData.label)
                                        active: SettingsService.surfaceStyle === modelData.id
                                        horizontalPadding: 16
                                        onClicked: SettingsService.set("surfaceStyle", modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    SettingGroup {
                        title: Tr.t("Palette")

                        SettingTiles {
                            label: Tr.t("Desktop colour theme")

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: ThemeService.availableThemes

                                    PillButton {
                                        required property var modelData
                                        text: modelData.id === "adaptive" ? Tr.t(modelData.name) : modelData.name
                                        active: ThemeService.activeId === modelData.id
                                        horizontalPadding: 14
                                        onClicked: ThemeService.setTheme(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Step 2: Weather & Apps
            Flickable {
                anchors.fill: parent
                visible: root.step === 2
                clip: true
                contentWidth: width
                contentHeight: step2Col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: step2Col
                    width: parent.width
                    spacing: 16

                    SettingGroup {
                        title: Tr.t("Weather")

                        SettingField {
                            label: Tr.t("Weather location")
                            reading: Tr.t("Leave empty to detect by IP address")
                            placeholder: Tr.t("City, postcode or airport code")
                            value: SettingsService.weatherPlace
                            onEdited: value => SettingsService.set("weatherPlace", value.trim())
                        }
                    }

                    SettingGroup {
                        title: Tr.t("Default browser")

                        SettingTiles {
                            label: Tr.t("Web browser")

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: {
                                        const role = ShortcutService.launchRoles.find(r => r.id === "browser")
                                        return role ? ShortcutService.applicationChoices(role) : []
                                    }

                                    PillButton {
                                        required property var modelData
                                        text: modelData.id === "" ? Tr.t(modelData.label) : modelData.label
                                        active: (ShortcutService.preferredApplications.browser ?? "") === modelData.id
                                        horizontalPadding: 14
                                        onClicked: ShortcutService.chooseApplication("browser", modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Step 3: Essential Shortcuts
            Flickable {
                anchors.fill: parent
                visible: root.step === 3
                clip: true
                contentWidth: width
                contentHeight: step3Col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: step3Col
                    width: parent.width
                    spacing: 16

                    SettingGroup {
                        title: Tr.t("Essential shortcuts")

                        Repeater {
                            model: [
                                { key: "Super",         desc: Tr.t("Open the launcher (= calc, / files, $ convert, ~ ssh, ? web)") },
                                { key: "Super + Enter", desc: Tr.t("Open a terminal") },
                                { key: "Super + E",     desc: Tr.t("Open the file manager") },
                                { key: "Super + A",     desc: Tr.t("Control Centre") },
                                { key: "Print",         desc: Tr.t("Capture screen, OCR text or scan QR") },
                                { key: "Shift / Shift × 2", desc: Tr.t("Switch layout or convert the last word") }
                            ]

                            SettingRow {
                                required property var modelData
                                label: modelData.desc

                                Rectangle {
                                    implicitWidth: keyCapText.implicitWidth + 20
                                    implicitHeight: 28
                                    radius: 7
                                    color: Theme.controlBg
                                    border.color: Theme.cardBorder
                                    border.width: 1

                                    Text {
                                        id: keyCapText
                                        anchors.centerIn: parent
                                        text: modelData.key
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── FOOTER ──────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            PillButton {
                text: Tr.t("Skip")
                horizontalPadding: 16
                implicitHeight: 36
                onClicked: root.finish()
            }

            Item { Layout.fillWidth: true }

            PillButton {
                visible: root.step > 0
                text: Tr.t("Back")
                horizontalPadding: 16
                implicitHeight: 36
                onClicked: root.step = Math.max(0, root.step - 1)
            }

            PillButton {
                active: true
                text: root.step < root.totalSteps - 1 ? Tr.t("Next") : Tr.t("Finish")
                horizontalPadding: 20
                implicitHeight: 36
                onClicked: {
                    if (root.step < root.totalSteps - 1)
                        root.step += 1
                    else
                        root.finish()
                }
            }
        }
    }
}
