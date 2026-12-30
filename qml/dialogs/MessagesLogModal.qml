import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: logOverlay
    property bool open: false
    property int minLevel: 0  // 0=All, 2=Notice, 3=Warning, 4=Error
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    MouseArea { anchors.fill: parent; onClicked: logOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 760)
        height: Math.min(parent.height - 40, 520)
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 20; spacing: 12

            RowLayout {
                Layout.fillWidth: true; spacing: 8
                VectorIcon { width: 18; height: 18; name: "info"; color: Theme.accent }
                Text { text: i18n.strings["messages_logs"] || "Messages & Logs"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }

                ComboBox {
                    model: ["All", "Notice+", "Warning+", "Error"]
                    property var vals: [0, 2, 3, 4]
                    onActivated: (idx) => logOverlay.minLevel = vals[idx]
                }

                Rectangle {
                    implicitHeight: 30; implicitWidth: svLogLbl.implicitWidth + 18; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: svLogLbl; anchors.centerIn: parent; text: i18n.strings["save_logs"] || "Save"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { var f = dialogHelper.pickSaveLogFile(); if (f) vlcEngine.saveLogs(f) }
                    }
                }
                Rectangle {
                    implicitHeight: 30; implicitWidth: clLogLbl.implicitWidth + 18; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: clLogLbl; anchors.centerIn: parent; text: i18n.strings["clear_logs"] || "Clear"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.clearLogs() }
                }
                IconButton { iconName: "close"; iconSize: 14; onClicked: logOverlay.closeRequested() }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 10; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; clip: true

                ListView {
                    anchors.fill: parent; anchors.margins: 8
                    model: vlcEngine.vlcLogs
                    spacing: 2; clip: true
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Item {
                        required property var modelData
                        property bool showRow: (modelData.level_num || 0) >= logOverlay.minLevel
                        visible: showRow
                        width: ListView.view.width
                        height: showRow ? rowTxt.implicitHeight + 4 : 0

                        Text {
                            id: rowTxt
                            width: parent.width
                            wrapMode: Text.WrapAnywhere
                            font.family: "Consolas"
                            font.pixelSize: 11
                            color: modelData.level === "ERROR" ? Theme.danger : (modelData.level === "WARNING" ? Theme.warning : Theme.textSecondary)
                            text: "[" + modelData.time + "] [" + modelData.level + "] (" + modelData.module + ") " + modelData.message
                        }
                    }
                }
            }
        }
    }
}
