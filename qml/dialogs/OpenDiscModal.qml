import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: discOverlay
    property bool open: false
    property string discType: "dvd"
    property var drives: ["D:"]
    signal closeRequested()
    signal discOpened()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    onOpenChanged: if (open) drives = dialogHelper.listOpticalDrives()

    MouseArea { anchors.fill: parent; onClicked: discOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 460; height: 340
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "video"; color: Theme.accent }
                Text { text: i18n.strings["open_disc"] || "Open Disc"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: discOverlay.closeRequested() }
            }

            // Disc Type Pills
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Repeater {
                    model: [{ id: "dvd", label: "DVD" }, { id: "bluray", label: "Blu-ray" }, { id: "cdda", label: "Audio CD" }]
                    delegate: Rectangle {
                        required property var modelData
                        property bool sel: discOverlay.discType === modelData.id
                        Layout.fillWidth: true; height: 36; radius: 8
                        color: sel ? Theme.accentSoft : Theme.bgCard
                        border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                        Text { anchors.centerIn: parent; text: modelData.label; color: sel ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: discOverlay.discType = modelData.id }
                    }
                }
            }

            // Drive Picker
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Text { text: i18n.strings["drive_letter"] || "Drive"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                ComboBox { id: driveCombo; Layout.preferredWidth: 140; model: discOverlay.drives }
            }

            // DVD Menu Navigation pad
            Text { text: i18n.strings["dvd_controls"] || "DVD Menu Navigation"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                Repeater {
                    model: [
                        { dir: "up", lbl: "▲" }, { dir: "down", lbl: "▼" },
                        { dir: "left", lbl: "◀" }, { dir: "right", lbl: "▶" },
                        { dir: "activate", lbl: "OK" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        Text { anchors.centerIn: parent; text: modelData.lbl; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.navigateDvd(modelData.dir) }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 34; implicitWidth: dcLbl.implicitWidth + 24; radius: Theme.radiusPill; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: dcLbl; anchors.centerIn: parent; text: i18n.strings["cancel"] || "Cancel"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: discOverlay.closeRequested() }
                }
                Rectangle {
                    implicitHeight: 34; implicitWidth: dpLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.accent
                    Text { id: dpLbl; anchors.centerIn: parent; text: i18n.strings["play"] || "Play"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            vlcEngine.openDisc(discOverlay.discType, driveCombo.currentText || "D:")
                            discOverlay.discOpened()
                            discOverlay.closeRequested()
                        }
                    }
                }
            }
        }
    }
}
