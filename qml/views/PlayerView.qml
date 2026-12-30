import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VLCPlayer 1.0
import ".."
import "../components"

Item {
    id: playerView
    property bool uiHidden: false
    property bool hudVisible: true
    property bool isFullscreen: false
    property bool queueOpen: false
    property bool eqOpen: false
    property bool speedOpen: false
    property bool chaptersOpen: false
    property bool sleepOpen: false
    property var currentBookmarks: []

    signal openFileClicked()
    signal openNetworkClicked()
    signal openDiscClicked()
    signal openCaptureClicked()
    signal openLibraryClicked()
    signal openSubtitlesClicked()
    signal toggleEqualizerClicked()
    signal openVideoEffectsClicked()
    signal openJumpTimeClicked()
    signal openConvertStreamClicked(int initialTab)
    signal openMediaInfoClicked()
    signal openLogsClicked()
    signal toggleQueueClicked()
    signal openCustomizeClicked()
    signal openMiniPlayerClicked()
    signal openShortcutsClicked()
    signal openSettingsClicked()
    signal toggleFullscreenClicked()

    function refreshBookmarks() {
        currentBookmarks = vlcEngine.currentPath ? libraryMgr.getBookmarks(vlcEngine.currentPath) : []
    }

    Connections {
        target: vlcEngine
        function onMediaChanged() { playerView.refreshBookmarks() }
        function onOsdMessage(msg) {
            osdLabel.text = msg
            osdToast.opacity = 1.0
            osdTimer.restart()
        }
    }
    Connections {
        target: libraryMgr
        function onBookmarksChanged() { playerView.refreshBookmarks() }
    }

    // Auto-hide HUD timer when playing video
    Timer {
        id: hudHideTimer
        interval: Math.max(1500, (settingsMgr.values["autohide_seconds"] || 3) * 1000)
        onTriggered: {
            if (vlcEngine.isPlaying && !vlcEngine.isAudioOnly && !queueOpen && !eqOpen && !speedOpen && !chaptersOpen && !sleepOpen && !contextMenu.opened) {
                playerView.hudVisible = false
            }
        }
    }

    function wakeHud() {
        if (!uiHidden) {
            hudVisible = true
            hudHideTimer.restart()
        }
    }

    // Background canvas (#1B1B1B / cinema black when playing video)
    Rectangle {
        anchors.fill: parent
        color: Theme.bgMain
    }

    // --- Real libVLC GPU Scene Graph Video Surface ---
    VlcVideoSurface {
        id: videoSurface
        anchors.fill: parent
        visible: vlcEngine.hasMedia && !vlcEngine.isAudioOnly
        aspectRatio: vlcEngine.aspectRatio
    }

    // --- Music Mode (Figma: Player - Music ×2 with spinning vinyl disc & animated spectrum) ---
    Item {
        id: musicCanvas
        anchors.fill: parent
        visible: vlcEngine.hasMedia && vlcEngine.isAudioOnly

        // Ambient radial glow using accent color
        Rectangle {
            anchors.centerIn: parent
            width: 520; height: 520; radius: 260
            color: Theme.accent
            opacity: Theme.isDark ? 0.14 : 0.10
        }

        ColumnLayout {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -26
            spacing: 22

            // Spinning Vinyl / Album Disc
            Item {
                Layout.alignment: Qt.AlignHCenter
                width: 268
                height: 268

                Rectangle {
                    id: vinylDisc
                    anchors.fill: parent
                    radius: width / 2
                    color: Theme.isDark ? "#121215" : "#222228"
                    border.width: 4
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                    // Vinyl grooves
                    Repeater {
                        model: [232, 200, 168]
                        delegate: Rectangle {
                            required property int modelData
                            anchors.centerIn: parent
                            width: modelData; height: modelData; radius: modelData / 2
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.06)
                        }
                    }

                    // Center album art or VLC Cone
                    Rectangle {
                        anchors.centerIn: parent
                        width: 132; height: 132; radius: 66
                        color: Theme.accentSoft
                        border.width: 2
                        border.color: Theme.accent
                        clip: true

                        Image {
                            anchors.fill: parent
                            visible: vlcEngine.currentCoverUrl.length > 0
                            source: vlcEngine.currentCoverUrl
                            fillMode: Image.PreserveAspectCrop
                        }

                        Image {
                            anchors.centerIn: parent
                            visible: vlcEngine.currentCoverUrl.length === 0
                            source: "../../assets/icons/vlc_cone.svg"
                            width: 64; height: 64
                            sourceSize.width: 64; sourceSize.height: 64
                        }
                    }

                    // Spindle hole
                    Rectangle {
                        anchors.centerIn: parent
                        width: 18; height: 18; radius: 9
                        color: Theme.bgMain
                        border.width: 2; border.color: Theme.dividerBright
                    }

                    RotationAnimation on rotation {
                        from: 0; to: 360
                        duration: 14000
                        loops: Animation.Infinite
                        running: musicCanvas.visible && vlcEngine.isPlaying && (settingsMgr.values["extensions"] ? settingsMgr.values["extensions"]["visualizer"] !== false : true)
                    }
                }
            }

            // Track Metadata
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: vlcEngine.currentTitle || "Audio Track"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    Layout.maximumWidth: 560
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: [vlcEngine.currentArtist, vlcEngine.currentAlbum].filter(Boolean).join(" • ") || "VLC Audio Engine"
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }
            }

            // Live Audio Spectrum Bars
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 5
                height: 36
                Repeater {
                    model: 16
                    delegate: Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 5
                        radius: 2.5
                        property real weight: 0.4 + 0.6 * Math.abs(Math.sin((index + 1) * 0.7))
                        height: vlcEngine.isPlaying
                            ? Math.max(6, 36 * Math.min(1.0, ((index % 2 === 0 ? vlcEngine.audioLevelLeft : vlcEngine.audioLevelRight) * weight * 1.15)))
                            : 6
                        color: index > 11 ? Theme.warning : Theme.accent
                        Behavior on height { NumberAnimation { duration: 75 } }
                    }
                }
            }
        }
    }

    // --- Empty Player Drop-Zone State ---
    Item {
        anchors.fill: parent
        visible: !vlcEngine.hasMedia

        ColumnLayout {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -20
            spacing: 16

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 96; height: 96; radius: 24
                color: Theme.accentSoft
                border.width: 1; border.color: Theme.accentBorder

                Image {
                    anchors.centerIn: parent
                    source: "../../assets/icons/vlc_cone.svg"
                    width: 54; height: 54
                    sourceSize.width: 54; sourceSize.height: 54
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: i18n.strings["no_media_title"] || "Drop any video or audio file here"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: i18n.strings["no_media_subtitle"] || "Supports MKV, MP4, AVI, WebM, FLAC, MP3 & embedded subtitles via libVLC"
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
                Layout.maximumWidth: 520
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                spacing: 10

                // Primary CTA
                Rectangle {
                    implicitHeight: 38
                    implicitWidth: browseRow.implicitWidth + 28
                    radius: Theme.radiusPill
                    color: bMa.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                    Row {
                        id: browseRow
                        anchors.centerIn: parent
                        spacing: 8
                        VectorIcon { width: 15; height: 15; name: "folder"; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: i18n.strings["browse_files"] || "Browse Files"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                    }
                    MouseArea { id: bMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: playerView.openFileClicked() }
                }

                // Secondary CTA: Open Network
                Rectangle {
                    implicitHeight: 38
                    implicitWidth: netRow.implicitWidth + 24
                    radius: Theme.radiusPill
                    color: nMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                    border.width: 1; border.color: Theme.dividerBright
                    Row {
                        id: netRow
                        anchors.centerIn: parent
                        spacing: 8
                        VectorIcon { width: 15; height: 15; name: "network"; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: i18n.strings["open_network"] || "Open Network Stream"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                    MouseArea { id: nMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: playerView.openNetworkClicked() }
                }

                // Secondary CTA: Open Library
                Rectangle {
                    implicitHeight: 38
                    implicitWidth: libRow.implicitWidth + 24
                    radius: Theme.radiusPill
                    color: lMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                    border.width: 1; border.color: Theme.dividerBright
                    Row {
                        id: libRow
                        anchors.centerIn: parent
                        spacing: 8
                        VectorIcon { width: 15; height: 15; name: "video"; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: i18n.strings["browse_library"] || "Open Library"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                    MouseArea { id: lMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: playerView.openLibraryClicked() }
                }
            }
        }
    }

    // --- Video Canvas Mouse Interactions (Click play/pause, Double-click fullscreen, 360° drag, Wheel volume/seek, Right-click menu) ---
    MouseArea {
        id: canvasMa
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        property real lastX: 0
        property real lastY: 0
        property bool dragged360: false
        onPressed: (mouse) => {
            lastX = mouse.x; lastY = mouse.y; dragged360 = false
        }
        onPositionChanged: (mouse) => {
            playerView.wakeHud()
            if (pressed && vlcEngine.is360Video && (mouse.buttons & Qt.LeftButton)) {
                var dx = mouse.x - lastX
                var dy = mouse.y - lastY
                if (Math.abs(dx) > 2 || Math.abs(dy) > 2) {
                    dragged360 = true
                    vlcEngine.updateViewpoint360(-dx * 0.25, -dy * 0.25, 0)
                    lastX = mouse.x; lastY = mouse.y
                }
            }
        }
        onClicked: (mouse) => {
            if (dragged360) { dragged360 = false; return }
            playerView.speedOpen = false
            playerView.chaptersOpen = false
            playerView.sleepOpen = false
            if (mouse.button === Qt.RightButton) {
                contextMenu.x = Math.min(playerView.width - contextMenu.width - 10, mouse.x)
                contextMenu.y = Math.min(playerView.height - contextMenu.height - 10, mouse.y)
                contextMenu.open()
            } else if (vlcEngine.hasMedia) {
                vlcEngine.togglePlayPause()
            }
        }
        onDoubleClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton && settingsMgr.values["double_click_fullscreen"] !== false) {
                playerView.toggleFullscreenClicked()
            }
        }
        onWheel: (wheel) => {
            var delta = wheel.angleDelta.y > 0 ? 1 : -1
            if ((settingsMgr.values["mouse_wheel_action"] || "volume") === "seek") {
                vlcEngine.skipSeconds(delta * (settingsMgr.values["seek_step_seconds"] || 10))
            } else {
                vlcEngine.setVolume(vlcEngine.volume + delta * 5)
            }
            playerView.wakeHud()
        }
    }

    // --- Floating Popups above Bottom HUD: Speed (0.25x .. 3.0x), Chapters & Bookmarks, Sleep Timer ---
    // 1) Playback Speed Popup
    Rectangle {
        visible: playerView.speedOpen && !playerView.uiHidden
        anchors.right: bottomHud.right
        anchors.bottom: bottomHud.top
        anchors.bottomMargin: 10
        width: 240
        height: speedCol.implicitHeight + 24
        radius: 12
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        z: 30

        ColumnLayout {
            id: speedCol
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Text { text: i18n.strings["speed"] || "Playback Speed"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
                Text { text: vlcEngine.playbackRate.toFixed(2) + "x"; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold }
            }

            StyledSlider {
                Layout.fillWidth: true
                from: 0.25; to: 4.0
                value: vlcEngine.playbackRate
                onMoved: (v) => vlcEngine.setPlaybackRate(Math.round(v * 20) / 20)
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: 6
                rowSpacing: 6
                Repeater {
                    model: [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 4.0]
                    delegate: Rectangle {
                        required property real modelData
                        Layout.fillWidth: true
                        height: 26
                        radius: 6
                        property bool sel: Math.abs(vlcEngine.playbackRate - modelData) < 0.03
                        color: sel ? Theme.accent : Theme.bgCard
                        Text {
                            anchors.centerIn: parent
                            text: modelData + "x"
                            color: sel ? "#FFFFFF" : Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setPlaybackRate(modelData) }
                    }
                }
            }
        }
    }

    // 2) Chapters & Bookmarks Popup
    Rectangle {
        visible: playerView.chaptersOpen && !playerView.uiHidden
        anchors.right: bottomHud.right
        anchors.bottom: bottomHud.top
        anchors.bottomMargin: 10
        width: 310
        height: 320
        radius: 12
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        z: 30

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text { text: (i18n.strings["chapters"] || "Chapters") + " & " + (i18n.strings["bookmarks"] || "Bookmarks"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 26; implicitWidth: addBmLbl.implicitWidth + 14; radius: 6; color: Theme.accent
                    Text { id: addBmLbl; anchors.centerIn: parent; text: "+ " + (i18n.strings["bookmarks"] || "Bookmark"); color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (vlcEngine.currentPath) {
                                libraryMgr.addBookmark(vlcEngine.currentPath, vlcEngine.positionMs, "")
                                vlcEngine.osdMessage((i18n.strings["osd_bookmark_added"] || "Bookmark added at") + " " + vlcEngine.positionText)
                            }
                        }
                    }
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: chBmCol.implicitHeight
                clip: true

                ColumnLayout {
                    id: chBmCol
                    width: parent.width
                    spacing: 6

                    Text { visible: vlcEngine.titles.length > 1; text: i18n.strings["titles"] || "Titles"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                    Repeater {
                        model: vlcEngine.titles.length > 1 ? vlcEngine.titles : []
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true; height: 30; radius: 7
                            color: modelData.active ? Theme.accentSoft : Theme.bgCard
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                Text { text: modelData.name; color: modelData.active ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                                Text { text: modelData.duration_str; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setTitle(modelData.index) }
                        }
                    }

                    Text { text: i18n.strings["chapters"] || "Chapters"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                    Text { visible: vlcEngine.chapters.length === 0; text: i18n.strings["no_chapters"] || "No chapters"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    Repeater {
                        model: vlcEngine.chapters
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true; height: 30; radius: 7
                            color: modelData.active ? Theme.accentSoft : Theme.bgCard
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                Text { text: modelData.name; color: modelData.active ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                                Text { text: modelData.time_str; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setChapter(modelData.index) }
                        }
                    }

                    Text { Layout.topMargin: 6; text: i18n.strings["bookmarks"] || "Bookmarks"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                    Text { visible: playerView.currentBookmarks.length === 0; text: i18n.strings["no_bookmarks"] || "No bookmarks"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    Repeater {
                        model: playerView.currentBookmarks
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true; height: 32; radius: 7
                            color: Theme.bgCard
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 6
                                Text { text: modelData.label; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: modelData.time_str; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                                IconButton { iconName: "trash"; iconSize: 13; implicitWidth: 24; implicitHeight: 24; onClicked: libraryMgr.removeBookmark(modelData.id) }
                            }
                            MouseArea {
                                anchors.fill: parent; anchors.rightMargin: 30; cursorShape: Qt.PointingHandCursor
                                onClicked: vlcEngine.seekMs(modelData.position_ms)
                            }
                        }
                    }
                }
            }
        }
    }

    // 3) Sleep Timer Popup
    Rectangle {
        visible: playerView.sleepOpen && !playerView.uiHidden
        anchors.right: bottomHud.right
        anchors.bottom: bottomHud.top
        anchors.bottomMargin: 10
        width: 230
        height: sleepCol.implicitHeight + 22
        radius: 12
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        z: 30

        ColumnLayout {
            id: sleepCol
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6

            Text { text: i18n.strings["sleep_timer"] || "Sleep Timer"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }

            Repeater {
                model: [
                    { label: i18n.strings["sleep_off"] || "Off", mins: 0 },
                    { label: "15 " + (i18n.strings["sleep_min"] || "min"), mins: 15 },
                    { label: "30 " + (i18n.strings["sleep_min"] || "min"), mins: 30 },
                    { label: "45 " + (i18n.strings["sleep_min"] || "min"), mins: 45 },
                    { label: "60 " + (i18n.strings["sleep_min"] || "min"), mins: 60 },
                    { label: i18n.strings["sleep_end_track"] || "End of media", mins: -1 }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true; height: 30; radius: 7
                    color: sRowMa.containsMouse ? Theme.accentSoft : Theme.bgCard
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 10
                        text: modelData.label
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily; font.pixelSize: 12
                    }
                    MouseArea {
                        id: sRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.mins === -1) vlcEngine.setSleepEndOfTrack()
                            else vlcEngine.setSleepTimerMinutes(modelData.mins)
                            playerView.sleepOpen = false
                        }
                    }
                }
            }
        }
    }

    // --- OSD Toast Notification ---
    Rectangle {
        id: osdToast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 68
        radius: Theme.radiusPill
        color: Theme.hudBg
        border.width: 1; border.color: Theme.hudBorder
        implicitHeight: 34
        implicitWidth: osdLabel.implicitWidth + 28
        opacity: 0.0
        visible: opacity > 0.01
        z: 50
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Text {
            id: osdLabel
            anchors.centerIn: parent
            color: Theme.hudFg
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
        }

        Timer {
            id: osdTimer
            interval: 2000
            onTriggered: osdToast.opacity = 0.0
        }
    }

    // --- Floating "Show UI" Restore Pill when Hide UI mode is active ---
    Rectangle {
        visible: playerView.uiHidden
        anchors.top: parent.top
        anchors.topMargin: 14
        anchors.horizontalCenter: parent.horizontalCenter
        radius: Theme.radiusPill
        color: Theme.hudBg
        border.width: 1; border.color: Theme.hudBorder
        implicitHeight: 32
        implicitWidth: showUiLbl.implicitWidth + 24
        opacity: showUiMa.containsMouse ? 1.0 : 0.25
        Behavior on opacity { NumberAnimation { duration: 160 } }
        z: 60

        Text {
            id: showUiLbl
            anchors.centerIn: parent
            text: (i18n.strings["show_ui"] || "Show Interface") + " (H)"
            color: Theme.hudFg
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
        }
        MouseArea {
            id: showUiMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: playerView.uiHidden = false
        }
    }

    // --- Bottom Floating Translucent Player Controls ---
    PlayerControls {
        id: bottomHud
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 20
        isFullscreen: playerView.isFullscreen
        queueOpen: playerView.queueOpen
        eqOpen: playerView.eqOpen
        speedOpen: playerView.speedOpen
        chaptersOpen: playerView.chaptersOpen
        sleepOpen: playerView.sleepOpen
        currentBookmarks: playerView.currentBookmarks

        visible: !playerView.uiHidden
        opacity: playerView.hudVisible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 200 } }

        onToggleFullscreen: playerView.toggleFullscreenClicked()
        onToggleQueue: playerView.toggleQueueClicked()
        onOpenSubtitlesModal: playerView.openSubtitlesClicked()
        onToggleEqualizer: playerView.toggleEqualizerClicked()
        onToggleSpeedPopup: {
            playerView.chaptersOpen = false; playerView.sleepOpen = false
            playerView.speedOpen = !playerView.speedOpen
        }
        onToggleChaptersPopup: {
            playerView.speedOpen = false; playerView.sleepOpen = false
            playerView.chaptersOpen = !playerView.chaptersOpen
        }
        onToggleSleepPopup: {
            playerView.speedOpen = false; playerView.chaptersOpen = false
            playerView.sleepOpen = !playerView.sleepOpen
        }
        onOpenMiniPlayer: playerView.openMiniPlayerClicked()
        onOpenSettings: playerView.openSettingsClicked()
        onOpenVideoEffects: playerView.openVideoEffectsClicked()
        onOpenMediaInfo: playerView.openMediaInfoClicked()
        onOpenCast: playerView.openConvertStreamClicked(2)
        onAddBookmarkClicked: {
            if (vlcEngine.currentPath) {
                libraryMgr.addBookmark(vlcEngine.currentPath, vlcEngine.positionMs, "")
                vlcEngine.osdMessage((i18n.strings["osd_bookmark_added"] || "Bookmark added at") + " " + vlcEngine.positionText)
            }
        }
    }

    // --- Right-Click Context Menu ---
    ContextMenu {
        id: contextMenu
        onOpenFileClicked: playerView.openFileClicked()
        onOpenNetworkClicked: playerView.openNetworkClicked()
        onOpenDiscClicked: playerView.openDiscClicked()
        onOpenCaptureClicked: playerView.openCaptureClicked()
        onOpenSubtitlesClicked: playerView.openSubtitlesClicked()
        onToggleEqualizerClicked: playerView.toggleEqualizerClicked()
        onOpenVideoEffectsClicked: playerView.openVideoEffectsClicked()
        onOpenJumpTimeClicked: playerView.openJumpTimeClicked()
        onOpenConvertStreamClicked: playerView.openConvertStreamClicked(0)
        onOpenMediaInfoClicked: playerView.openMediaInfoClicked()
        onOpenLogsClicked: playerView.openLogsClicked()
        onOpenCustomizeClicked: playerView.openCustomizeClicked()
        onToggleHideUiClicked: playerView.uiHidden = !playerView.uiHidden
        onOpenMiniPlayerClicked: playerView.openMiniPlayerClicked()
        onOpenShortcutsClicked: playerView.openShortcutsClicked()
        onOpenSettingsClicked: playerView.openSettingsClicked()
        onAddBookmarkClicked: {
            if (vlcEngine.currentPath) {
                libraryMgr.addBookmark(vlcEngine.currentPath, vlcEngine.positionMs, "")
                vlcEngine.osdMessage((i18n.strings["osd_bookmark_added"] || "Bookmark added at") + " " + vlcEngine.positionText)
            }
        }
    }
}
