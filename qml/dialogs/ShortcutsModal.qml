import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: scOverlay
    property bool open: false
    property string query: ""
    property string capturingAction: ""
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    MouseArea { anchors.fill: parent; onClicked: scOverlay.closeRequested() }

    // Key capture handler when rebinding a shortcut
    Item {
        id: keyCatcher
        focus: scOverlay.open && scOverlay.capturingAction !== ""
        Keys.onPressed: (event) => {
            if (scOverlay.capturingAction === "") return
            if (event.key === Qt.Key_Escape) {
                scOverlay.capturingAction = ""
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Control || event.key === Qt.Key_Shift || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta) {
                return
            }
            var parts = []
            if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl")
            if (event.modifiers & Qt.ShiftModifier) parts.push("Shift")
            if (event.modifiers & Qt.AltModifier) parts.push("Alt")

            var keyName = ""
            if (event.key === Qt.Key_Space) keyName = "Space"
            else if (event.key === Qt.Key_Left) keyName = "Left"
            else if (event.key === Qt.Key_Right) keyName = "Right"
            else if (event.key === Qt.Key_Up) keyName = "Up"
            else if (event.key === Qt.Key_Down) keyName = "Down"
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) keyName = "Enter"
            else keyName = event.text ? event.text.toUpperCase() : ("Key_" + event.key)

            parts.push(keyName)
            settingsMgr.setShortcut(scOverlay.capturingAction, parts.join("+"))
            scOverlay.capturingAction = ""
            event.accepted = true
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 680)
        height: Math.min(parent.height - 40, 580)
        radius: 14
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "keyboard"; color: Theme.accent }
                Text { text: i18n.strings["shortcuts_title"] || "Keyboard Shortcuts"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold; Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 30; implicitWidth: rstLbl.implicitWidth + 20; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: rstLbl; anchors.centerIn: parent; text: i18n.strings["reset_defaults"] || "Reset Defaults"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.resetShortcuts() }
                }
                IconButton { iconName: "close"; iconSize: 14; onClicked: scOverlay.closeRequested() }
            }

            Text { text: i18n.strings["shortcuts_desc"] || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }

            // Search box
            Rectangle {
                Layout.fillWidth: true; height: 36; radius: 8; color: Theme.bgInput; border.width: 1; border.color: scSearch.activeFocus ? Theme.accent : Theme.divider
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 6
                    VectorIcon { width: 14; height: 14; name: "search"; color: Theme.textMuted }
                    TextInput {
                        id: scSearch
                        Layout.fillWidth: true; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12
                        verticalAlignment: TextInput.AlignVCenter; selectByMouse: true
                        onTextChanged: scOverlay.query = text.toLowerCase().trim()
                        Text { visible: !scSearch.text; text: i18n.strings["shortcuts_search"] || "Search shortcuts..."; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }

            // Shortcuts List
            ListView {
                Layout.fillWidth: true; Layout.fillHeight: true
                model: settingsMgr.shortcutsList
                spacing: 6; clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    required property var modelData
                    property string lbl: i18n.isRtl ? modelData.label_ar : modelData.label_en
                    property bool match: scOverlay.query === "" || lbl.toLowerCase().indexOf(scOverlay.query) >= 0 || modelData.key.toLowerCase().indexOf(scOverlay.query) >= 0
                    visible: match
                    width: ListView.view.width
                    height: match ? 42 : 0
                    radius: 8
                    color: Theme.bgCard
                    border.width: 1; border.color: scOverlay.capturingAction === modelData.action ? Theme.accent : Theme.divider

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 10
                        Text { text: lbl; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                        Text { text: modelData.category; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 10 }
                        Rectangle {
                            implicitHeight: 26; implicitWidth: Math.max(64, keyPillLbl.implicitWidth + 18)
                            radius: 6
                            color: scOverlay.capturingAction === modelData.action ? Theme.accent : Theme.bgInput
                            border.width: 1; border.color: Theme.dividerBright
                            Text {
                                id: keyPillLbl; anchors.centerIn: parent
                                text: scOverlay.capturingAction === modelData.action ? (i18n.strings["press_new_key"] || "Press key...") : modelData.key
                                color: scOverlay.capturingAction === modelData.action ? "#FFFFFF" : Theme.textPrimary
                                font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    scOverlay.capturingAction = modelData.action
                                    keyCatcher.forceActiveFocus()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
