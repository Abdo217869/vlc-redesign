import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: plOverlay
    property bool open: false
    property string pickedColor: Theme.accent
    property bool includeQueue: true
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 92

    MouseArea { anchors.fill: parent; onClicked: plOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 450; height: 350
        radius: 14
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "playlist"; color: Theme.accent }
                Text { text: i18n.strings["new_playlist_title"] || "Create New Playlist"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: plOverlay.closeRequested() }
            }

            ColumnLayout {
                Layout.fillWidth: true; spacing: 6
                Text { text: i18n.strings["playlist_name"] || "Playlist Name"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Rectangle {
                    Layout.fillWidth: true; height: 38; radius: 8; color: Theme.bgInput; border.width: 1; border.color: nameField.activeFocus ? Theme.accent : Theme.divider
                    TextInput {
                        id: nameField
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; selectByMouse: true
                        Text { visible: !nameField.text; text: "Anime Playlist, Favorites..."; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true; spacing: 6
                Text { text: i18n.strings["playlist_desc"] || "Description (optional)"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Rectangle {
                    Layout.fillWidth: true; height: 38; radius: 8; color: Theme.bgInput; border.width: 1; border.color: descField.activeFocus ? Theme.accent : Theme.divider
                    TextInput {
                        id: descField
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true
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
                        border.width: plOverlay.pickedColor === modelData.hex ? 2.5 : 1
                        border.color: plOverlay.pickedColor === modelData.hex ? "#FFFFFF" : "transparent"
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: plOverlay.pickedColor = modelData.hex }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: (i18n.strings["select_media_optional"] || "Include current queue") + " (" + vlcEngine.queue.length + ")"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                ToggleSwitch { checked: plOverlay.includeQueue; onToggled: (v) => plOverlay.includeQueue = v }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 36; implicitWidth: cLbl.implicitWidth + 24; radius: Theme.radiusPill; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: cLbl; anchors.centerIn: parent; text: i18n.strings["cancel"] || "Cancel"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: plOverlay.closeRequested() }
                }
                Rectangle {
                    implicitHeight: 36; implicitWidth: okLbl.implicitWidth + 30; radius: Theme.radiusPill; color: Theme.accent
                    Text { id: okLbl; anchors.centerIn: parent; text: i18n.strings["create"] || "Create"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var paths = plOverlay.includeQueue ? vlcEngine.queue.map(function(q) { return q.path }) : []
                            libraryMgr.createPlaylist(nameField.text || "New Playlist", descField.text || "", plOverlay.pickedColor, paths)
                            nameField.text = ""; descField.text = ""
                            plOverlay.closeRequested()
                        }
                    }
                }
            }
        }
    }
}
