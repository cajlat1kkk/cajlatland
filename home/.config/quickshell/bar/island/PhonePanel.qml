pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell

import "../../theme"
import "../../services"
import "../../components"

ColumnLayout {
    id: root

    signal closed()

    property string sharingDeviceId: ""

    spacing: 14

    Component.onCompleted: PhoneService.refresh()

    FileDialog {
        id: shareDialog
        title: Tr.t("Send file to phone")
        onAccepted: {
            const url = selectedFile.toString()
            const localPath = url.startsWith("file://") ? decodeURIComponent(url.slice(7)) : url
            PhoneService.shareFile(root.sharingDeviceId, localPath)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: "󰄜"
            font.family: Theme.fontMono
            font.pixelSize: 18
            color: Theme.accent
        }

        Text {
            Layout.fillWidth: true
            text: Tr.t("Phone")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Font.DemiBold
            color: Theme.text
        }

        IconButton {
            icon: "󰑐"
            iconSize: 14
            onClicked: PhoneService.refresh()
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Text {
            anchors.centerIn: parent
            visible: PhoneService.ready && (!PhoneService.available || PhoneService.devices.length === 0)
            width: parent.width * 0.85
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: !PhoneService.available
                ? Tr.t("Install kdeconnect to pair a phone and share files or clipboard.")
                : Tr.t("No paired phones found. Pair a device in KDE Connect.")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeRegular
            color: Theme.textMuted
        }

        ListView {
            anchors.fill: parent
            clip: true
            spacing: 8
            model: PhoneService.devices
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: dev

                required property var modelData

                width: ListView.view.width
                height: 64
                radius: 14
                color: Theme.islandSurface
                border.color: dev.modelData.reachable ? Theme.islandBorder : "transparent"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 10

                    Text {
                        text: dev.modelData.reachable ? "󰄜" : "󰄝"
                        font.family: Theme.fontMono
                        font.pixelSize: 18
                        color: dev.modelData.reachable ? Theme.accent : Theme.textMuted
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: dev.modelData.name
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeRegular
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!dev.modelData.reachable)
                                    return Tr.t("Offline")
                                if (dev.modelData.charge >= 0)
                                    return dev.modelData.charging
                                        ? Tr.t("%1% · charging").arg(dev.modelData.charge)
                                        : Tr.t("%1% battery").arg(dev.modelData.charge)
                                return Tr.t("Connected")
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            color: Theme.textMuted
                        }
                    }

                    PillButton {
                        visible: dev.modelData.reachable
                        icon: "󰂚"
                        text: Tr.t("Ring")
                        horizontalPadding: 10
                        onClicked: PhoneService.ring(dev.modelData.id)
                    }

                    PillButton {
                        visible: dev.modelData.reachable
                        icon: "󰅍"
                        text: Tr.t("Clipboard")
                        horizontalPadding: 10
                        onClicked: PhoneService.sendClipboard(dev.modelData.id)
                    }

                    PillButton {
                        visible: dev.modelData.reachable
                        icon: "󰁦"
                        text: Tr.t("Send")
                        horizontalPadding: 10
                        onClicked: {
                            root.sharingDeviceId = dev.modelData.id
                            shareDialog.open()
                        }
                    }
                }
            }
        }
    }
}
