import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: vidFxOverlay
    property bool open: false
    property int activeTab: 0  // 0=Colors, 1=Crop & Zoom, 2=Essential (Transform/Deinterlace/Track/Teletext)
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    MouseArea { anchors.fill: parent; onClicked: vidFxOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 560; height: 470
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "video"; color: Theme.accent }
                Text { text: i18n.strings["video_effects"] || "Video Effects"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }
                Rectangle {
                    implicitHeight: 28; implicitWidth: vrLbl.implicitWidth + 18; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { id: vrLbl; anchors.centerIn: parent; text: i18n.strings["reset"] || "Reset"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.resetVideoAdjustments() }
                }
                IconButton { iconName: "close"; iconSize: 14; onClicked: vidFxOverlay.closeRequested() }
            }

            // 3 Figma Tabs: Colors / Crop & Zoom / Essential
            Rectangle {
                Layout.fillWidth: true; height: 34; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                RowLayout {
                    anchors.fill: parent; anchors.margins: 3; spacing: 4
                    Repeater {
                        model: [
                            { idx: 0, key: "video_colors" },
                            { idx: 1, key: "video_crop" },
                            { idx: 2, key: "video_essential" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: vidFxOverlay.activeTab === modelData.idx
                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 7
                            color: sel ? Theme.accent : "transparent"
                            Text { anchors.centerIn: parent; text: i18n.strings[modelData.key] || modelData.key; color: sel ? "#FFFFFF" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: sel ? Font.DemiBold : Font.Medium }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vidFxOverlay.activeTab = modelData.idx }
                        }
                    }
                }
            }

            // TAB 0: Colors (Brightness, Contrast, Saturation, Hue, Gamma)
            ColumnLayout {
                visible: vidFxOverlay.activeTab === 0
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12

                Repeater {
                    model: [
                        { key: "video_brightness", lbl: "set_video_brightness", minV: 0.2, maxV: 1.8, defV: 1.0 },
                        { key: "video_contrast",   lbl: "set_video_contrast",   minV: 0.2, maxV: 1.8, defV: 1.0 },
                        { key: "video_saturation", lbl: "set_video_saturation", minV: 0.0, maxV: 2.5, defV: 1.0 },
                        { key: "video_hue",        lbl: "video_hue",            minV: -180.0, maxV: 180.0, defV: 0.0 },
                        { key: "video_gamma",      lbl: "video_gamma",          minV: 0.2, maxV: 3.0, defV: 1.0 }
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true; spacing: 12
                        Text { text: i18n.strings[modelData.lbl] || modelData.key; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.preferredWidth: 110 }
                        StyledSlider {
                            Layout.fillWidth: true
                            from: modelData.minV; to: modelData.maxV
                            value: settingsMgr.values[modelData.key] !== undefined ? settingsMgr.values[modelData.key] : modelData.defV
                            onMoved: (v) => { settingsMgr.set(modelData.key, Math.round(v * 100) / 100); vlcEngine.applyVideoAdjustments() }
                        }
                        Text {
                            text: (settingsMgr.values[modelData.key] !== undefined ? settingsMgr.values[modelData.key] : modelData.defV).toFixed(modelData.key === "video_hue" ? 0 : 2)
                            color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; Layout.preferredWidth: 42
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // TAB 1: Crop, Aspect Ratio & Zoom
            ColumnLayout {
                visible: vidFxOverlay.activeTab === 1
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                Text { text: i18n.strings["aspect_ratio"] || "Aspect Ratio"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: ["Default", "16:9", "4:3", "21:9", "16:10", "1:1", "Fill"]
                        delegate: Rectangle {
                            required property string modelData
                            property bool sel: vlcEngine.aspectRatio === modelData
                            height: 30; width: arT.implicitWidth + 20; radius: 7
                            color: sel ? Theme.accent : Theme.bgCard; border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                            Text { id: arT; anchors.centerIn: parent; text: modelData; color: sel ? "#FFFFFF" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setAspectRatio(modelData) }
                        }
                    }
                }

                Text { text: i18n.strings["video_crop"] || "Crop"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: ["Default", "16:9", "4:3", "1.85:1", "2.39:1", "1:1"]
                        delegate: Rectangle {
                            required property string modelData
                            property bool sel: vlcEngine.cropGeometry === modelData
                            height: 30; width: crT.implicitWidth + 20; radius: 7
                            color: sel ? Theme.accent : Theme.bgCard; border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                            Text { id: crT; anchors.centerIn: parent; text: modelData; color: sel ? "#FFFFFF" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setCropGeometry(modelData) }
                        }
                    }
                }

                Text { text: i18n.strings["video_zoom"] || "Zoom"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Bold }
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: [{ v: 0.0, l: "Fit" }, { v: 0.25, l: "0.25x" }, { v: 0.5, l: "0.5x" }, { v: 1.0, l: "1.0x" }, { v: 1.5, l: "1.5x" }, { v: 2.0, l: "2.0x" }]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: Math.abs(vlcEngine.zoomScale - modelData.v) < 0.05
                            height: 30; width: zmT.implicitWidth + 20; radius: 7
                            color: sel ? Theme.accent : Theme.bgCard; border.width: 1; border.color: sel ? Theme.accent : Theme.divider
                            Text { id: zmT; anchors.centerIn: parent; text: modelData.l; color: sel ? "#FFFFFF" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setZoomScale(modelData.v) }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // TAB 2: Essential (Rotate/Flip, Sharpen, Deinterlace, Video Track, Teletext)
            ColumnLayout {
                visible: vidFxOverlay.activeTab === 2
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: i18n.strings["video_transform"] || "Rotate / Flip"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    ComboBox {
                        model: ["none", "90", "180", "270", "hflip", "vflip"]
                        currentIndex: Math.max(0, model.indexOf(settingsMgr.values["video_transform"] || "none"))
                        onActivated: (idx) => settingsMgr.set("video_transform", model[idx])
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: i18n.strings["video_sharpen"] || "Sharpen"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    ToggleSwitch { checked: settingsMgr.values["video_sharpen"] === true; onToggled: (v) => settingsMgr.set("video_sharpen", v) }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: i18n.strings["set_deinterlace"] || "Deinterlace"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    ComboBox {
                        model: ["auto", "off", "on"]
                        currentIndex: Math.max(0, model.indexOf(vlcEngine.deinterlaceMode || "auto"))
                        onActivated: (idx) => vlcEngine.setDeinterlaceMode(model[idx])
                    }
                }

                RowLayout {
                    visible: vlcEngine.videoTracks.length > 0
                    Layout.fillWidth: true
                    Text { text: i18n.strings["video_track"] || "Video Track"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    ComboBox {
                        Layout.preferredWidth: 200
                        model: vlcEngine.videoTracks
                        textRole: "name"
                        currentIndex: {
                            for (var i = 0; i < vlcEngine.videoTracks.length; i++) {
                                if (vlcEngine.videoTracks[i].active) return i
                            }
                            return 0
                        }
                        onActivated: (idx) => {
                            if (idx >= 0 && idx < vlcEngine.videoTracks.length)
                                vlcEngine.setVideoTrack(vlcEngine.videoTracks[idx].id)
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: i18n.strings["teletext_page"] || "Teletext Page"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    SpinBox { id: ttSpin; from: 100; to: 899; value: 100 }
                    Rectangle {
                        implicitHeight: 30; implicitWidth: 64; radius: 7; color: Theme.accent
                        Text { anchors.centerIn: parent; text: i18n.strings["apply"] || "Apply"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setTeletextPage(ttSpin.value) }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
