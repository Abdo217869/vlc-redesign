import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: drawer
    property bool open: false
    signal closeRequested()
    signal saveAsPlaylistClicked()

    width: 340
    color: Theme.bgModal
    border.width: 1
    border.color: Theme.dividerBright
    radius: Theme.radiusModal
    visible: open

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: (i18n.strings["queue"] || "Play Queue") + " (" + vlcEngine.queue.length + ")"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                Layout.fillWidth: true
            }

            IconButton {
                iconName: "shuffle"
                iconSize: 14
                implicitWidth: 28; implicitHeight: 28
                active: vlcEngine.shuffle
                tooltipText: i18n.strings["shuffle"] || "Shuffle"
                onClicked: vlcEngine.toggleShuffle()
            }
            IconButton {
                iconName: "repeat"
                iconSize: 14
                implicitWidth: 28; implicitHeight: 28
                active: vlcEngine.repeatMode > 0
                tooltipText: vlcEngine.repeatMode === 2 ? (i18n.strings["repeat_one"] || "Repeat One") : (vlcEngine.repeatMode === 1 ? (i18n.strings["repeat_all"] || "Repeat All") : (i18n.strings["repeat_off"] || "Repeat Off"))
                onClicked: vlcEngine.cycleRepeatMode()
            }
            IconButton {
                iconName: "close"
                iconSize: 14
                implicitWidth: 28; implicitHeight: 28
                onClicked: drawer.closeRequested()
            }
        }

        // Action pills
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 28; radius: 7
                color: saveMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                border.width: 1; border.color: Theme.divider
                Text {
                    anchors.centerIn: parent
                    text: i18n.strings["save_as_playlist"] || "Save as Playlist"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                }
                MouseArea { id: saveMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: drawer.saveAsPlaylistClicked() }
            }

            Rectangle {
                implicitWidth: expLbl.implicitWidth + 18
                height: 28; radius: 7
                color: expMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                border.width: 1; border.color: Theme.divider
                Text {
                    id: expLbl
                    anchors.centerIn: parent
                    text: i18n.strings["export_playlist"] || "Export"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                }
                MouseArea {
                    id: expMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var paths = vlcEngine.queue.map(function(q) { return q.path })
                        if (paths.length > 0) {
                            var target = dialogHelper.pickSavePlaylistFile("vlc-queue.m3u8")
                            if (target) libraryMgr.exportPathsList(paths, target, "VLC Queue")
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: clrLbl.implicitWidth + 20
                height: 28; radius: 7
                color: clrMa.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2) : Theme.bgCard
                border.width: 1; border.color: Theme.divider
                Text {
                    id: clrLbl
                    anchors.centerIn: parent
                    text: i18n.strings["clear_queue"] || "Clear"
                    color: clrMa.containsMouse ? Theme.danger : Theme.textSecondary
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                }
                MouseArea { id: clrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.clearQueue() }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

        // Queue list
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: vlcEngine.queue
            spacing: 4
            clip: true

            delegate: Rectangle {
                required property var modelData
                required property int index
                property bool isCurr: index === vlcEngine.queueIndex
                width: ListView.view.width
                height: 46
                radius: 8
                color: isCurr ? Theme.accentSoft : (qMa.containsMouse ? Theme.bgCardHover : Theme.bgCard)
                border.width: isCurr ? 1 : 0
                border.color: Theme.accentBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 8

                    VectorIcon {
                        width: 14; height: 14
                        name: isCurr ? (vlcEngine.isPlaying ? "play" : "pause") : (modelData.media_type === "audio" ? "music" : "video")
                        color: isCurr ? Theme.accent : Theme.textSecondary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: modelData.title
                            color: isCurr ? Theme.accent : Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: isCurr ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.path
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            elide: Text.ElideMiddle
                        }
                    }

                    // Move Up / Down / Remove
                    Row {
                        spacing: 2
                        Rectangle {
                            width: 22; height: 22; radius: 5; color: "transparent"
                            Text { anchors.centerIn: parent; text: "↑"; color: Theme.textMuted; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (index > 0) vlcEngine.moveQueueItem(index, index - 1) }
                        }
                        Rectangle {
                            width: 22; height: 22; radius: 5; color: "transparent"
                            Text { anchors.centerIn: parent; text: "↓"; color: Theme.textMuted; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (index < vlcEngine.queue.length - 1) vlcEngine.moveQueueItem(index, index + 1) }
                        }
                        IconButton {
                            iconName: "close"
                            iconSize: 12
                            implicitWidth: 22; implicitHeight: 22
                            onClicked: vlcEngine.removeQueueIndex(index)
                        }
                    }
                }

                MouseArea {
                    id: qMa
                    anchors.fill: parent
                    anchors.rightMargin: 76
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: vlcEngine.playQueueIndex(index)
                }
            }
        }
    }
}
