import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: netOverlay
    property bool open: false
    property bool saveStream: true
    signal closeRequested()
    signal playStreamRequested(string url)

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 92

    MouseArea { anchors.fill: parent; onClicked: netOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 540; height: 380
        radius: 14
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "network"; color: Theme.accent }
                Text { text: i18n.strings["open_network_title"] || "Open Network Stream"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: netOverlay.closeRequested() }
            }

            ColumnLayout {
                Layout.fillWidth: true; spacing: 6
                Text { text: i18n.strings["network_url_label"] || "Network URL"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Rectangle {
                    Layout.fillWidth: true; height: 40; radius: 9; color: Theme.bgInput; border.width: 1; border.color: urlField.activeFocus ? Theme.accent : Theme.divider
                    TextInput {
                        id: urlField
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true
                        Text { visible: !urlField.text; text: i18n.strings["network_url_placeholder"] || "https://example.com/stream.m3u8"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: i18n.strings["save_to_bookmarks"] || "Save to Network Library"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                ToggleSwitch { checked: netOverlay.saveStream; onToggled: (v) => netOverlay.saveStream = v }
            }

            Text { visible: libraryMgr.networkStreams.length > 0; text: i18n.strings["recent_streams"] || "Recent Streams"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }

            ListView {
                Layout.fillWidth: true; Layout.fillHeight: true
                model: libraryMgr.networkStreams
                spacing: 4; clip: true
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 34; radius: 7; color: rMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                        Text { text: modelData.protocol; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Bold }
                        Text { Layout.fillWidth: true; text: modelData.url; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideMiddle }
                    }
                    MouseArea { id: rMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: urlField.text = modelData.url }
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 36; implicitWidth: ncLbl.implicitWidth + 24; radius: Theme.radiusPill; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: ncLbl; anchors.centerIn: parent; text: i18n.strings["cancel"] || "Cancel"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: netOverlay.closeRequested() }
                }
                Rectangle {
                    implicitHeight: 36; implicitWidth: npLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.accent
                    Text { id: npLbl; anchors.centerIn: parent; text: i18n.strings["play_stream"] || "Play Stream"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var u = urlField.text.trim()
                            if (u.length > 0) {
                                if (netOverlay.saveStream) libraryMgr.addNetworkStream(u, "", true)
                                netOverlay.playStreamRequested(u)
                                netOverlay.closeRequested()
                            }
                        }
                    }
                }
            }
        }
    }
}
