import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: capOverlay
    property bool open: false
    property string mode: "dshow"  // dshow | screen
    signal closeRequested()
    signal captureOpened()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    MouseArea { anchors.fill: parent; onClicked: capOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 460; height: 300
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "snapshot"; color: Theme.accent }
                Text { text: i18n.strings["open_capture"] || "Open Capture Device"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: capOverlay.closeRequested() }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Repeater {
                    model: [
                        { id: "dshow",  key: "capture_camera" },
                        { id: "screen", key: "capture_screen" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        property bool sel: capOverlay.mode === modelData.id
                        Layout.fillWidth: true; height: 36; radius: 8
                        color: sel ? Theme.accentSoft : Theme.bgCard
                        border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                        Text { anchors.centerIn: parent; text: i18n.strings[modelData.key] || modelData.id; color: sel ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: capOverlay.mode = modelData.id }
                    }
                }
            }

            Rectangle {
                visible: capOverlay.mode === "dshow"
                Layout.fillWidth: true; height: 38; radius: 8; color: Theme.bgInput; border.width: 1; border.color: devInput.activeFocus ? Theme.accent : Theme.divider
                TextInput {
                    id: devInput
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true
                    Text { visible: !devInput.text; text: "Video device name (leave blank for default camera)"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
                }
            }

            RowLayout {
                visible: capOverlay.mode === "screen"
                Layout.fillWidth: true
                Text { text: i18n.strings["capture_fps"] || "Frame Rate (FPS)"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                SpinBox { id: fpsSpin; from: 5; to: 60; value: 25 }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 34; implicitWidth: ccLbl.implicitWidth + 24; radius: Theme.radiusPill; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: ccLbl; anchors.centerIn: parent; text: i18n.strings["cancel"] || "Cancel"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: capOverlay.closeRequested() }
                }
                Rectangle {
                    implicitHeight: 34; implicitWidth: cpLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.accent
                    Text { id: cpLbl; anchors.centerIn: parent; text: i18n.strings["play"] || "Play"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            vlcEngine.openCaptureDevice(capOverlay.mode, devInput.text, fpsSpin.value)
                            capOverlay.captureOpened()
                            capOverlay.closeRequested()
                        }
                    }
                }
            }
        }
    }
}
