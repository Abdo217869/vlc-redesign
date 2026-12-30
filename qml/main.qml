import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VLCPlayer 1.0
import "."
import "components"
import "components/KeyUtil.js" as KeyUtil
import "views"
import "dialogs"

ApplicationWindow {
    id: win
    width: settingsMgr.values["window_w"] > 640 ? settingsMgr.values["window_w"] : 1366
    height: settingsMgr.values["window_h"] > 480 ? settingsMgr.values["window_h"] : 820
    minimumWidth: 960
    minimumHeight: 620
    visible: true
    title: i18n.strings["app_name"] || "VLC Media Player"
    flags: Qt.Window | Qt.FramelessWindowHint | (settingsMgr.values["always_on_top"] === true ? Qt.WindowStaysOnTopHint : 0)
    color: Theme.bgMain

    onClosing: {
        if (visibility === Window.Windowed) {
            settingsMgr.set("window_x", x)
            settingsMgr.set("window_y", y)
            settingsMgr.set("window_w", width)
            settingsMgr.set("window_h", height)
        }
    }

    // Live Arabic RTL / English LTR mirroring across the entire UI
    LayoutMirroring.enabled: i18n.isRtl
    LayoutMirroring.childrenInherit: true

    property string activeTab: settingsMgr.values["startup_view"] || "player"
    property bool isFullscreen: visibility === Window.FullScreen

    // Sync singleton Theme tokens with SettingsManager
    function syncTheme() {
        Theme.isDark = settingsMgr.isDark
        Theme.accent = settingsMgr.accentColor
        Theme.glassBlur = settingsMgr.values["glass_blur"] !== false
    }

    Component.onCompleted: {
        syncTheme()
        if (settingsMgr.values["onboarding_completed"] === false) {
            onboardingModal.open = true
        }
        if (settingsMgr.values["auto_scan_startup"] !== false) {
            libraryMgr.scanFolders(settingsMgr.values["watched_folders"] || [])
        }
    }

    Connections {
        target: settingsMgr
        function onThemeChanged() { win.syncTheme() }
        function onAccentChanged() { win.syncTheme() }
        function onSettingsChanged() { win.syncTheme() }
    }

    onVisibilityChanged: {
        if (win.visibility === Window.Minimized && settingsMgr.values["pause_when_minimized"] === true) {
            vlcEngine.pause()
        }
    }

    function openFilesDialog() {
        var files = dialogHelper.pickMediaFiles()
        if (files && files.length > 0) {
            if (files.length === 1) {
                vlcEngine.openMedia(files[0])
            } else {
                vlcEngine.playList(files, 0)
            }
            win.activeTab = "player"
        }
    }

    function toggleFullscreenMode() {
        if (win.visibility === Window.FullScreen) {
            win.showNormal()
        } else {
            win.showFullScreen()
        }
    }

    function executeShortcutAction(action) {
        switch (action) {
        case "play_pause": vlcEngine.togglePlayPause(); break
        case "stop": vlcEngine.stop(); break
        case "next_frame": vlcEngine.nextFrame(); break
        case "fullscreen": win.toggleFullscreenMode(); break
        case "mute": vlcEngine.toggleMute(); break
        case "vol_up":
        case "vol_up_ctrl": vlcEngine.setVolume(vlcEngine.volume + 5); break
        case "vol_down":
        case "vol_down_ctrl": vlcEngine.setVolume(vlcEngine.volume - 5); break
        case "seek_back": vlcEngine.skipSeconds(-(settingsMgr.values["seek_step_seconds"] || 10)); break
        case "seek_forward": vlcEngine.skipSeconds(settingsMgr.values["seek_step_seconds"] || 10); break
        case "jump_short_back": vlcEngine.skipSeconds(-3); break
        case "jump_short_fwd": vlcEngine.skipSeconds(3); break
        case "jump_med_back": vlcEngine.skipSeconds(-10); break
        case "jump_med_fwd": vlcEngine.skipSeconds(10); break
        case "jump_long_back": vlcEngine.skipSeconds(-60); break
        case "jump_long_fwd": vlcEngine.skipSeconds(60); break
        case "jump_time": jumpTimeModal.open = true; break
        case "show_time": vlcEngine.showTimeOsd(); break
        case "next_track": vlcEngine.nextTrack(); break
        case "prev_track": vlcEngine.previousTrack(); break
        case "speed_up": vlcEngine.adjustPlaybackRate(0.25); break
        case "speed_down": vlcEngine.adjustPlaybackRate(-0.25); break
        case "speed_fine_up": vlcEngine.adjustPlaybackRate(0.1); break
        case "speed_fine_down": vlcEngine.adjustPlaybackRate(-0.1); break
        case "speed_reset": vlcEngine.setPlaybackRate(1.0); break
        case "subtitles_cycle": vlcEngine.cycleSubtitleTrack(1); break
        case "subtitles_prev": vlcEngine.cycleSubtitleTrack(-1); break
        case "audio_cycle": vlcEngine.cycleAudioTrack(); break
        case "aspect_cycle": vlcEngine.cycleAspectRatio(); break
        case "crop_cycle": vlcEngine.cycleCrop(); break
        case "zoom_cycle": vlcEngine.cycleZoom(); break
        case "deinterlace_cycle": vlcEngine.cycleDeinterlace(); break
        case "audio_delay_down": vlcEngine.adjustAudioDelayMs(-50); break
        case "audio_delay_up": vlcEngine.adjustAudioDelayMs(50); break
        case "sub_delay_down": vlcEngine.adjustSubtitleDelayMs(-50); break
        case "sub_delay_up": vlcEngine.adjustSubtitleDelayMs(50); break
        case "snapshot": vlcEngine.takeSnapshot(); break
        case "record": vlcEngine.toggleRecording(); break
        case "ab_loop": vlcEngine.toggleAbLoopStep(); break
        case "add_bookmark":
            if (vlcEngine.currentPath) {
                libraryMgr.addBookmark(vlcEngine.currentPath, vlcEngine.positionMs, "")
                vlcEngine.osdMessage((i18n.strings["osd_bookmark_added"] || "Bookmark added at") + " " + vlcEngine.positionText)
            }
            break
        case "open_file": win.openFilesDialog(); break
        case "open_network": openNetworkModal.open = true; break
        case "open_disc": openDiscModal.open = true; break
        case "open_capture": openCaptureModal.open = true; break
        case "media_info": mediaInfoModal.open = !mediaInfoModal.open; break
        case "messages_logs": messagesLogModal.open = !messagesLogModal.open; break
        case "settings": settingsModal.open = !settingsModal.open; break
        case "hide_ui": playerView.uiHidden = !playerView.uiHidden; break
        case "mini_player":
            miniPlayerWindow.visible = !miniPlayerWindow.visible
            if (miniPlayerWindow.visible) win.showMinimized()
            break
        case "queue_toggle": queueDrawer.open = !queueDrawer.open; break
        }
    }

    // Root container with global keyboard shortcuts & drag-and-drop
    Item {
        id: rootArea
        anchors.fill: parent
        focus: true

        Keys.onPressed: (event) => {
            // If a TextInput has focus, Esc returns focus to player; ignore other keys
            if (KeyUtil.isTextInputFocused(win.activeFocusItem)) {
                if (event.key === Qt.Key_Escape) {
                    rootArea.forceActiveFocus()
                    event.accepted = true
                }
                return
            }

            // Do not intercept typing inside modals
            if (settingsModal.open || openNetworkModal.open || newPlaylistModal.open || profilesModal.open || shortcutsModal.open || addSubtitlesModal.open || onboardingModal.open || jumpTimeModal.open || openDiscModal.open || openCaptureModal.open || videoEffectsModal.open || mediaInfoModal.open || convertStreamModal.open || messagesLogModal.open) {
                if (event.key === Qt.Key_Escape) {
                    settingsModal.open = false
                    openNetworkModal.open = false
                    newPlaylistModal.open = false
                    profilesModal.open = false
                    shortcutsModal.open = false
                    addSubtitlesModal.open = false
                    jumpTimeModal.open = false
                    openDiscModal.open = false
                    openCaptureModal.open = false
                    videoEffectsModal.open = false
                    mediaInfoModal.open = false
                    convertStreamModal.open = false
                    messagesLogModal.open = false
                    rootArea.forceActiveFocus()
                    event.accepted = true
                }
                return
            }
            if (event.key === Qt.Key_Escape && win.isFullscreen) {
                win.showNormal()
                event.accepted = true
                return
            }

            var seq = KeyUtil.eventToSequence(event)
            if (seq) {
                // Built-in media keys
                if (seq === "MediaPlay" || seq === "MediaPause") { vlcEngine.togglePlayPause(); event.accepted = true; return }
                if (seq === "MediaStop") { vlcEngine.stop(); event.accepted = true; return }
                if (seq === "MediaNext") { vlcEngine.nextTrack(); event.accepted = true; return }
                if (seq === "MediaPrevious") { vlcEngine.previousTrack(); event.accepted = true; return }
                if (seq === "VolumeUp") { vlcEngine.setVolume(vlcEngine.volume + 5); event.accepted = true; return }
                if (seq === "VolumeDown") { vlcEngine.setVolume(vlcEngine.volume - 5); event.accepted = true; return }
                if (seq === "VolumeMute") { vlcEngine.toggleMute(); event.accepted = true; return }

                var act = settingsMgr.actionForKey(seq)
                if (act) {
                    win.executeShortcutAction(act)
                    event.accepted = true
                }
            }
        }

        // Drag & Drop files or folders (media + subtitles) directly onto VLC
        DropArea {
            anchors.fill: parent
            z: 200
            onDropped: (drop) => {
                if (drop.hasUrls && drop.urls.length > 0) {
                    var list = []
                    for (var i = 0; i < drop.urls.length; i++) {
                        list.push(drop.urls[i].toString())
                    }
                    vlcEngine.openDroppedUrls(list)
                    win.activeTab = "player"
                }
            }
        }

        // ==================== MAIN CONTENT AREA ====================
        // 1) Player View (Fullscreen canvas behind TopBar when activeTab === "player")
        PlayerView {
            id: playerView
            anchors.fill: parent
            visible: win.activeTab === "player"
            isFullscreen: win.isFullscreen
            queueOpen: queueDrawer.open
            eqOpen: equalizerPopup.open

            onOpenFileClicked: win.openFilesDialog()
            onOpenNetworkClicked: openNetworkModal.open = true
            onOpenDiscClicked: openDiscModal.open = true
            onOpenCaptureClicked: openCaptureModal.open = true
            onOpenLibraryClicked: win.activeTab = "home"
            onOpenSubtitlesClicked: { addSubtitlesModal.activeSubTab = 0; addSubtitlesModal.open = true }
            onToggleEqualizerClicked: equalizerPopup.open = !equalizerPopup.open
            onOpenVideoEffectsClicked: videoEffectsModal.open = true
            onOpenJumpTimeClicked: jumpTimeModal.open = true
            onOpenConvertStreamClicked: (tabIdx) => { convertStreamModal.activeTab = tabIdx; convertStreamModal.open = true }
            onOpenMediaInfoClicked: mediaInfoModal.open = true
            onOpenLogsClicked: messagesLogModal.open = true
            onToggleQueueClicked: queueDrawer.open = !queueDrawer.open
            onOpenCustomizeClicked: customizeOverlay.open = true
            onOpenMiniPlayerClicked: {
                miniPlayerWindow.visible = true
                win.showMinimized()
            }
            onOpenShortcutsClicked: shortcutsModal.open = true
            onOpenSettingsClicked: settingsModal.open = true
            onToggleFullscreenClicked: win.toggleFullscreenMode()
        }

        // 2) Library View (below TopBar when activeTab !== "player")
        LibraryView {
            id: libraryView
            anchors.top: topBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            visible: win.activeTab !== "player"
            section: win.activeTab

            onPlayMedia: (path) => {
                vlcEngine.openMedia(path)
                win.activeTab = "player"
            }
            onPlayMediaList: (paths, idx) => {
                vlcEngine.playList(paths, idx)
                win.activeTab = "player"
            }
            onOpenFileClicked: win.openFilesDialog()
            onOpenNetworkClicked: openNetworkModal.open = true
            onNewPlaylistClicked: newPlaylistModal.open = true
            onSectionSelected: (s) => { win.activeTab = s; rootArea.forceActiveFocus() }
            onEscapePressed: rootArea.forceActiveFocus()
            onOpenSubtitlesBatchClicked: { addSubtitlesModal.activeSubTab = 1; addSubtitlesModal.open = true }
        }

        // ==================== FLOATING TOP BAR ====================
        TopBar {
            id: topBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            mainWindow: win
            activeTab: win.activeTab
            visible: win.activeTab !== "player" || !playerView.uiHidden
            opacity: (win.activeTab !== "player" || playerView.hudVisible) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            z: 40

            onTabSelected: (tab) => {
                win.activeTab = tab
                rootArea.forceActiveFocus()
            }
            onOpenFileClicked: win.openFilesDialog()
            onOpenFolderClicked: {
                var dir = dialogHelper.pickFolder(i18n.strings["open_folder"] || "Open Folder")
                if (dir) { vlcEngine.openMedia(dir); win.activeTab = "player" }
            }
            onOpenDiscClicked: openDiscModal.open = true
            onOpenCaptureClicked: openCaptureModal.open = true
            onOpenNetworkClicked: openNetworkModal.open = true
            onOpenRecentSelected: (p) => { vlcEngine.openMedia(p); win.activeTab = "player" }
            onOpenProfilesClicked: profilesModal.open = true
            onOpenMiniPlayerClicked: {
                miniPlayerWindow.visible = true
                win.showMinimized()
            }
            onOpenSettingsClicked: settingsModal.open = true
        }

        // ==================== OVERLAY DRAWERS & POPUPS ====================
        QueueDrawer {
            id: queueDrawer
            objectName: "queueDrawer"
            anchors.top: topBar.bottom
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.topMargin: 12
            anchors.bottomMargin: win.activeTab === "player" ? 108 : 16
            anchors.rightMargin: 16
            z: 55
            onCloseRequested: queueDrawer.open = false
            onSaveAsPlaylistClicked: {
                newPlaylistModal.includeQueue = true
                newPlaylistModal.open = true
            }
        }

        EqualizerPopup {
            id: equalizerPopup
            objectName: "equalizerPopup"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 108
            z: 60
            onCloseRequested: equalizerPopup.open = false
        }

        CustomizeToolbarOverlay {
            id: customizeOverlay
            objectName: "customizeOverlay"
            onCloseRequested: customizeOverlay.open = false
        }

        // ==================== ALL FIGMA MODALS ====================
        SettingsModal {
            id: settingsModal
            objectName: "settingsModal"
            onCloseRequested: { settingsModal.open = false; rootArea.forceActiveFocus() }
            onOpenOnboardingRequested: { onboardingModal.step = 0; onboardingModal.open = true }
            onOpenShortcutsRequested: shortcutsModal.open = true
            onOpenCustomizeRequested: customizeOverlay.open = true
        }

        OnboardingModal {
            id: onboardingModal
            objectName: "onboardingModal"
            onCompleted: { onboardingModal.open = false; rootArea.forceActiveFocus() }
        }

        ProfilesModal {
            id: profilesModal
            objectName: "profilesModal"
            onCloseRequested: { profilesModal.open = false; rootArea.forceActiveFocus() }
        }

        NewPlaylistModal {
            id: newPlaylistModal
            objectName: "newPlaylistModal"
            onCloseRequested: { newPlaylistModal.open = false; rootArea.forceActiveFocus() }
        }

        OpenNetworkModal {
            id: openNetworkModal
            objectName: "openNetworkModal"
            onCloseRequested: { openNetworkModal.open = false; rootArea.forceActiveFocus() }
            onPlayStreamRequested: (url) => {
                vlcEngine.openMedia(url)
                win.activeTab = "player"
            }
        }

        ShortcutsModal {
            id: shortcutsModal
            objectName: "shortcutsModal"
            onCloseRequested: { shortcutsModal.open = false; rootArea.forceActiveFocus() }
        }

        AddSubtitlesModal {
            id: addSubtitlesModal
            objectName: "addSubtitlesModal"
            onCloseRequested: { addSubtitlesModal.open = false; rootArea.forceActiveFocus() }
        }

        JumpTimeModal {
            id: jumpTimeModal
            objectName: "jumpTimeModal"
            onCloseRequested: { jumpTimeModal.open = false; rootArea.forceActiveFocus() }
        }

        OpenDiscModal {
            id: openDiscModal
            objectName: "openDiscModal"
            onDiscOpened: win.activeTab = "player"
            onCloseRequested: { openDiscModal.open = false; rootArea.forceActiveFocus() }
        }

        OpenCaptureModal {
            id: openCaptureModal
            objectName: "openCaptureModal"
            onCaptureOpened: win.activeTab = "player"
            onCloseRequested: { openCaptureModal.open = false; rootArea.forceActiveFocus() }
        }

        VideoEffectsModal {
            id: videoEffectsModal
            objectName: "videoEffectsModal"
            onCloseRequested: { videoEffectsModal.open = false; rootArea.forceActiveFocus() }
        }

        MediaInfoModal {
            id: mediaInfoModal
            objectName: "mediaInfoModal"
            onCloseRequested: { mediaInfoModal.open = false; rootArea.forceActiveFocus() }
        }

        ConvertStreamModal {
            id: convertStreamModal
            objectName: "convertStreamModal"
            onCloseRequested: { convertStreamModal.open = false; rootArea.forceActiveFocus() }
        }

        MessagesLogModal {
            id: messagesLogModal
            objectName: "messagesLogModal"
            onCloseRequested: { messagesLogModal.open = false; rootArea.forceActiveFocus() }
        }

        // Frameless window subtle outer border + corner resize handle
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: win.isFullscreen ? 0 : 1
            border.color: Theme.dividerBright
            z: 30
        }

        // All 8 edge & corner 6px invisible resize handles for frameless window
        property bool canResize: !win.isFullscreen && win.visibility !== Window.Maximized
        MouseArea { visible: parent.canResize; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.leftMargin: 6; anchors.rightMargin: 6; height: 6; cursorShape: Qt.SizeVerCursor; z: 201; onPressed: win.startSystemResize(Qt.TopEdge) }
        MouseArea { visible: parent.canResize; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.leftMargin: 6; anchors.rightMargin: 6; height: 6; cursorShape: Qt.SizeVerCursor; z: 201; onPressed: win.startSystemResize(Qt.BottomEdge) }
        MouseArea { visible: parent.canResize; anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.topMargin: 6; anchors.bottomMargin: 6; width: 6; cursorShape: Qt.SizeHorCursor; z: 201; onPressed: win.startSystemResize(Qt.LeftEdge) }
        MouseArea { visible: parent.canResize; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.topMargin: 6; anchors.bottomMargin: 6; width: 6; cursorShape: Qt.SizeHorCursor; z: 201; onPressed: win.startSystemResize(Qt.RightEdge) }
        MouseArea { visible: parent.canResize; anchors.left: parent.left; anchors.top: parent.top; width: 8; height: 8; cursorShape: Qt.SizeFDiagCursor; z: 202; onPressed: win.startSystemResize(Qt.LeftEdge | Qt.TopEdge) }
        MouseArea { visible: parent.canResize; anchors.right: parent.right; anchors.top: parent.top; width: 8; height: 8; cursorShape: Qt.SizeBDiagCursor; z: 202; onPressed: win.startSystemResize(Qt.RightEdge | Qt.TopEdge) }
        MouseArea { visible: parent.canResize; anchors.left: parent.left; anchors.bottom: parent.bottom; width: 8; height: 8; cursorShape: Qt.SizeBDiagCursor; z: 202; onPressed: win.startSystemResize(Qt.LeftEdge | Qt.BottomEdge) }
        MouseArea { visible: parent.canResize; anchors.right: parent.right; anchors.bottom: parent.bottom; width: 10; height: 10; cursorShape: Qt.SizeFDiagCursor; z: 202; onPressed: win.startSystemResize(Qt.RightEdge | Qt.BottomEdge) }
    }

    // Floating Always-on-Top Mini Player Window
    MiniPlayerWindow {
        id: miniPlayerWindow
        onRestoreMainRequested: {
            miniPlayerWindow.visible = false
            win.showNormal()
            win.raise()
            win.requestActivate()
        }
    }
}
