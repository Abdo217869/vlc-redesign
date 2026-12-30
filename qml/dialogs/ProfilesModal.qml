import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: profOverlay
    property bool open: false
    property string selectedAccent: "#FF8800"
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 92

    MouseArea { anchors.fill: parent; onClicked: profOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 480; height: 460
        radius: 14
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "profile"; color: Theme.accent }
                Text { text: i18n.strings["profiles_title"] || "User Profiles"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: profOverlay.closeRequested() }
            }

            Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: i18n.strings["profiles_desc"] || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }

            // Existing profiles list
            ListView {
                Layout.fillWidth: true; Layout.fillHeight: true
                model: settingsMgr.profiles
                spacing: 8; clip: true
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 54; radius: 10
                    color: modelData.is_active ? Theme.accentSoft : Theme.bgCard
                    border.width: 1; border.color: modelData.is_active ? Theme.accent : Theme.divider

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: modelData.accent_color || Theme.accent
                            Text { anchors.centerIn: parent; text: (modelData.name || "P").charAt(0).toUpperCase(); color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Text { text: (modelData.theme_mode || "dark") + " • " + (modelData.language || "en").toUpperCase(); color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        }
                        Rectangle {
                            visible: modelData.is_active
                            implicitHeight: 24; implicitWidth: actLbl.implicitWidth + 16; radius: Theme.radiusPill; color: Theme.accent
                            Text { id: actLbl; anchors.centerIn: parent; text: i18n.strings["active_profile"] || "Active"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Bold }
                        }
                        Rectangle {
                            visible: !modelData.is_active
                            implicitHeight: 28; implicitWidth: swLbl.implicitWidth + 18; radius: 7; color: Theme.bgElevated; border.width: 1; border.color: Theme.dividerBright
                            Text { id: swLbl; anchors.centerIn: parent; text: i18n.strings["switch_profile"] || "Switch"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.switchProfile(modelData.id) }
                        }
                        IconButton {
                            visible: modelData.id !== "default"
                            iconName: "trash"; iconSize: 13; implicitWidth: 26; implicitHeight: 26
                            onClicked: settingsMgr.deleteProfile(modelData.id)
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

            // Create new profile
            Text { text: i18n.strings["new_profile"] || "Create New Profile"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }

            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Rectangle {
                    Layout.fillWidth: true; height: 36; radius: 8; color: Theme.bgInput; border.width: 1; border.color: newProfInput.activeFocus ? Theme.accent : Theme.divider
                    TextInput {
                        id: newProfInput
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true
                        Text { visible: !newProfInput.text; text: i18n.strings["profile_name"] || "e.g. Movies, Kids, Late Night"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
                Rectangle {
                    implicitHeight: 36; implicitWidth: crLbl.implicitWidth + 24; radius: 8; color: Theme.accent
                    Text { id: crLbl; anchors.centerIn: parent; text: i18n.strings["create"] || "Create"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (newProfInput.text.trim().length > 0) {
                                var pid = settingsMgr.createProfile(newProfInput.text.trim(), profOverlay.selectedAccent)
                                newProfInput.text = ""
                                settingsMgr.switchProfile(pid)
                            }
                        }
                    }
                }
            }

            Row {
                spacing: 8
                Repeater {
                    model: settingsMgr.accentPalette
                    delegate: Rectangle {
                        required property var modelData
                        width: 22; height: 22; radius: 11; color: modelData.hex
                        border.width: profOverlay.selectedAccent === modelData.hex ? 2.5 : 1
                        border.color: profOverlay.selectedAccent === modelData.hex ? "#FFFFFF" : "transparent"
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: profOverlay.selectedAccent = modelData.hex }
                    }
                }
            }
        }
    }
}
