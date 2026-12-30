import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: jumpOverlay
    property bool open: false
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 94

    onOpenChanged: {
        if (open) {
            timeInput.text = vlcEngine.positionText
            timeInput.forceActiveFocus()
            timeInput.selectAll()
        }
    }

    MouseArea { anchors.fill: parent; onClicked: jumpOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 380; height: 200
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "history"; color: Theme.accent }
                Text { text: i18n.strings["jump_to_time"] || "Jump to Time"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: jumpOverlay.closeRequested() }
            }

            Rectangle {
                Layout.fillWidth: true; height: 42; radius: 9; color: Theme.bgInput
                border.width: 1; border.color: timeInput.activeFocus ? Theme.accent : Theme.divider
                TextInput {
                    id: timeInput
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold
                    selectByMouse: true
                    Keys.onReturnPressed: { vlcEngine.jumpToTimeText(timeInput.text); jumpOverlay.closeRequested() }
                    Keys.onEnterPressed: { vlcEngine.jumpToTimeText(timeInput.text); jumpOverlay.closeRequested() }
                    Keys.onEscapePressed: jumpOverlay.closeRequested()
                    Text { visible: !timeInput.text; text: i18n.strings["jump_placeholder"] || "HH:MM:SS"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Text { text: vlcEngine.positionText + " / " + vlcEngine.durationText; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 34; implicitWidth: jLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.accent
                    Text { id: jLbl; anchors.centerIn: parent; text: i18n.strings["jump"] || "Jump"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { vlcEngine.jumpToTimeText(timeInput.text); jumpOverlay.closeRequested() } }
                }
            }
        }
    }
}
