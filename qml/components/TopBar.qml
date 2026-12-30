import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

Rectangle {
    id: topBar
    property string activeTab: "player"  // player | home | videos | music | network | playlists | recents
    property bool floatingOverVideo: activeTab === "player"
    property var mainWindow

    signal tabSelected(string tab)
    signal openFileClicked()
    signal openFolderClicked()
    signal openDiscClicked()
    signal openCaptureClicked()
    signal openNetworkClicked()
    signal openRecentSelected(string path)
    signal openProfilesClicked()
    signal openMiniPlayerClicked()
    signal openSettingsClicked()

    height: 44
    color: floatingOverVideo ? Theme.hudBg : Theme.bgSidebar
    border.width: floatingOverVideo ? 0 : 1
    border.color: Theme.divider

    // Bottom subtle divider when floating
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: topBar.floatingOverVideo ? Theme.hudBorder : Theme.divider
    }

    // Window drag area
    MouseArea {
        anchors.fill: parent
        onPressed: {
            if (mainWindow && mainWindow.startSystemMove) {
                mainWindow.startSystemMove()
            }
        }
        onDoubleClicked: {
            if (!mainWindow) return
            if (mainWindow.visibility === Window.Maximized) mainWindow.showNormal()
            else mainWindow.showMaximized()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 10
        spacing: 10

        // Brand: Orange VLC Cone + Title
        RowLayout {
            spacing: 9
            Layout.alignment: Qt.AlignVCenter

            Image {
                source: "../../assets/icons/vlc_cone.svg"
                sourceSize.width: 24
                sourceSize.height: 24
                width: 22
                height: 22
                smooth: true
            }

            Text {
                text: i18n.strings["app_name"] || "VLC Media Player"
                color: topBar.floatingOverVideo ? Theme.hudFg : Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            // Now playing compact pill when browsing Library
            Rectangle {
                visible: vlcEngine.hasMedia && topBar.activeTab !== "player"
                radius: Theme.radiusPill
                color: Theme.accentSoft
                border.width: 1
                border.color: Theme.accentBorder
                implicitHeight: 26
                implicitWidth: Math.min(200, nowRow.implicitWidth + 16)

                RowLayout {
                    id: nowRow
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: vlcEngine.isPlaying ? Theme.accent : Theme.textMuted
                    }
                    Text {
                        text: vlcEngine.currentTitle
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.maximumWidth: 165
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: topBar.tabSelected("player")
                }
            }
        }

        Item { Layout.fillWidth: true }

        // Center Pill (Figma Player: single centered "Videos" pill)
        Rectangle {
            visible: topBar.floatingOverVideo
            radius: Theme.radiusPill
            color: Theme.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.06)
            border.width: 1
            border.color: topBar.floatingOverVideo ? Theme.hudBorder : Theme.divider
            implicitHeight: 34
            implicitWidth: navRow.implicitWidth + 8
            Layout.alignment: Qt.AlignVCenter

            Row {
                id: navRow
                anchors.centerIn: parent
                spacing: 2

                Repeater {
                    model: [ { id: "videos", key: "nav_videos", icon: "video" } ]

                    delegate: Rectangle {
                        required property var modelData
                        property bool isActive: false
                        height: 26
                        width: tabContent.implicitWidth + 20
                        radius: Theme.radiusPill
                        color: isActive ? Theme.accent : (tabMa.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            id: tabContent
                            anchors.centerIn: parent
                            spacing: 5
                            VectorIcon {
                                width: 13; height: 13
                                anchors.verticalCenter: parent.verticalCenter
                                name: modelData.icon
                                color: isActive ? Theme.textOnAccent : (topBar.floatingOverVideo ? Theme.hudFg : Theme.textSecondary)
                            }
                            Text {
                                text: i18n.strings[modelData.key] || modelData.id
                                color: isActive ? Theme.textOnAccent : (topBar.floatingOverVideo ? Theme.hudFg : Theme.textSecondary)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: isActive ? Font.DemiBold : Font.Medium
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: tabMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: topBar.tabSelected(modelData.id)
                        }
                    }
                }
            }
        }

        Item { Layout.fillWidth: true }

        // Right quick actions + Window buttons
        RowLayout {
            spacing: 4
            Layout.alignment: Qt.AlignVCenter

            IconButton {
                id: openMenuBtn
                visible: !topBar.floatingOverVideo
                iconName: "folder"
                iconSize: 15
                implicitWidth: 30; implicitHeight: 30
                tooltipText: i18n.strings["open_file"] || "Open Media"
                onClicked: openMediaPopup.open()

                Popup {
                    id: openMediaPopup
                    y: parent.height + 6
                    width: 240
                    padding: 6
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    background: Rectangle { radius: 12; color: Theme.bgModal; border.width: 1; border.color: Theme.dividerBright }

                    contentItem: ColumnLayout {
                        spacing: 2
                        Repeater {
                            model: [
                                { id: "file",    icon: "folder",   key: "open_file" },
                                { id: "folder",  icon: "folder",   key: "open_folder" },
                                { id: "disc",    icon: "video",    key: "open_disc" },
                                { id: "network", icon: "network",  key: "open_network" },
                                { id: "capture", icon: "snapshot", key: "open_capture" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 30; radius: 7
                                color: omMa.containsMouse ? Theme.accentSoft : "transparent"
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                    VectorIcon { width: 14; height: 14; name: modelData.icon; color: omMa.containsMouse ? Theme.accent : Theme.textSecondary }
                                    Text { Layout.fillWidth: true; text: i18n.strings[modelData.key] || modelData.id; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                                }
                                MouseArea {
                                    id: omMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        openMediaPopup.close()
                                        if (modelData.id === "file") topBar.openFileClicked()
                                        else if (modelData.id === "folder") topBar.openFolderClicked()
                                        else if (modelData.id === "disc") topBar.openDiscClicked()
                                        else if (modelData.id === "network") topBar.openNetworkClicked()
                                        else if (modelData.id === "capture") topBar.openCaptureClicked()
                                    }
                                }
                            }
                        }

                        Rectangle { visible: libraryMgr.recents.length > 0; Layout.fillWidth: true; height: 1; color: Theme.divider }
                        Text { visible: libraryMgr.recents.length > 0; text: i18n.strings["recent_media"] || "Open Recent"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Bold; Layout.leftMargin: 8; Layout.topMargin: 2 }

                        Repeater {
                            model: libraryMgr.recents.slice(0, 10)
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 28; radius: 6
                                color: recMa.containsMouse ? Theme.accentSoft : "transparent"
                                Text { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.right: parent.right; anchors.margins: 10; text: modelData.title || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideRight }
                                MouseArea {
                                    id: recMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { openMediaPopup.close(); topBar.openRecentSelected(modelData.path) }
                                }
                            }
                        }
                    }
                }
            }

            IconButton {
                visible: !topBar.floatingOverVideo
                iconName: "network"
                iconSize: 15
                implicitWidth: 30; implicitHeight: 30
                tooltipText: i18n.strings["open_network"] || "Open Network Stream"
                onClicked: topBar.openNetworkClicked()
            }

            IconButton {
                visible: !topBar.floatingOverVideo
                iconName: "mini_player"
                iconSize: 15
                implicitWidth: 30; implicitHeight: 30
                tooltipText: i18n.strings["mini_player"] || "Mini Player"
                onClicked: topBar.openMiniPlayerClicked()
            }

            // Profile avatar pill
            Rectangle {
                visible: !topBar.floatingOverVideo
                implicitHeight: 28
                implicitWidth: profRow.implicitWidth + 14
                radius: Theme.radiusPill
                color: profMa.containsMouse ? Qt.rgba(Theme.hudFg.r, Theme.hudFg.g, Theme.hudFg.b, 0.12) : "transparent"
                border.width: 1
                border.color: Theme.divider

                Row {
                    id: profRow
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        width: 16; height: 16; radius: 8
                        color: Theme.accent
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.centerIn: parent
                            text: (settingsMgr.activeProfileName || "D").charAt(0).toUpperCase()
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }
                    Text {
                        text: settingsMgr.activeProfileName || "Default"
                        color: topBar.floatingOverVideo ? Theme.hudFg : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    id: profMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: topBar.openProfilesClicked()
                }
            }

            IconButton {
                visible: !topBar.floatingOverVideo
                iconName: "settings"
                iconSize: 15
                implicitWidth: 30; implicitHeight: 30
                tooltipText: i18n.strings["settings"] || "Settings"
                onClicked: topBar.openSettingsClicked()
            }

            Rectangle {
                visible: !topBar.floatingOverVideo
                width: 1; height: 16
                color: Theme.dividerBright
                Layout.leftMargin: 4
                Layout.rightMargin: 4
            }

            // Window controls (Minimize / Maximize / Close)
            IconButton {
                iconName: "minimize"
                iconSize: 13
                implicitWidth: 30; implicitHeight: 28
                onClicked: if (mainWindow) mainWindow.showMinimized()
            }
            IconButton {
                iconName: "maximize"
                iconSize: 13
                implicitWidth: 30; implicitHeight: 28
                onClicked: {
                    if (!mainWindow) return
                    if (mainWindow.visibility === Window.Maximized || mainWindow.visibility === Window.FullScreen)
                        mainWindow.showNormal()
                    else
                        mainWindow.showMaximized()
                }
            }
            IconButton {
                iconName: "close"
                iconSize: 13
                implicitWidth: 30; implicitHeight: 28
                dangerHover: true
                onClicked: if (mainWindow) mainWindow.close()
            }
        }
    }
}
