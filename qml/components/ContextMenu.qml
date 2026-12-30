import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

Popup {
    id: ctxMenu
    width: 248
    padding: 6
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    signal openFileClicked()
    signal openNetworkClicked()
    signal openDiscClicked()
    signal openCaptureClicked()
    signal openSubtitlesClicked()
    signal toggleEqualizerClicked()
    signal openVideoEffectsClicked()
    signal openJumpTimeClicked()
    signal openConvertStreamClicked()
    signal openMediaInfoClicked()
    signal openLogsClicked()
    signal openCustomizeClicked()
    signal toggleHideUiClicked()
    signal openMiniPlayerClicked()
    signal openShortcutsClicked()
    signal openSettingsClicked()
    signal addBookmarkClicked()

    background: Rectangle {
        radius: 12
        color: Theme.bgModal
        border.width: 1
        border.color: Theme.dividerBright
    }

    component MenuRow: Rectangle {
        property string iconName: ""
        property string label: ""
        property string shortcutHint: ""
        property bool active: false
        signal triggered()

        Layout.fillWidth: true
        height: 32
        radius: 7
        color: rowMa.containsMouse ? Theme.accentSoft : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            VectorIcon {
                width: 14; height: 14
                name: iconName
                color: active ? Theme.accent : (rowMa.containsMouse ? Theme.accent : Theme.textSecondary)
            }

            Text {
                Layout.fillWidth: true
                text: label
                color: active ? Theme.accent : Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: active ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            Text {
                visible: shortcutHint.length > 0
                text: shortcutHint
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
        }

        MouseArea {
            id: rowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                ctxMenu.close()
                triggered()
            }
        }
    }

    component MenuSep: Rectangle {
        Layout.fillWidth: true
        height: 1
        Layout.topMargin: 3
        Layout.bottomMargin: 3
        color: Theme.divider
    }

    contentItem: ColumnLayout {
        spacing: 2

        MenuRow {
            iconName: vlcEngine.isPlaying ? "pause" : "play"
            label: vlcEngine.isPlaying ? (i18n.strings["pause"] || "Pause") : (i18n.strings["play"] || "Play")
            shortcutHint: "Space"
            onTriggered: vlcEngine.togglePlayPause()
        }
        MenuRow {
            iconName: "play"
            label: i18n.strings["next_frame"] || "Next Frame"
            shortcutHint: "E"
            onTriggered: vlcEngine.nextFrame()
        }
        MenuRow {
            iconName: "history"
            label: i18n.strings["jump_to_time"] || "Jump to Time"
            shortcutHint: "Ctrl+T"
            onTriggered: ctxMenu.openJumpTimeClicked()
        }
        MenuRow {
            iconName: "folder"
            label: i18n.strings["open_file"] || "Open File"
            shortcutHint: "Ctrl+O"
            onTriggered: ctxMenu.openFileClicked()
        }
        MenuRow {
            iconName: "network"
            label: i18n.strings["open_network"] || "Open Network Stream"
            shortcutHint: "Ctrl+N"
            onTriggered: ctxMenu.openNetworkClicked()
        }
        MenuRow {
            iconName: "video"
            label: i18n.strings["open_disc"] || "Open Disc"
            shortcutHint: "Ctrl+D"
            onTriggered: ctxMenu.openDiscClicked()
        }
        MenuRow {
            iconName: "snapshot"
            label: i18n.strings["open_capture"] || "Open Capture Device"
            shortcutHint: "Ctrl+Shift+C"
            onTriggered: ctxMenu.openCaptureClicked()
        }

        MenuSep {}

        // Quick Speed Pill Row
        Item {
            Layout.fillWidth: true
            height: 30
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                spacing: 4
                Repeater {
                    model: [0.5, 1.0, 1.5, 2.0, 3.0]
                    delegate: Rectangle {
                        required property real modelData
                        Layout.fillWidth: true
                        height: 24
                        radius: 6
                        property bool sel: Math.abs(vlcEngine.playbackRate - modelData) < 0.05
                        color: sel ? Theme.accent : (spMa.containsMouse ? Theme.bgCardHover : Theme.bgCard)
                        Text {
                            anchors.centerIn: parent
                            text: modelData + "x"
                            color: sel ? "#FFFFFF" : Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: spMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { vlcEngine.setPlaybackRate(modelData); ctxMenu.close() }
                        }
                    }
                }
            }
        }

        // Quick Aspect Ratio Row
        Item {
            Layout.fillWidth: true
            height: 30
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                spacing: 4
                Repeater {
                    model: ["Default", "16:9", "4:3", "21:9", "Fill"]
                    delegate: Rectangle {
                        required property string modelData
                        Layout.fillWidth: true
                        height: 24
                        radius: 6
                        property bool sel: vlcEngine.aspectRatio === modelData
                        color: sel ? Theme.accent : (arMa.containsMouse ? Theme.bgCardHover : Theme.bgCard)
                        Text {
                            anchors.centerIn: parent
                            text: modelData === "Default" ? "Auto" : modelData
                            color: sel ? "#FFFFFF" : Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: arMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { vlcEngine.setAspectRatio(modelData); ctxMenu.close() }
                        }
                    }
                }
            }
        }

        MenuSep {}

        MenuRow {
            iconName: "subtitles"
            label: i18n.strings["subtitles"] || "Subtitles"
            shortcutHint: "V"
            onTriggered: ctxMenu.openSubtitlesClicked()
        }
        MenuRow {
            iconName: "audio"
            label: i18n.strings["audio"] || "Audio & Equalizer"
            onTriggered: ctxMenu.toggleEqualizerClicked()
        }
        MenuRow {
            iconName: "video"
            label: i18n.strings["video_effects"] || "Video Effects"
            onTriggered: ctxMenu.openVideoEffectsClicked()
        }
        MenuRow {
            iconName: "network"
            label: (i18n.strings["convert_save"] || "Convert") + " / Stream / Cast"
            onTriggered: ctxMenu.openConvertStreamClicked()
        }
        MenuRow {
            iconName: "info"
            label: i18n.strings["media_info"] || "Media Information"
            shortcutHint: "Ctrl+I"
            onTriggered: ctxMenu.openMediaInfoClicked()
        }
        MenuRow {
            iconName: "bookmarks"
            label: i18n.strings["add_bookmark"] || "Add Bookmark"
            shortcutHint: "Ctrl+B"
            onTriggered: ctxMenu.addBookmarkClicked()
        }
        MenuRow {
            iconName: "ab_loop"
            label: i18n.strings["ab_loop"] || "A-B Loop"
            active: vlcEngine.abLoopA >= 0
            shortcutHint: "L"
            onTriggered: vlcEngine.toggleAbLoopStep()
        }
        MenuRow {
            iconName: "snapshot"
            label: i18n.strings["snapshot"] || "Take Snapshot"
            shortcutHint: "Shift+S"
            onTriggered: vlcEngine.takeSnapshot()
        }
        MenuRow {
            iconName: "record"
            label: vlcEngine.isRecording ? (i18n.strings["stop_recording"] || "Stop Recording") : (i18n.strings["record"] || "Record Clip")
            active: vlcEngine.isRecording
            shortcutHint: "Shift+R"
            onTriggered: vlcEngine.toggleRecording()
        }

        MenuSep {}

        MenuRow {
            iconName: "customize"
            label: i18n.strings["customize_toolbar"] || "Customize Controls"
            onTriggered: ctxMenu.openCustomizeClicked()
        }
        MenuRow {
            iconName: "eye_off"
            label: i18n.strings["hide_ui"] || "Minimal Interface"
            shortcutHint: "Ctrl+H"
            onTriggered: ctxMenu.toggleHideUiClicked()
        }
        MenuRow {
            iconName: "maximize"
            label: i18n.strings["always_on_top"] || "Always on Top"
            active: settingsMgr.values["always_on_top"] === true
            onTriggered: settingsMgr.set("always_on_top", !(settingsMgr.values["always_on_top"] === true))
        }
        MenuRow {
            iconName: "info"
            label: i18n.strings["messages_logs"] || "Messages & Logs"
            shortcutHint: "Ctrl+Shift+M"
            onTriggered: ctxMenu.openLogsClicked()
        }
        MenuRow {
            iconName: "mini_player"
            label: i18n.strings["mini_player"] || "Mini Player"
            shortcutHint: "Ctrl+M"
            onTriggered: ctxMenu.openMiniPlayerClicked()
        }
        MenuRow {
            iconName: "keyboard"
            label: i18n.strings["shortcuts"] || "Keyboard Shortcuts"
            onTriggered: ctxMenu.openShortcutsClicked()
        }
        MenuRow {
            iconName: "settings"
            label: i18n.strings["settings"] || "Settings"
            shortcutHint: "Ctrl+,"
            onTriggered: ctxMenu.openSettingsClicked()
        }
    }
}
