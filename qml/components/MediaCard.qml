import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

Rectangle {
    id: card
    property var itemData: ({})
    property bool squareThumb: false

    signal playClicked(string path)
    signal queueClicked(string path)

    implicitWidth: squareThumb ? 185 : 230
    implicitHeight: squareThumb ? 236 : 196
    radius: Theme.radiusCard
    color: cardMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
    border.width: 1
    border.color: cardMa.containsMouse ? Theme.accentBorder : Theme.divider
    Behavior on color { ColorAnimation { duration: 120 } }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 8

        // Thumbnail container
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: card.squareThumb ? 160 : 122
            radius: 8
            color: Theme.isDark ? "#151518" : "#E2E2E8"
            clip: true

            Image {
                anchors.fill: parent
                visible: (itemData.thumb_url || "").length > 0
                source: itemData.thumb_url || ""
                fillMode: Image.PreserveAspectCrop
            }

            // Placeholder icon when no thumb yet
            VectorIcon {
                anchors.centerIn: parent
                visible: (itemData.thumb_url || "").length === 0
                width: 34; height: 34
                name: itemData.media_type === "audio" ? "music" : "video"
                color: Theme.textMuted
            }

            // Hover dim + Play circle
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.42)
                opacity: cardMa.containsMouse ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 130 } }

                Rectangle {
                    anchors.centerIn: parent
                    width: 42; height: 42; radius: 21
                    color: Theme.accent
                    VectorIcon { anchors.centerIn: parent; width: 16; height: 16; name: "play"; color: "#FFFFFF" }
                }

                // Quick add-to-queue button
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 6
                    width: 26; height: 26; radius: 13
                    color: Qt.rgba(0, 0, 0, 0.65)
                    VectorIcon { anchors.centerIn: parent; width: 13; height: 13; name: "plus"; color: "#FFFFFF" }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (m) => {
                            m.accepted = true
                            card.queueClicked(itemData.path || "")
                        }
                    }
                }
            }

            // Duration pill badge
            Rectangle {
                visible: (itemData.duration_str || "") !== "" && itemData.duration_str !== "00:00"
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.margins: 6
                radius: 5
                color: Qt.rgba(0, 0, 0, 0.72)
                implicitHeight: 19
                implicitWidth: durTxt.implicitWidth + 10
                Text {
                    id: durTxt
                    anchors.centerIn: parent
                    text: itemData.duration_str || ""
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
            }

            // Resume progress bar at bottom of thumbnail
            Rectangle {
                visible: (itemData.progress || 0) > 0.01
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 3
                color: Qt.rgba(1, 1, 1, 0.25)
                Rectangle {
                    width: parent.width * Math.min(1.0, itemData.progress || 0)
                    height: parent.height
                    color: Theme.accent
                }
            }
        }

        // Title & Subtitle
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: itemData.title || ""
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: itemData.artist ? itemData.artist : (itemData.resume_pos_ms > 3000 ? ((i18n.strings["resume_prompt"] || "Resume") + " " + itemData.resume_str) : (itemData.media_type === "audio" ? (itemData.album || "Audio") : "Video"))
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: cardMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        z: -1
        onClicked: card.playClicked(itemData.path || "")
    }
}
