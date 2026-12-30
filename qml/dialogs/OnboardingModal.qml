import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: onbOverlay
    property bool open: false
    property int step: 0  // 0, 1, 2 (Figma Onboarding ×3)
    signal completed()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.68)
    z: 95

    MouseArea { anchors.fill: parent }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 620)
        height: 490
        radius: 14
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 18

            // Step indicator dots
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Image { source: "../../assets/icons/vlc_cone.svg"; width: 24; height: 24; sourceSize.width: 24; sourceSize.height: 24 }
                Text { text: i18n.strings["app_name"] || "VLC Media Player"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold }
                Item { Layout.fillWidth: true }
                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        width: onbOverlay.step === index ? 24 : 8
                        height: 8; radius: 4
                        color: onbOverlay.step === index ? Theme.accent : Theme.dividerBright
                        Behavior on width { NumberAnimation { duration: 150 } }
                    }
                }
            }

            // STEP 1: Welcome + Language + Theme + Accent
            ColumnLayout {
                visible: onbOverlay.step === 0
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                Text { text: i18n.strings["onb_step1_title"] || "Welcome to VLC Redesign"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 22; font.weight: Font.Bold }
                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: i18n.strings["onb_step1_desc"] || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }

                // Language pills
                Text { text: i18n.strings["set_language"] || "Language"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                RowLayout {
                    spacing: 10
                    Repeater {
                        model: [{ code: "en", lbl: "English (LTR)" }, { code: "ar", lbl: "العربية (RTL)" }]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: i18n.language === modelData.code
                            Layout.fillWidth: true; height: 40; radius: 10
                            color: sel ? Theme.accentSoft : Theme.bgCard
                            border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                            Text { anchors.centerIn: parent; text: modelData.lbl; color: sel ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.set("language", modelData.code) }
                        }
                    }
                }

                // Theme pills
                Text { text: i18n.strings["set_theme"] || "Theme"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                RowLayout {
                    spacing: 10
                    Repeater {
                        model: [{ id: "dark", key: "theme_dark" }, { id: "light", key: "theme_light" }, { id: "system", key: "theme_system" }]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: settingsMgr.themeMode === modelData.id
                            Layout.fillWidth: true; height: 38; radius: 10
                            color: sel ? Theme.accentSoft : Theme.bgCard
                            border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                            Text { anchors.centerIn: parent; text: i18n.strings[modelData.key] || modelData.id; color: sel ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.set("theme_mode", modelData.id) }
                        }
                    }
                }

                // 9 Accent colors
                Text { text: i18n.strings["set_accent"] || "Accent Color"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                Row {
                    spacing: 10
                    Repeater {
                        model: settingsMgr.accentPalette
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: settingsMgr.accentId === modelData.id
                            width: 28; height: 28; radius: 14
                            color: modelData.hex
                            border.width: sel ? 3 : 1; border.color: sel ? "#FFFFFF" : Qt.rgba(0, 0, 0, 0.25)
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.setAccent(modelData.id, modelData.hex) }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // STEP 2: Media Library Folders
            ColumnLayout {
                visible: onbOverlay.step === 1
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12

                Text { text: i18n.strings["onb_step2_title"] || "Set Up Your Media Library"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 22; font.weight: Font.Bold }
                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: i18n.strings["onb_step2_desc"] || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }

                Repeater {
                    model: settingsMgr.values["watched_folders"] || []
                    delegate: Rectangle {
                        required property string modelData
                        Layout.fillWidth: true; height: 42; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 8; spacing: 8
                            VectorIcon { width: 15; height: 15; name: "folder"; color: Theme.accent }
                            Text { Layout.fillWidth: true; text: modelData; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                            IconButton { iconName: "trash"; iconSize: 13; implicitWidth: 26; implicitHeight: 26; onClicked: settingsMgr.removeWatchedFolder(modelData) }
                        }
                    }
                }

                Rectangle {
                    implicitHeight: 36; implicitWidth: addFLbl.implicitWidth + 28; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.accentBorder
                    Text { id: addFLbl; anchors.centerIn: parent; text: "+ " + (i18n.strings["add_folder"] || "Add Folder"); color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { var d = dialogHelper.pickFolder("Add Media Folder"); if (d) settingsMgr.addWatchedFolder(d) }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // STEP 3: Privacy & Smart Features
            ColumnLayout {
                visible: onbOverlay.step === 2
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12

                Text { text: i18n.strings["onb_step3_title"] || "Ready to Play Everything"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 22; font.weight: Font.Bold }
                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: i18n.strings["onb_step3_desc"] || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }

                Repeater {
                    model: [
                        { key: "remember_position", title: "set_remember_position", desc: "set_remember_position_desc" },
                        { key: "save_history",      title: "set_save_history",      desc: "set_save_history_desc" },
                        { key: "hw_decode",         title: "set_hw_decode",         desc: "set_hw_decode_desc" },
                        { key: "sub_autoload",      title: "set_sub_autoload",      desc: "set_sub_autoload_desc" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true; height: 56; radius: 10; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: i18n.strings[modelData.title] || modelData.key; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                                Text { text: i18n.strings[modelData.desc] || ""; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            ToggleSwitch {
                                checked: settingsMgr.values[modelData.key] !== false
                                onToggled: (v) => settingsMgr.set(modelData.key, v)
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // Footer buttons
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    implicitHeight: 36; implicitWidth: skipLbl.implicitWidth + 24; radius: Theme.radiusPill; color: "transparent"
                    Text { id: skipLbl; anchors.centerIn: parent; text: i18n.strings["skip"] || "Skip"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            settingsMgr.set("onboarding_completed", true)
                            onbOverlay.completed()
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: onbOverlay.step > 0
                    implicitHeight: 36; implicitWidth: prevLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: prevLbl; anchors.centerIn: parent; text: i18n.strings["prev_step"] || "Back"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: onbOverlay.step -= 1 }
                }

                Rectangle {
                    implicitHeight: 36; implicitWidth: nextLbl.implicitWidth + 32; radius: Theme.radiusPill; color: Theme.accent
                    Text {
                        id: nextLbl; anchors.centerIn: parent
                        text: onbOverlay.step < 2 ? (i18n.strings["next_step"] || "Continue") : (i18n.strings["get_started"] || "Get Started")
                        color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (onbOverlay.step < 2) {
                                onbOverlay.step += 1
                            } else {
                                settingsMgr.set("onboarding_completed", true)
                                libraryMgr.scanFolders(settingsMgr.values["watched_folders"] || [])
                                onbOverlay.completed()
                            }
                        }
                    }
                }
            }
        }
    }
}
