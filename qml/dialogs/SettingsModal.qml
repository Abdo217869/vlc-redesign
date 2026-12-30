import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: settingsOverlay
    property bool open: false
    property string activeTab: "general"
    property string filterText: ""

    signal closeRequested()
    signal openOnboardingRequested()
    signal openShortcutsRequested()
    signal openCustomizeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 90

    MouseArea {
        anchors.fill: parent
        onClicked: settingsOverlay.closeRequested()
    }

    // Reusable Setting Row Component
    component SettingRow: Rectangle {
        property string title: ""
        property string subtitle: ""
        default property alias controlItem: rightSlot.data

        Layout.fillWidth: true
        implicitHeight: Math.max(54, rowLay.implicitHeight + 18)
        radius: 10
        color: Theme.bgCard
        border.width: 1; border.color: Theme.divider

        RowLayout {
            id: rowLay
            anchors.fill: parent
            anchors.leftMargin: 16; anchors.rightMargin: 16
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: title
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                }
                Text {
                    visible: subtitle.length > 0
                    text: subtitle
                    color: Theme.textMuted
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                }
            }

            RowLayout {
                id: rightSlot
                spacing: 8
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    // Exact Figma dimensions: 1048x865, radius 14, glass + shadow border
    Rectangle {
        id: modalBox
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 1048)
        height: Math.min(parent.height - 36, 865)
        radius: 14
        color: Theme.bgModal
        border.width: 1
        border.color: Theme.dividerBright
        clip: true

        // Prevent click-through to backdrop
        MouseArea { anchors.fill: parent }

        // Outer soft drop-shadow simulation
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            radius: 14
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.35)
            z: -1
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ==================== LEFT SIDEBAR (Search + APP / MEDIA / SYSTEM) ====================
            Rectangle {
                Layout.preferredWidth: 248
                Layout.fillHeight: true
                color: Theme.bgSidebar

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    // Title + Search Box
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Image { source: "../../assets/icons/vlc_cone.svg"; width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18 }
                        Text {
                            text: i18n.strings["settings"] || "Settings"
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 34; radius: 8
                        color: Theme.bgInput
                        border.width: 1; border.color: sSearch.activeFocus ? Theme.accent : Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 6
                            VectorIcon { width: 13; height: 13; name: "search"; color: Theme.textMuted }
                            TextInput {
                                id: sSearch
                                Layout.fillWidth: true
                                color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12
                                verticalAlignment: TextInput.AlignVCenter; selectByMouse: true
                                onTextChanged: settingsOverlay.filterText = text.toLowerCase().trim()
                                Text {
                                    visible: !sSearch.text
                                    text: i18n.strings["settings_search"] || "Search settings..."
                                    color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: navCol.implicitHeight
                        clip: true

                        ColumnLayout {
                            id: navCol
                            width: parent.width
                            spacing: 3

                            Repeater {
                                model: [
                                    { header: "cat_app", items: [
                                        { id: "general",   key: "tab_general",   icon: "settings" },
                                        { id: "interface", key: "tab_interface", icon: "customize" },
                                        { id: "privacy",   key: "tab_privacy",   icon: "eye_off" },
                                        { id: "controls",  key: "tab_controls",  icon: "keyboard" }
                                    ]},
                                    { header: "cat_media", items: [
                                        { id: "playback",  key: "tab_playback",  icon: "play" },
                                        { id: "video",     key: "tab_video",     icon: "video" },
                                        { id: "audio",     key: "tab_audio",     icon: "equalizer" },
                                        { id: "subtitles", key: "tab_subtitles", icon: "subtitles" },
                                        { id: "library",   key: "tab_library",   icon: "folder" }
                                    ]},
                                    { header: "cat_system", items: [
                                        { id: "network",     key: "tab_network",     icon: "network" },
                                        { id: "performance", key: "tab_performance", icon: "speed" },
                                        { id: "recording",   key: "tab_recording",   icon: "record" },
                                        { id: "extensions",  key: "tab_extensions",  icon: "plus" },
                                        { id: "about",       key: "tab_about",       icon: "info" }
                                    ]}
                                ]

                                delegate: ColumnLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Layout.topMargin: 8

                                    Text {
                                        text: i18n.strings[modelData.header] || modelData.header
                                        color: Theme.textMuted
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Bold
                                        Layout.leftMargin: 8; Layout.bottomMargin: 2
                                    }

                                    Repeater {
                                        model: modelData.items
                                        delegate: Rectangle {
                                            required property var modelData
                                            property string lbl: i18n.strings[modelData.key] || modelData.id
                                            property bool matches: settingsOverlay.filterText === "" || lbl.toLowerCase().indexOf(settingsOverlay.filterText) >= 0 || modelData.id.indexOf(settingsOverlay.filterText) >= 0
                                            property bool sel: settingsOverlay.activeTab === modelData.id
                                            visible: matches
                                            Layout.fillWidth: true
                                            height: 34
                                            radius: 8
                                            color: sel ? Theme.accentSoft : (tabMa.containsMouse ? Theme.bgCardHover : "transparent")
                                            border.width: sel ? 1 : 0
                                            border.color: Theme.accentBorder

                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 9
                                                VectorIcon {
                                                    width: 14; height: 14
                                                    name: modelData.icon
                                                    color: sel ? Theme.accent : Theme.textSecondary
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: lbl
                                                    color: sel ? Theme.accent : Theme.textPrimary
                                                    font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: sel ? Font.DemiBold : Font.Medium
                                                }
                                            }
                                            MouseArea {
                                                id: tabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsOverlay.activeTab = modelData.id
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Theme.divider }

            // ==================== RIGHT CONTENT PANE ====================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Top header of content pane
                Item {
                    Layout.fillWidth: true
                    height: 58
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 24; anchors.rightMargin: 18
                        Text {
                            text: i18n.strings["tab_" + settingsOverlay.activeTab] || settingsOverlay.activeTab
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily; font.pixelSize: 19; font.weight: Font.Bold
                            Layout.fillWidth: true
                        }
                        IconButton { iconName: "close"; iconSize: 15; onClicked: settingsOverlay.closeRequested() }
                    }
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: Theme.divider }
                }

                // Scrollable settings body
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: contentCol.implicitHeight + 48
                    clip: true
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: contentCol
                        width: parent.width - 48
                        x: 24; y: 20
                        spacing: 12

                        // ---------- 1. GENERAL ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "general"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_language"] || "Language"
                                subtitle: i18n.strings["set_language_desc"] || "Switch between English (LTR) and Arabic (RTL)"
                                Row {
                                    spacing: 6
                                    Repeater {
                                        model: [{ code: "en", label: "English (LTR)" }, { code: "ar", label: "العربية (RTL)" }]
                                        delegate: Rectangle {
                                            required property var modelData
                                            property bool sel: i18n.language === modelData.code
                                            height: 30; width: lTxt.implicitWidth + 22; radius: 8
                                            color: sel ? Theme.accent : Theme.bgInput
                                            border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                                            Text { id: lTxt; anchors.centerIn: parent; text: modelData.label; color: sel ? "#FFFFFF" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.set("language", modelData.code) }
                                        }
                                    }
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_startup_view"] || "Startup Screen"
                                subtitle: i18n.strings["set_startup_view_desc"] || ""
                                ComboBox {
                                    model: ["player", "home", "videos", "music"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["startup_view"] || "player"))
                                    onActivated: (idx) => settingsMgr.set("startup_view", model[idx])
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_single_instance"] || "Allow only one instance"
                                subtitle: i18n.strings["set_single_instance_desc"] || ""
                                ToggleSwitch {
                                    checked: settingsMgr.values["single_instance"] !== false
                                    onToggled: (v) => settingsMgr.set("single_instance", v)
                                }
                            }

                            SettingRow {
                                title: i18n.strings["always_on_top"] || "Always on Top"
                                ToggleSwitch {
                                    checked: settingsMgr.values["always_on_top"] === true
                                    onToggled: (v) => settingsMgr.set("always_on_top", v)
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_run_onboarding"] || "Welcome Setup Wizard"
                                subtitle: i18n.strings["set_run_onboarding_desc"] || ""
                                Rectangle {
                                    implicitHeight: 32; implicitWidth: onbBtn.implicitWidth + 24; radius: 8; color: Theme.accent
                                    Text { id: onbBtn; anchors.centerIn: parent; text: i18n.strings["open"] || "Open"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { settingsOverlay.closeRequested(); settingsOverlay.openOnboardingRequested() } }
                                }
                            }
                        }

                        // ---------- 2. INTERFACE ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "interface"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_theme"] || "Appearance Theme"
                                subtitle: i18n.strings["set_theme_desc"] || ""
                                Row {
                                    spacing: 6
                                    Repeater {
                                        model: [
                                            { id: "dark",   key: "theme_dark" },
                                            { id: "light",  key: "theme_light" },
                                            { id: "system", key: "theme_system" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            property bool sel: settingsMgr.themeMode === modelData.id
                                            height: 30; width: thTxt.implicitWidth + 24; radius: 8
                                            color: sel ? Theme.accent : Theme.bgInput
                                            border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                                            Text { id: thTxt; anchors.centerIn: parent; text: i18n.strings[modelData.key] || modelData.id; color: sel ? "#FFFFFF" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.set("theme_mode", modelData.id) }
                                        }
                                    }
                                }
                            }

                            // Exact 9 Figma Accent Swatches in exact order
                            SettingRow {
                                title: i18n.strings["set_accent"] || "Accent Color"
                                subtitle: i18n.strings["set_accent_desc"] || ""
                                Row {
                                    spacing: 8
                                    Repeater {
                                        model: settingsMgr.accentPalette
                                        delegate: Rectangle {
                                            required property var modelData
                                            property bool sel: settingsMgr.accentId === modelData.id
                                            width: 24; height: 24; radius: 12
                                            color: modelData.hex
                                            border.width: sel ? 2.5 : 1
                                            border.color: sel ? "#FFFFFF" : Qt.rgba(0, 0, 0, 0.25)
                                            VectorIcon {
                                                visible: sel
                                                anchors.centerIn: parent
                                                width: 12; height: 12
                                                name: "check"; color: "#FFFFFF"
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsMgr.setAccent(modelData.id, modelData.hex)
                                            }
                                        }
                                    }
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_glass_blur"] || "Translucent Floating HUD"
                                subtitle: i18n.strings["set_glass_blur_desc"] || ""
                                ToggleSwitch {
                                    checked: settingsMgr.values["glass_blur"] !== false
                                    onToggled: (v) => settingsMgr.set("glass_blur", v)
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_autohide_hud"] || "Auto-hide controls (seconds)"
                                subtitle: i18n.strings["set_autohide_hud_desc"] || ""
                                SpinBox {
                                    from: 1; to: 15
                                    value: settingsMgr.values["autohide_seconds"] || 3
                                    onValueModified: settingsMgr.set("autohide_seconds", value)
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_show_audio_meter"] || "Show live audio level meter"
                                subtitle: i18n.strings["set_show_audio_meter_desc"] || ""
                                ToggleSwitch {
                                    checked: settingsMgr.values["show_audio_meter"] !== false
                                    onToggled: (v) => settingsMgr.set("show_audio_meter", v)
                                }
                            }

                            SettingRow {
                                title: i18n.strings["set_show_seek_preview"] || "Seekbar frame preview"
                                subtitle: i18n.strings["set_show_seek_preview_desc"] || ""
                                ToggleSwitch {
                                    checked: settingsMgr.values["show_seek_preview"] !== false
                                    onToggled: (v) => settingsMgr.set("show_seek_preview", v)
                                }
                            }
                        }

                        // ---------- 3. PRIVACY ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "privacy"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_save_history"] || "Save playback history"
                                subtitle: i18n.strings["set_save_history_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["save_history"] !== false; onToggled: (v) => settingsMgr.set("save_history", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_remember_position"] || "Remember playback position"
                                subtitle: i18n.strings["set_remember_position_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["remember_position"] !== false; onToggled: (v) => settingsMgr.set("remember_position", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_metadata_network"] || "Fetch online artwork & subtitles"
                                subtitle: i18n.strings["set_metadata_network_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["fetch_online_metadata"] !== false; onToggled: (v) => settingsMgr.set("fetch_online_metadata", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_clear_all_history"] || "Clear playback history"
                                Rectangle {
                                    implicitHeight: 32; implicitWidth: chBtn.implicitWidth + 24; radius: 8; color: Theme.danger
                                    Text { id: chBtn; anchors.centerIn: parent; text: i18n.strings["clear_history"] || "Clear History"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: libraryMgr.clearHistory() }
                                }
                            }
                        }

                        // ---------- 4. CONTROLS ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "controls"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_seek_step"] || "Skip interval (seconds)"
                                subtitle: i18n.strings["set_seek_step_desc"] || ""
                                SpinBox { from: 2; to: 60; value: settingsMgr.values["seek_step_seconds"] || 10; onValueModified: settingsMgr.set("seek_step_seconds", value) }
                            }
                            SettingRow {
                                title: i18n.strings["set_wheel_action"] || "Mouse wheel action"
                                ComboBox {
                                    model: [i18n.strings["set_wheel_volume"] || "Adjust Volume", i18n.strings["set_wheel_seek"] || "Seek Timeline"]
                                    currentIndex: (settingsMgr.values["mouse_wheel_action"] || "volume") === "seek" ? 1 : 0
                                    onActivated: (idx) => settingsMgr.set("mouse_wheel_action", idx === 1 ? "seek" : "volume")
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_dblclick_fullscreen"] || "Double-click video for fullscreen"
                                ToggleSwitch { checked: settingsMgr.values["double_click_fullscreen"] !== false; onToggled: (v) => settingsMgr.set("double_click_fullscreen", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_open_shortcuts"] || "Keyboard Shortcuts"
                                Rectangle {
                                    implicitHeight: 32; implicitWidth: scBtn.implicitWidth + 24; radius: 8; color: Theme.accent
                                    Text { id: scBtn; anchors.centerIn: parent; text: i18n.strings["shortcuts"] || "Edit Shortcuts"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { settingsOverlay.closeRequested(); settingsOverlay.openShortcutsRequested() } }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_open_customize"] || "Customize Player Bar"
                                Rectangle {
                                    implicitHeight: 32; implicitWidth: cuBtn.implicitWidth + 24; radius: 8; color: Theme.bgInput; border.width: 1; border.color: Theme.dividerBright
                                    Text { id: cuBtn; anchors.centerIn: parent; text: i18n.strings["customize_toolbar"] || "Customize Controls"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { settingsOverlay.closeRequested(); settingsOverlay.openCustomizeRequested() } }
                                }
                            }
                        }

                        // ---------- 5. PLAYBACK ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "playback"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_default_speed"] || "Default playback speed"
                                ComboBox {
                                    model: ["0.5x", "0.75x", "1.0x", "1.25x", "1.5x", "2.0x", "3.0x"]
                                    property var vals: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0]
                                    currentIndex: Math.max(0, vals.indexOf(settingsMgr.values["default_speed"] || 1.0))
                                    onActivated: (idx) => { settingsMgr.set("default_speed", vals[idx]); vlcEngine.setPlaybackRate(vals[idx]) }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_auto_play_next"] || "Auto-play next item"
                                subtitle: i18n.strings["set_auto_play_next_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["auto_play_next"] !== false; onToggled: (v) => settingsMgr.set("auto_play_next", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_pause_minimized"] || "Pause video when minimized"
                                ToggleSwitch { checked: settingsMgr.values["pause_when_minimized"] === true; onToggled: (v) => settingsMgr.set("pause_when_minimized", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_resume_behavior"] || "Resume playback mode"
                                ComboBox {
                                    model: [i18n.strings["resume_always"] || "Always resume", i18n.strings["resume_ask"] || "Ask / Toast", i18n.strings["resume_never"] || "Start from beginning"]
                                    property var keys: ["always", "ask", "never"]
                                    currentIndex: Math.max(0, keys.indexOf(settingsMgr.values["resume_behavior"] || "always"))
                                    onActivated: (idx) => settingsMgr.set("resume_behavior", keys[idx])
                                }
                            }
                        }

                        // ---------- 6. VIDEO ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "video"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_default_aspect"] || "Default aspect ratio"
                                ComboBox {
                                    model: ["Default", "16:9", "4:3", "21:9", "16:10", "1:1", "Fill"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["default_aspect_ratio"] || "Default"))
                                    onActivated: (idx) => vlcEngine.setAspectRatio(model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_deinterlace"] || "Deinterlacing"
                                Row {
                                    spacing: 8
                                    ComboBox {
                                        model: ["auto", "off", "on"]
                                        currentIndex: Math.max(0, model.indexOf(settingsMgr.values["deinterlace_mode"] || "auto"))
                                        onActivated: (idx) => vlcEngine.setDeinterlaceMode(model[idx])
                                    }
                                    ComboBox {
                                        model: ["yadif", "blend", "bob", "linear", "x"]
                                        currentIndex: Math.max(0, model.indexOf(settingsMgr.values["deinterlace_filter"] || "yadif"))
                                        onActivated: (idx) => { settingsMgr.set("deinterlace_filter", model[idx]); vlcEngine.setDeinterlaceMode(vlcEngine.deinterlaceMode) }
                                    }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["video_transform"] || "Rotate / Flip"
                                ComboBox {
                                    model: ["none", "90", "180", "270", "hflip", "vflip"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["video_transform"] || "none"))
                                    onActivated: (idx) => settingsMgr.set("video_transform", model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["video_sharpen"] || "Sharpen"
                                ToggleSwitch {
                                    checked: settingsMgr.values["video_sharpen"] === true
                                    onToggled: (v) => settingsMgr.set("video_sharpen", v)
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_video_brightness"] || "Brightness"
                                StyledSlider {
                                    implicitWidth: 160; from: 0.2; to: 1.8
                                    value: settingsMgr.values["video_brightness"] || 1.0
                                    onMoved: (v) => { settingsMgr.set("video_brightness", v); vlcEngine.applyVideoAdjustments() }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_video_contrast"] || "Contrast"
                                StyledSlider {
                                    implicitWidth: 160; from: 0.2; to: 1.8
                                    value: settingsMgr.values["video_contrast"] || 1.0
                                    onMoved: (v) => { settingsMgr.set("video_contrast", v); vlcEngine.applyVideoAdjustments() }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_video_saturation"] || "Saturation"
                                StyledSlider {
                                    implicitWidth: 160; from: 0.0; to: 2.5
                                    value: settingsMgr.values["video_saturation"] || 1.0
                                    onMoved: (v) => { settingsMgr.set("video_saturation", v); vlcEngine.applyVideoAdjustments() }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_snapshot_folder"] || "Snapshots folder"
                                subtitle: settingsMgr.values["snapshot_folder"] || ""
                                Rectangle {
                                    implicitHeight: 30; implicitWidth: 90; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider
                                    Text { anchors.centerIn: parent; text: i18n.strings["choose_folder"] || "Browse"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { var d = dialogHelper.pickFolder("Snapshots Folder"); if (d) settingsMgr.set("snapshot_folder", d) }
                                    }
                                }
                            }
                        }

                        // ---------- 7. AUDIO ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "audio"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_max_volume"] || "Allow volume boost up to 200%"
                                subtitle: i18n.strings["set_max_volume_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["allow_volume_boost"] !== false; onToggled: (v) => settingsMgr.set("allow_volume_boost", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_audio_output"] || "Audio output module"
                                ComboBox {
                                    model: ["auto", "mmdevice (WASAPI)", "directsound", "waveout"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["audio_output"] || "auto"))
                                    onActivated: (idx) => settingsMgr.set("audio_output", model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["audio_device"] || "Output Device"
                                ComboBox {
                                    Layout.preferredWidth: 210
                                    model: vlcEngine.audioDevices
                                    textRole: "name"
                                    currentIndex: {
                                        for (var i = 0; i < vlcEngine.audioDevices.length; i++) {
                                            if (vlcEngine.audioDevices[i].active) return i
                                        }
                                        return 0
                                    }
                                    onActivated: (idx) => {
                                        if (idx >= 0 && idx < vlcEngine.audioDevices.length)
                                            vlcEngine.setAudioDevice(vlcEngine.audioDevices[idx].id)
                                    }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["stereo_mode"] || "Stereo Mode"
                                ComboBox {
                                    model: ["stereo", "mono", "left", "right", "reverse", "dolby"]
                                    currentIndex: Math.max(0, model.indexOf(vlcEngine.audioChannelMode || "stereo"))
                                    onActivated: (idx) => vlcEngine.setAudioChannelMode(model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["audio_preferred_lang"] || "Preferred Audio Language"
                                ComboBox {
                                    model: ["en", "ar", "fr", "es", "de", "ja"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["audio_preferred_lang"] || "en"))
                                    onActivated: (idx) => settingsMgr.set("audio_preferred_lang", model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["audio_time_stretch"] || "Pitch-preserving Speed"
                                ToggleSwitch { checked: settingsMgr.values["audio_time_stretch"] !== false; onToggled: (v) => settingsMgr.set("audio_time_stretch", v) }
                            }
                            SettingRow {
                                title: i18n.strings["audio_compressor"] || "Compressor"
                                ToggleSwitch { checked: settingsMgr.values["audio_compressor"] === true; onToggled: (v) => settingsMgr.set("audio_compressor", v) }
                            }
                            SettingRow {
                                title: i18n.strings["audio_spatializer"] || "Spatializer"
                                ToggleSwitch { checked: settingsMgr.values["audio_spatializer"] === true; onToggled: (v) => settingsMgr.set("audio_spatializer", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_normalize_audio"] || "Volume normalization"
                                ToggleSwitch { checked: settingsMgr.values["normalize_audio"] === true; onToggled: (v) => settingsMgr.set("normalize_audio", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_remember_eq"] || "Enable Graphic Equalizer"
                                ToggleSwitch { checked: vlcEngine.eqEnabled; onToggled: (v) => vlcEngine.setEqEnabled(v) }
                            }
                        }

                        // ---------- 8. SUBTITLES ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "subtitles"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_sub_autoload"] || "Auto-load matching subtitles"
                                subtitle: i18n.strings["set_sub_autoload_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["sub_autoload"] !== false; onToggled: (v) => settingsMgr.set("sub_autoload", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_sub_font_size"] || "Subtitle font size"
                                SpinBox { from: 12; to: 56; value: settingsMgr.values["sub_font_size"] || 24; onValueModified: settingsMgr.set("sub_font_size", value) }
                            }
                            SettingRow {
                                title: i18n.strings["set_sub_color"] || "Subtitle text color"
                                Row {
                                    spacing: 6
                                    Repeater {
                                        model: ["#FFFFFF", "#FFF176", "#80DEEA", "#A5D6A7", "#FFAB91"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            width: 22; height: 22; radius: 11; color: modelData
                                            border.width: (settingsMgr.values["sub_color"] || "#FFFFFF").toUpperCase() === modelData ? 2.5 : 1
                                            border.color: Theme.accent
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: settingsMgr.set("sub_color", modelData) }
                                        }
                                    }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_sub_bg_opacity"] || "Subtitle background opacity"
                                StyledSlider {
                                    implicitWidth: 150; from: 0.0; to: 1.0
                                    value: settingsMgr.values["sub_bg_opacity"] !== undefined ? settingsMgr.values["sub_bg_opacity"] : 0.55
                                    onMoved: (v) => settingsMgr.set("sub_bg_opacity", Math.round(v * 20) / 20)
                                }
                            }
                            SettingRow {
                                title: i18n.strings["sub_encoding"] || "Subtitle Encoding"
                                ComboBox {
                                    model: ["auto", "UTF-8", "Windows-1256", "Windows-1252", "ISO-8859-6"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["sub_encoding"] || "auto"))
                                    onActivated: (idx) => settingsMgr.set("sub_encoding", model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["sub_margin"] || "Subtitle Position Margin (px)"
                                SpinBox { from: -200; to: 200; stepSize: 10; value: settingsMgr.values["sub_margin"] || 0; onValueModified: settingsMgr.set("sub_margin", value) }
                            }
                            SettingRow {
                                title: i18n.strings["show_sub_timeline"] || "Show Subtitle Timeline on Seekbar"
                                ToggleSwitch { checked: settingsMgr.values["show_sub_timeline"] !== false; onToggled: (v) => settingsMgr.set("show_sub_timeline", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_sub_preferred_lang"] || "Preferred subtitle language"
                                ComboBox {
                                    model: ["en", "ar", "fr", "es", "de", "ja"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["sub_preferred_lang"] || "en"))
                                    onActivated: (idx) => settingsMgr.set("sub_preferred_lang", model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_opensub_key"] || "OpenSubtitles API Key (optional)"
                                Rectangle {
                                    implicitWidth: 240; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider
                                    TextInput {
                                        anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; selectByMouse: true
                                        echoMode: TextInput.Password
                                        text: settingsMgr.values["opensubtitles_api_key"] || ""
                                        onEditingFinished: settingsMgr.set("opensubtitles_api_key", text)
                                    }
                                }
                            }
                        }

                        // ---------- 9. LIBRARY ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "library"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_auto_scan"] || "Scan folders on startup"
                                ToggleSwitch { checked: settingsMgr.values["auto_scan_startup"] !== false; onToggled: (v) => settingsMgr.set("auto_scan_startup", v) }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: i18n.strings["set_watched_folders"] || "Monitored Folders"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                Rectangle {
                                    implicitHeight: 30; implicitWidth: afLbl.implicitWidth + 22; radius: 7; color: Theme.accent
                                    Text { id: afLbl; anchors.centerIn: parent; text: "+ " + (i18n.strings["add_folder"] || "Add Folder"); color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var d = dialogHelper.pickFolder("Add Media Folder")
                                            if (d) { settingsMgr.addWatchedFolder(d); libraryMgr.scanFolders([d]) }
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: settingsMgr.values["watched_folders"] || []
                                delegate: Rectangle {
                                    required property string modelData
                                    Layout.fillWidth: true; height: 42; radius: 8; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 8; spacing: 8
                                        VectorIcon { width: 15; height: 15; name: "folder"; color: Theme.accent }
                                        Text { Layout.fillWidth: true; text: modelData; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                                        IconButton { iconName: "trash"; iconSize: 13; implicitWidth: 26; implicitHeight: 26; onClicked: settingsMgr.removeWatchedFolder(modelData) }
                                    }
                                }
                            }
                        }

                        // ---------- 10. NETWORK ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "network"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_network_caching"] || "Network caching (ms)"
                                subtitle: i18n.strings["set_network_caching_desc"] || ""
                                SpinBox { from: 100; to: 10000; stepSize: 100; value: settingsMgr.values["network_caching_ms"] || 1000; onValueModified: settingsMgr.set("network_caching_ms", value) }
                            }
                            SettingRow {
                                title: i18n.strings["set_http_proxy"] || "HTTP Proxy URL"
                                Rectangle {
                                    implicitWidth: 240; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider
                                    TextInput {
                                        anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; selectByMouse: true
                                        text: settingsMgr.values["http_proxy"] || ""
                                        onEditingFinished: settingsMgr.set("http_proxy", text)
                                    }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_dlna_enabled"] || "Enable DLNA / UPnP discovery"
                                ToggleSwitch { checked: settingsMgr.values["dlna_enabled"] !== false; onToggled: (v) => settingsMgr.set("dlna_enabled", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_smb_enabled"] || "Enable SMB network shares"
                                ToggleSwitch { checked: settingsMgr.values["smb_enabled"] !== false; onToggled: (v) => settingsMgr.set("smb_enabled", v) }
                            }
                        }

                        // ---------- 11. PERFORMANCE ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "performance"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_hw_decode"] || "Hardware-accelerated decoding"
                                subtitle: i18n.strings["set_hw_decode_desc"] || ""
                                ToggleSwitch { checked: settingsMgr.values["hw_decode"] !== false; onToggled: (v) => settingsMgr.set("hw_decode", v) }
                            }
                            SettingRow {
                                title: i18n.strings["set_threads"] || "Decoding threads (0 = Auto)"
                                SpinBox { from: 0; to: 16; value: settingsMgr.values["decode_threads"] || 0; onValueModified: settingsMgr.set("decode_threads", value) }
                            }
                            SettingRow {
                                title: i18n.strings["set_file_caching"] || "Local file caching (ms)"
                                SpinBox { from: 50; to: 5000; stepSize: 50; value: settingsMgr.values["file_caching_ms"] || 300; onValueModified: settingsMgr.set("file_caching_ms", value) }
                            }
                        }

                        // ---------- 12. RECORDING ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "recording"
                            Layout.fillWidth: true; spacing: 10

                            SettingRow {
                                title: i18n.strings["set_record_folder"] || "Recordings folder"
                                subtitle: settingsMgr.values["record_folder"] || ""
                                Rectangle {
                                    implicitHeight: 30; implicitWidth: 90; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider
                                    Text { anchors.centerIn: parent; text: i18n.strings["choose_folder"] || "Browse"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { var d = dialogHelper.pickFolder("Recordings Folder"); if (d) settingsMgr.set("record_folder", d) }
                                    }
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_record_format"] || "Recording format"
                                ComboBox {
                                    model: ["mp4", "mkv", "ts"]
                                    currentIndex: Math.max(0, model.indexOf(settingsMgr.values["record_format"] || "mp4"))
                                    onActivated: (idx) => settingsMgr.set("record_format", model[idx])
                                }
                            }
                            SettingRow {
                                title: i18n.strings["set_record_indicator"] || "Show REC indicator"
                                ToggleSwitch { checked: settingsMgr.values["show_rec_indicator"] !== false; onToggled: (v) => settingsMgr.set("show_rec_indicator", v) }
                            }
                        }

                        // ---------- 13. EXTENSIONS ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "extensions"
                            Layout.fillWidth: true; spacing: 10

                            Text { text: (i18n.strings["set_extensions_desc"] || "Manage extensions") + " — " + (i18n.strings["extensions_builtin_note"] || ""); wrapMode: Text.WordWrap; Layout.fillWidth: true; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }

                            Repeater {
                                model: [
                                    { id: "opensubtitles", title: "ext_opensubtitles", desc: "ext_opensubtitles_desc" },
                                    { id: "dlna",          title: "ext_dlna",          desc: "ext_dlna_desc" },
                                    { id: "smb",           title: "ext_smb",           desc: "ext_smb_desc" },
                                    { id: "visualizer",    title: "ext_visualizer",    desc: "ext_visualizer_desc" },
                                    { id: "auto_resume",   title: "ext_auto_resume",   desc: "ext_auto_resume_desc" }
                                ]
                                delegate: SettingRow {
                                    required property var modelData
                                    title: i18n.strings[modelData.title] || modelData.id
                                    subtitle: i18n.strings[modelData.desc] || ""
                                    ToggleSwitch {
                                        checked: settingsMgr.isExtensionEnabled(modelData.id)
                                        onToggled: (v) => settingsMgr.setExtensionEnabled(modelData.id, v)
                                    }
                                }
                            }
                        }

                        // ---------- 14. ABOUT (Juxtopposed CC BY 4.0 Attribution + libVLC Engine Info) ----------
                        ColumnLayout {
                            visible: settingsOverlay.activeTab === "about"
                            Layout.fillWidth: true; spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: aboutCol.implicitHeight + 36
                                radius: 14; color: Theme.bgCard; border.width: 1; border.color: Theme.accentBorder

                                ColumnLayout {
                                    id: aboutCol
                                    anchors.fill: parent; anchors.margins: 18; spacing: 12

                                    RowLayout {
                                        spacing: 14
                                        Image { source: "../../assets/icons/vlc_cone.svg"; width: 52; height: 52; sourceSize.width: 52; sourceSize.height: 52 }
                                        ColumnLayout {
                                            spacing: 3
                                            Text { text: i18n.strings["about_title"] || "VLC Media Player — Redesign"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 18; font.weight: Font.Bold }
                                            Text { text: (i18n.strings["about_engine"] || "Engine") + ": libVLC " + vlcEngine.vlcVersion + "  •  Qt 6 (QML)"; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

                                    Text {
                                        text: i18n.strings["about_ui_credit"] || "UI/UX Design Attribution"
                                        color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold
                                    }
                                    Text {
                                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                                        text: i18n.strings["about_credit_text"] || "Interface design by Juxtopposed, licensed under Creative Commons Attribution 4.0 International (CC BY 4.0)."
                                        color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                                    }
                                    Text {
                                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                                        text: "Figma Community: https://www.figma.com/community/file/1691465999134370980/vlc-redesign"
                                        color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 11
                                    }
                                    Text {
                                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                                        text: i18n.strings["about_vlc_note"] || "Powered by VideoLAN libVLC & Qt 6 QML."
                                        color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
