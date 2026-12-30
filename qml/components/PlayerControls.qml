import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import QtQuick.Effects

Rectangle {
    id: hud
    property bool isFullscreen: false
    property bool queueOpen: false
    property bool eqOpen: false
    property bool speedOpen: false
    property bool chaptersOpen: false
    property bool sleepOpen: false
    property var currentBookmarks: []

    signal toggleFullscreen()
    signal toggleQueue()
    signal openSubtitlesModal()
    signal toggleEqualizer()
    signal toggleSpeedPopup()
    signal toggleChaptersPopup()
    signal toggleSleepPopup()
    signal openMiniPlayer()
    signal openSettings()
    signal openVideoEffects()
    signal openMediaInfo()
    signal openCast()
    signal addBookmarkClicked()

    radius: 18
    color: "transparent"
    border.width: 0
    implicitHeight: 78

    // Separate shadowed background so previewCard (y < 0) is NEVER clipped by layer.enabled
    Rectangle {
        id: hudSurface
        anchors.fill: parent
        radius: 18
        color: Theme.hudBg
        border.width: 1
        border.color: Theme.hudBorder
        z: -1
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowBlur: 0.9
            shadowVerticalOffset: 8
        }
    }

    // Preview timestamp state
    property bool seekHovered: false
    property real hoverRatio: 0.0
    property int hoverTimeMs: 0
    property int previewCounter: 0

    Connections {
        target: previewExtractor
        function onPreviewReady(t) {
            hud.previewCounter += 1
        }
    }

    function formatMs(ms) {
        if (!ms || ms < 0) return "00:00:00"
        var sec = Math.floor(ms / 1000)
        var h = Math.floor(sec / 3600)
        var m = Math.floor((sec % 3600) / 60)
        var s = sec % 60
        function pad(n) { return n < 10 ? "0" + n : "" + n }
        return pad(h) + ":" + pad(m) + ":" + pad(s)
    }

    // Frame Preview Tooltip floating above seekbar
    Rectangle {
        id: previewCard
        visible: hud.seekHovered && vlcEngine.hasMedia && vlcEngine.durationMs > 0 && (settingsMgr.values["show_seek_preview"] !== false)
        width: 224
        height: 146
        radius: 10
        color: Theme.bgElevated
        border.width: 1
        border.color: Theme.dividerBright
        y: -height - 14
        x: Math.max(12, Math.min(hud.width - width - 12, seekArea.x + seekArea.width * hud.hoverRatio - width / 2))
        z: 40

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 5
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 7
                color: "#0E0E0F"
                clip: true

                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    source: previewCard.visible ? ("image://preview/t=" + hud.hoverTimeMs + "&c=" + hud.previewCounter) : ""
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: hud.formatMs(hud.hoverTimeMs)
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 8

        // --- Thin Orange/Accent Seekbar (always LTR for temporal clarity) ---
        Item {
            id: seekArea
            Layout.fillWidth: true
            height: 20
            LayoutMirroring.enabled: false

            Rectangle {
                id: seekBg
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: seekMa.containsMouse || seekMa.pressed ? 6 : 4
                radius: height / 2
                color: Theme.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.16)
                Behavior on height { NumberAnimation { duration: 100 } }

                // A-B Loop Highlight Span
                Rectangle {
                    visible: vlcEngine.abLoopActive && vlcEngine.durationMs > 0
                    x: parent.width * (vlcEngine.abLoopA / Math.max(1, vlcEngine.durationMs))
                    width: Math.max(4, parent.width * ((vlcEngine.abLoopB - vlcEngine.abLoopA) / Math.max(1, vlcEngine.durationMs)))
                    height: parent.height
                    radius: parent.radius
                    color: Theme.success
                    opacity: 0.65
                }

                // Played Fill
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, vlcEngine.progress))
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                }

                // Chapter markers
                Repeater {
                    model: vlcEngine.chapters
                    delegate: Rectangle {
                        required property var modelData
                        visible: vlcEngine.durationMs > 0 && modelData.index > 0
                        width: 2
                        height: seekBg.height + 4
                        anchors.verticalCenter: parent.verticalCenter
                        x: seekBg.width * (modelData.time_ms / Math.max(1, vlcEngine.durationMs))
                        color: "#FFFFFF"
                        opacity: 0.65
                    }
                }

                // Subtitle timeline marks on seekbar (Figma: "Show Subtitle Timeline on Seekbar")
                Repeater {
                    model: (settingsMgr.values["show_sub_timeline"] !== false && vlcEngine.durationMs > 0) ? vlcEngine.subtitleCues : []
                    delegate: Rectangle {
                        required property var modelData
                        x: seekBg.width * (modelData.start_ms / Math.max(1, vlcEngine.durationMs))
                        width: Math.max(2, seekBg.width * ((modelData.end_ms - modelData.start_ms) / Math.max(1, vlcEngine.durationMs)))
                        height: 2
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 2
                        radius: 1
                        color: "#FFFFFF"
                        opacity: 0.45
                    }
                }

                // Bookmark pins
                Repeater {
                    model: hud.currentBookmarks
                    delegate: Rectangle {
                        required property var modelData
                        visible: vlcEngine.durationMs > 0
                        width: 6; height: 6; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: seekBg.width * (modelData.position_ms / Math.max(1, vlcEngine.durationMs)) - 3
                        color: Theme.warning
                        border.width: 1; border.color: "#000000"
                    }
                }
            }

            // Seek Thumb
            Rectangle {
                width: seekMa.containsMouse || seekMa.pressed ? 34 : 28
                height: seekMa.containsMouse || seekMa.pressed ? 20 : 16
                radius: 5
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * vlcEngine.progress - width / 2))
                color: "#FFFFFF"
                border.width: 2
                border.color: Theme.accent
                visible: vlcEngine.hasMedia
                Behavior on width { NumberAnimation { duration: 100 } }
            }

            MouseArea {
                id: seekMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: hud.seekHovered = true
                onExited: hud.seekHovered = false
                onPositionChanged: (mouse) => {
                    var r = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)))
                    hud.hoverRatio = r
                    hud.hoverTimeMs = Math.floor(r * vlcEngine.durationMs)
                    if (vlcEngine.hasMedia && vlcEngine.durationMs > 0) {
                        previewExtractor.requestPreview(hud.hoverTimeMs)
                    }
                    if (pressed) vlcEngine.seekRatio(r)
                }
                onPressed: (mouse) => {
                    var r = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)))
                    vlcEngine.seekRatio(r)
                }
            }
        }

        // --- Controls Row ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Circular Accent Play/Pause Button (Figma focal CTA)
            IconButton {
                implicitWidth: 42
                implicitHeight: 42
                circular: true
                accentFill: true
                iconSize: 18
                iconName: vlcEngine.isPlaying ? "pause" : "play"
                tooltipText: vlcEngine.isPlaying ? (i18n.strings["pause"] || "Pause") : (i18n.strings["play"] || "Play")
                onClicked: vlcEngine.togglePlayPause()
            }


            IconButton {
                iconName: "skip_back"
                iconSize: 16
                tooltipText: i18n.strings["skip_back"] || "Back 10s"
                onClicked: vlcEngine.skipSeconds(-(settingsMgr.values["seek_step_seconds"] || 10))
            }

            IconButton {
                iconName: "skip_forward"
                iconSize: 16
                tooltipText: i18n.strings["skip_forward"] || "Forward 10s"
                onClicked: vlcEngine.skipSeconds(settingsMgr.values["seek_step_seconds"] || 10)
            }


            // Time Readout: 00:02:10 / 00:25:40
            ColumnLayout {
                spacing: 0
                Layout.leftMargin: 6

                RowLayout {
                    spacing: 6
                    Text {
                        text: vlcEngine.positionText + " / " + vlcEngine.durationText
                        color: Theme.hudFg
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    // Recording badge with live elapsed timer
                    Rectangle {
                        visible: vlcEngine.isRecording && (settingsMgr.values["show_rec_indicator"] !== false)
                        radius: Theme.radiusPill
                        color: Theme.danger
                        implicitHeight: 18
                        implicitWidth: recLbl.implicitWidth + 12
                        Text {
                            id: recLbl
                            anchors.centerIn: parent
                            text: "● " + (i18n.strings["recording_active"] || "REC") + " " + vlcEngine.recordingElapsedText
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }

                    // Speed indicator badge if != 1.0x
                    Rectangle {
                        visible: Math.abs(vlcEngine.playbackRate - 1.0) > 0.01
                        radius: Theme.radiusPill
                        color: Theme.accentSoft
                        border.width: 1
                        border.color: Theme.accentBorder
                        implicitHeight: 18
                        implicitWidth: spdLbl.implicitWidth + 10
                        Text {
                            id: spdLbl
                            anchors.centerIn: parent
                            text: vlcEngine.playbackRate.toFixed(2).replace(/\.00$/, "") + "x"
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }

                    // Sleep timer badge
                    Rectangle {
                        visible: vlcEngine.sleepTimerMode !== "off"
                        radius: Theme.radiusPill
                        color: Theme.accentSoft
                        implicitHeight: 18
                        implicitWidth: slpLbl.implicitWidth + 10
                        Text {
                            id: slpLbl
                            anchors.centerIn: parent
                            text: vlcEngine.sleepTimerMode === "end_track"
                                ? "☾ End"
                                : "☾ " + Math.ceil(vlcEngine.sleepRemainingSeconds / 60) + "m"
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }

            }

            Item { Layout.fillWidth: true }

            // --- Volume + Green-Yellow Live Audio Level Meter (Figma signature) ---
            RowLayout {
                spacing: 6
                LayoutMirroring.enabled: false

                IconButton {
                    iconName: (vlcEngine.muted || vlcEngine.volume === 0) ? "mute" : "volume"
                    iconSize: 16
                    implicitWidth: 30; implicitHeight: 30
                    tooltipText: vlcEngine.muted ? (i18n.strings["unmute"] || "Unmute") : (i18n.strings["mute"] || "Mute")
                    onClicked: vlcEngine.toggleMute()
                }

                ColumnLayout {
                    spacing: 3
                    Layout.alignment: Qt.AlignVCenter

                    StyledSlider {
                        id: volSlider
                        implicitWidth: 86
                        implicitHeight: 14
                        trackHeight: 3
                        from: 0
                        to: (settingsMgr.values["allow_volume_boost"] !== false) ? 200 : 100
                        value: vlcEngine.muted ? 0 : vlcEngine.volume
                        onMoved: (v) => vlcEngine.setVolume(Math.round(v))
                    }

                    // Stereo Green-Yellow Audio Level Meter (real PCM RMS only)
                    Column {
                        visible: vlcEngine.hasRealAudioMeter && (settingsMgr.values["show_audio_meter"] !== false)
                        spacing: 2
                        width: 86

                        Repeater {
                            model: [vlcEngine.audioLevelLeft, vlcEngine.audioLevelRight]
                            delegate: Rectangle {
                                required property real modelData
                                width: 86
                                height: 3
                                radius: 1.5
                                color: Theme.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
                                clip: true

                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, modelData))
                                    height: parent.height
                                    radius: 1.5
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: "#28CD41" }
                                        GradientStop { position: 0.65; color: "#A4E626" }
                                        GradientStop { position: 0.88; color: "#F5C518" }
                                        GradientStop { position: 1.0; color: "#F5C518" }
                                    }
                                    Behavior on width { NumberAnimation { duration: 45 } }
                                }
                            }
                        }
                    }
                }

            }

            Rectangle {
                width: 1; height: 22
                color: Theme.hudBorder
                Layout.leftMargin: 4
                Layout.rightMargin: 4
            }

            // --- Dynamically Customizable Toolbar Buttons (Player customize ×9) ---
            Row {
                spacing: 3
                Repeater {
                    model: settingsMgr.toolbarButtons
                    delegate: IconButton {
                        required property string modelData
                        implicitWidth: 32
                        implicitHeight: 32
                        iconSize: 16
                        iconName: {
                            if (modelData === "fullscreen") return hud.isFullscreen ? "exit_fullscreen" : "fullscreen"
                            return modelData
                        }
                        iconColor: {
                            if (modelData === "record" && vlcEngine.isRecording) return Theme.danger
                            if (active) return Theme.accent
                            return Theme.hudFg
                        }
                        active: {
                            if (modelData === "queue") return hud.queueOpen
                            if (modelData === "audio") return hud.eqOpen || vlcEngine.eqEnabled
                            if (modelData === "speed") return hud.speedOpen || Math.abs(vlcEngine.playbackRate - 1.0) > 0.01
                            if (modelData === "chapters") return hud.chaptersOpen
                            if (modelData === "ab_loop") return vlcEngine.abLoopA >= 0
                            if (modelData === "sleep_timer") return vlcEngine.sleepTimerMode !== "off"
                            if (modelData === "shuffle") return vlcEngine.shuffle
                            if (modelData === "repeat") return vlcEngine.repeatMode > 0
                            if (modelData === "record") return vlcEngine.isRecording
                            return false
                        }
                        tooltipText: i18n.strings[modelData] || modelData
                        onClicked: {
                            switch (modelData) {
                            case "queue": hud.toggleQueue(); break
                            case "subtitles": hud.openSubtitlesModal(); break
                            case "audio": hud.toggleEqualizer(); break
                            case "speed": hud.toggleSpeedPopup(); break
                            case "chapters": hud.toggleChaptersPopup(); break
                            case "bookmarks": hud.addBookmarkClicked(); break
                            case "ab_loop": vlcEngine.toggleAbLoopStep(); break
                            case "sleep_timer": hud.toggleSleepPopup(); break
                            case "snapshot": vlcEngine.takeSnapshot(); break
                            case "record": vlcEngine.toggleRecording(); break
                            case "mini_player": hud.openMiniPlayer(); break
                            case "video_effects": hud.openVideoEffects(); break
                            case "media_info": hud.openMediaInfo(); break
                            case "cast": hud.openCast(); break
                            case "shuffle": vlcEngine.toggleShuffle(); break
                            case "repeat": vlcEngine.cycleRepeatMode(); break
                            case "settings": hud.openSettings(); break
                            case "fullscreen": hud.toggleFullscreen(); break
                            }
                        }
                    }
                }
            }
        }
    }
}
