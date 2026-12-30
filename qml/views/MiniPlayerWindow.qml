import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VLCPlayer 1.0
import ".."
import "../components"

Window {
    id: miniWin
    width: 380
    height: 230
    minimumWidth: 300
    minimumHeight: 180
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    signal restoreMainRequested()

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: "#0F0F11"
        border.width: 1
        border.color: Theme.dividerBright
        clip: true

        // Shared live libVLC video surface
        VlcVideoSurface {
            anchors.fill: parent
            visible: vlcEngine.hasMedia && !vlcEngine.isAudioOnly
            aspectRatio: vlcEngine.aspectRatio
        }

        // Audio-only mini artwork
        Rectangle {
            anchors.fill: parent
            visible: !vlcEngine.hasMedia || vlcEngine.isAudioOnly
            color: Theme.bgMain
            Image {
                anchors.centerIn: parent
                source: vlcEngine.currentCoverUrl.length > 0 ? vlcEngine.currentCoverUrl : "../../assets/icons/vlc_cone.svg"
                width: 96; height: 96
                fillMode: Image.PreserveAspectFit
            }
        }

        // Hover overlay
        MouseArea {
            id: miniHover
            anchors.fill: parent
            hoverEnabled: true
            onPressed: miniWin.startSystemMove()
            onDoubleClicked: miniWin.restoreMainRequested()
        }

        // Top mini bar
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 36
            color: Qt.rgba(0, 0, 0, 0.58)
            opacity: miniHover.containsMouse ? 1.0 : 0.72
            Behavior on opacity { NumberAnimation { duration: 150 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                spacing: 6

                Image { source: "../../assets/icons/vlc_cone.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16 }
                Text {
                    Layout.fillWidth: true
                    text: vlcEngine.currentTitle || "VLC Mini Player"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                IconButton {
                    iconName: "fullscreen"
                    iconSize: 13; implicitWidth: 26; implicitHeight: 26
                    iconColor: "#FFFFFF"
                    onClicked: miniWin.restoreMainRequested()
                }
                IconButton {
                    iconName: "close"
                    iconSize: 13; implicitWidth: 26; implicitHeight: 26
                    iconColor: "#FFFFFF"
                    dangerHover: true
                    onClicked: miniWin.restoreMainRequested()
                }
            }
        }

        // Bottom compact controls
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 54
            color: Qt.rgba(0, 0, 0, 0.68)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 4

                // Thin accent seekbar
                Rectangle {
                    Layout.fillWidth: true
                    height: 3; radius: 1.5
                    color: Qt.rgba(1, 1, 1, 0.22)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, vlcEngine.progress))
                        height: parent.height; radius: 1.5
                        color: Theme.accent
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (m) => vlcEngine.seekRatio(m.x / Math.max(1, width))
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: vlcEngine.positionText
                        color: "#D0D0D8"
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                    Item { Layout.fillWidth: true }
                    IconButton { iconName: "prev"; iconSize: 14; implicitWidth: 28; implicitHeight: 28; iconColor: "#FFFFFF"; onClicked: vlcEngine.previousTrack() }
                    IconButton {
                        iconName: vlcEngine.isPlaying ? "pause" : "play"
                        circular: true; accentFill: true
                        iconSize: 14; implicitWidth: 32; implicitHeight: 32
                        onClicked: vlcEngine.togglePlayPause()
                    }
                    IconButton { iconName: "next"; iconSize: 14; implicitWidth: 28; implicitHeight: 28; iconColor: "#FFFFFF"; onClicked: vlcEngine.nextTrack() }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: vlcEngine.durationText
                        color: "#D0D0D8"
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }
            }
        }
    }
}
