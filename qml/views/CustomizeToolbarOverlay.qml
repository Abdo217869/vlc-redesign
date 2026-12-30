import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: custOverlay
    property bool open: false
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.58)
    z: 80

    MouseArea { anchors.fill: parent } // block click-through

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 760)
        height: Math.min(parent.height - 60, 520)
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                VectorIcon { name: "customize"; width: 20; height: 20; color: Theme.accent }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: i18n.strings["customize_title"] || "Customize Player Controls"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold
                    }
                    Text {
                        text: i18n.strings["customize_desc"] || "Reorder active buttons, toggle items, or apply a preset layout."
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily; font.pixelSize: 12
                    }
                }
                IconButton { iconName: "close"; iconSize: 15; onClicked: custOverlay.closeRequested() }
            }

            // Layout Presets (matching Figma Player customize variants)
            RowLayout {
                spacing: 8
                Repeater {
                    model: [
                        { id: "standard", key: "preset_standard" },
                        { id: "minimal",  key: "preset_minimal" },
                        { id: "pro",      key: "preset_pro" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        implicitHeight: 32
                        implicitWidth: pLbl.implicitWidth + 24
                        radius: Theme.radiusPill
                        color: pMa.containsMouse ? Theme.accentSoft : Theme.bgCard
                        border.width: 1; border.color: pMa.containsMouse ? Theme.accentBorder : Theme.divider
                        Text {
                            id: pLbl; anchors.centerIn: parent
                            text: i18n.strings[modelData.key] || modelData.id
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
                        }
                        MouseArea {
                            id: pMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: settingsMgr.applyToolbarPreset(modelData.id)
                        }
                    }
                }
            }

            // Active Toolbar Preview (Interactive drag/reorder & remove)
            Text {
                text: i18n.strings["active_controls"] || "Active Toolbar"
                color: Theme.textSecondary
                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
            }

            Rectangle {
                Layout.fillWidth: true
                height: 112
                radius: 12
                color: Theme.bgCard
                border.width: 1; border.color: Theme.accentBorder

                Flow {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    Repeater {
                        model: settingsMgr.toolbarButtons
                        delegate: Rectangle {
                            required property string modelData
                            required property int index
                            height: 36
                            width: chipRow.implicitWidth + 18
                            radius: 9
                            color: Theme.accentSoft
                            border.width: 1; border.color: Theme.accentBorder

                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 6

                                Rectangle {
                                    width: 18; height: 18; radius: 4; color: "transparent"
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { anchors.centerIn: parent; text: "‹"; color: Theme.textSecondary; font.pixelSize: 13 }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (index > 0) settingsMgr.moveToolbarButton(index, index - 1)
                                    }
                                }

                                VectorIcon {
                                    width: 14; height: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: modelData
                                    color: Theme.accent
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: i18n.strings[modelData] || modelData
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                                }

                                Rectangle {
                                    width: 18; height: 18; radius: 4; color: "transparent"
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { anchors.centerIn: parent; text: "›"; color: Theme.textSecondary; font.pixelSize: 13 }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (index < settingsMgr.toolbarButtons.length - 1) settingsMgr.moveToolbarButton(index, index + 1)
                                    }
                                }

                                Rectangle {
                                    width: 18; height: 18; radius: 9; color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2)
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text { anchors.centerIn: parent; text: "×"; color: Theme.danger; font.pixelSize: 11; font.weight: Font.Bold }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: settingsMgr.toggleToolbarButton(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Available Buttons Palette
            Text {
                text: i18n.strings["available_controls"] || "Available Buttons (click to add/remove)"
                color: Theme.textSecondary
                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: availFlow.implicitHeight
                clip: true

                Flow {
                    id: availFlow
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: settingsMgr.allToolbarButtons
                        delegate: Rectangle {
                            required property string modelData
                            property bool isAdded: settingsMgr.toolbarButtons.indexOf(modelData) >= 0
                            height: 36
                            width: avRow.implicitWidth + 22
                            radius: 9
                            color: isAdded ? Theme.bgCardHover : Theme.bgCard
                            border.width: 1
                            border.color: isAdded ? Theme.accent : Theme.divider

                            Row {
                                id: avRow
                                anchors.centerIn: parent
                                spacing: 7
                                VectorIcon {
                                    width: 14; height: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: modelData
                                    color: isAdded ? Theme.accent : Theme.textSecondary
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: i18n.strings[modelData] || modelData
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily; font.pixelSize: 12
                                }
                                VectorIcon {
                                    width: 12; height: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: isAdded ? "check" : "plus"
                                    color: isAdded ? Theme.accent : Theme.textMuted
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: settingsMgr.toggleToolbarButton(modelData)
                            }
                        }
                    }
                }
            }

            // Footer
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 36; implicitWidth: doneLbl.implicitWidth + 32; radius: Theme.radiusPill
                    color: Theme.accent
                    Text { id: doneLbl; anchors.centerIn: parent; text: i18n.strings["done"] || "Done"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: custOverlay.closeRequested() }
                }
            }
        }
    }
}
