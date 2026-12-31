// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   N O T I F I C A T I O N   L I S T                                      │
// │   app-grouped notification history with inline progress bars             │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

import Quickshell.Services.Notifications

import "../../../theme"
import "../../../services"
import "../../../components"

Card {
    id: root

    property var expandedGroups: ({})

    function isExpanded(key: string): bool {
        return root.expandedGroups[key] === true
    }

    function toggleGroup(key: string): void {
        const next = Object.assign({}, root.expandedGroups)
        next[key] = !next[key]
        root.expandedGroups = next
    }

    readonly property var displayRows: {
        if (!SettingsService.groupNotifications)
            return NotificationService.history.map(entry => ({ kind: "item", entry: entry, nested: false, groupKey: "" }))
        const out = []
        for (const group of NotificationService.groupedHistory) {
            if (group.count === 1) {
                out.push({ kind: "item", entry: group.items[0], nested: false, groupKey: group.key })
            } else {
                const open = root.isExpanded(group.key)
                out.push({ kind: "group", group: group, open: open })
                if (open) {
                    for (const entry of group.items)
                        out.push({ kind: "item", entry: entry, nested: true, groupKey: group.key })
                }
            }
        }
        return out
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NotificationText {
                text: Tr.t("Notifications")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
            }

            Rectangle {
                visible: NotificationService.history.length > 0
                implicitWidth: Math.max(18, count.implicitWidth + 10)
                implicitHeight: 17
                radius: height / 2
                color: Theme.surfaceHoverIn(QsWindow.window)

                NotificationText {
                    id: count
                    anchors.centerIn: parent
                    text: NotificationService.history.length
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    font.weight: Font.DemiBold
                }
            }

            Item { Layout.fillWidth: true }

            NotificationText {
                visible: NotificationService.history.length > 0
                text: Tr.t("Clear")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.underline: clearMouse.containsMouse

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.clearHistory()
                }
            }
        }

        NotificationText {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: NotificationService.history.length === 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Tr.t("Nothing new")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: NotificationService.history.length > 0
            clip: true
            spacing: 6
            model: root.displayRows

            delegate: Item {
                id: rowHost
                required property var modelData
                readonly property bool isGroup: rowHost.modelData.kind === "group"

                width: ListView.view.width
                height: rowHost.isGroup ? 42 : 56

                // Collapsible app group header
                Rectangle {
                    visible: rowHost.isGroup
                    anchors.fill: parent
                    radius: Theme.radiusSmall
                    color: grpMouse.containsMouse ? Theme.controlHover : Theme.controlBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        LucideIcon {
                            name: rowHost.modelData.open ? "chevron-down" : "chevron-right"
                            size: 14
                            color: Theme.panelMuted
                        }

                        NotificationText {
                            Layout.fillWidth: true
                            text: rowHost.isGroup ? rowHost.modelData.group.appName : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                        }

                        Rectangle {
                            implicitWidth: Math.max(20, grpCount.implicitWidth + 10)
                            implicitHeight: 18
                            radius: Theme.radiusPill
                            color: Theme.accentWash
                            border.color: Theme.accentBorder
                            border.width: 1

                            Text {
                                id: grpCount
                                anchors.centerIn: parent
                                text: rowHost.isGroup ? String(rowHost.modelData.group.count) : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Theme.panelAccent
                            }
                        }

                        IconButton {
                            icon: "󰅖"
                            iconSize: 11
                            onClicked: {
                                if (rowHost.isGroup)
                                    NotificationService.clearGroup(rowHost.modelData.group.key)
                            }
                        }
                    }

                    MouseArea {
                        id: grpMouse
                        anchors.fill: parent
                        anchors.rightMargin: 36
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (rowHost.isGroup)
                                root.toggleGroup(rowHost.modelData.group.key)
                        }
                    }
                }

                // Individual notification entry (standalone or nested under app group)
                Rectangle {
                    id: entry
                    visible: !rowHost.isGroup
                    anchors.fill: parent
                    anchors.leftMargin: (!rowHost.isGroup && rowHost.modelData.nested) ? 14 : 0
                    radius: Theme.radiusSmall
                    color: entryMouse.containsMouse
                        ? Theme.surfaceHoverIn(QsWindow.window)
                        : Qt.alpha(Theme.surfaceHoverIn(QsWindow.window), 0)

                    readonly property var itemData: rowHost.isGroup ? null : rowHost.modelData.entry
                    readonly property bool critical: itemData !== null && itemData.urgency === NotificationUrgency.Critical
                    readonly property bool opens: itemData !== null && NotificationService.opens(itemData)
                    readonly property real progress: (itemData && typeof itemData.progress === "number") ? itemData.progress : -1

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 6
                        anchors.bottomMargin: entry.progress >= 0 ? 5 : 0
                        spacing: 9

                        Item {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            Layout.alignment: Qt.AlignVCenter

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: width * Theme.pictureCorner
                                color: mark.visible ? "transparent"
                                    : (entry.critical ? Theme.red : Theme.surfaceHoverIn(QsWindow.window))

                                Image {
                                    id: image
                                    anchors.fill: parent
                                    source: entry.itemData ? (entry.itemData.image ?? "") : ""
                                    visible: source != "" && status === Image.Ready
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    sourceSize.width: 60
                                    sourceSize.height: 60
                                }

                                Image {
                                    id: mark
                                    anchors.fill: parent
                                    source: (image.visible || !entry.itemData) ? ""
                                        : (NotificationService.iconOf(entry.itemData.icon ?? "",
                                                entry.itemData.appName ?? "")
                                            || NotificationService.standIn(entry.critical))
                                    visible: !image.visible && status === Image.Ready
                                    asynchronous: true
                                    sourceSize.width: 60
                                    sourceSize.height: 60
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !image.visible && !mark.visible
                                    text: entry.critical ? "󰀪" : "󰂚"
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                    color: entry.critical ? Theme.accentText : Theme.accent
                                }
                            }

                            NotificationBadge {
                                shown: image.visible
                                x: -3
                                y: parent.height - height + 3
                                size: 14
                                icon: entry.itemData ? (entry.itemData.icon ?? "") : ""
                                appName: entry.itemData ? (entry.itemData.appName ?? "") : ""
                                body: entry.itemData ? (entry.itemData.body ?? "") : ""
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            NotificationText {
                                Layout.fillWidth: true
                                text: entry.itemData ? entry.itemData.summary : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.DemiBold
                            }

                            NotificationText {
                                Layout.fillWidth: true
                                visible: text !== ""
                                bodyMarkup: entry.itemData ? (entry.itemData.body ?? "") : ""
                                textFormat: Text.StyledText
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeLabel
                            }

                            NotificationText {
                                Layout.fillWidth: true
                                text: entry.itemData
                                    ? (entry.progress >= 0
                                        ? `${entry.itemData.appName} · ${Math.round(entry.progress * 100)}%`
                                        : entry.itemData.appName)
                                    : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                            }
                        }

                        IconButton {
                            Layout.alignment: Qt.AlignVCenter
                            visible: entryMouse.containsMouse
                            icon: "󰅖"
                            iconSize: 11
                            onClicked: {
                                if (entry.itemData)
                                    NotificationService.remove(entry.itemData)
                            }
                        }
                    }

                    // Inline copper progress bar for download/update notifications
                    Rectangle {
                        visible: entry.progress >= 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        anchors.bottomMargin: 3
                        height: 3
                        radius: 2
                        color: Theme.controlBg

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, entry.progress))
                            height: parent.height
                            radius: parent.radius
                            color: Theme.accent
                        }
                    }

                    MouseArea {
                        id: entryMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        cursorShape: entry.opens ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }

                    TapHandler {
                        enabled: entry.opens
                        onTapped: {
                            if (entry.itemData && NotificationService.open(entry.itemData)
                                    && ModuleService.shownPanel !== "")
                                ModuleService.togglePanel(ModuleService.shownPanel)
                        }
                    }
                }
            }
        }
    }
}
