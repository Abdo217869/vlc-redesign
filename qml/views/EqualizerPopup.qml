import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: eqPopup
    property bool open: false
    signal closeRequested()

    visible: open
    width: 600
    height: 495
    radius: Theme.radiusModal
    color: Theme.bgModal
    border.width: 1
    border.color: Theme.dividerBright

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            VectorIcon { name: "equalizer"; width: 18; height: 18; color: Theme.accent }
            Text {
                text: i18n.strings["equalizer"] || "Graphic Equalizer"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                Layout.fillWidth: true
            }

            Text {
                text: i18n.strings["eq_enable"] || "Enable"
                color: Theme.textSecondary
                font.family: Theme.fontFamily; font.pixelSize: 12
            }
            ToggleSwitch {
                checked: vlcEngine.eqEnabled
                onToggled: (v) => vlcEngine.setEqEnabled(v)
            }

            IconButton {
                iconName: "close"
                iconSize: 14
                implicitWidth: 28; implicitHeight: 28
                onClicked: eqPopup.closeRequested()
            }
        }

        // Preset selector + Reset + Audio Track
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ComboBox {
                id: presetCombo
                Layout.preferredWidth: 165
                model: vlcEngine.eqPresets
                currentIndex: vlcEngine.eqPresetIndex
                onActivated: (idx) => vlcEngine.applyEqPresetIndex(idx)
            }

            Rectangle {
                implicitHeight: 32; implicitWidth: rstLbl.implicitWidth + 20; radius: 8
                color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                Text { id: rstLbl; anchors.centerIn: parent; text: i18n.strings["reset"] || "Reset"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.resetEqualizer() }
            }

            Item { Layout.fillWidth: true }

            // Audio Track Selector
            Text {
                visible: vlcEngine.audioTracks.length > 0
                text: i18n.strings["audio_track"] || "Audio Track"
                color: Theme.textSecondary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            ComboBox {
                visible: vlcEngine.audioTracks.length > 0
                Layout.preferredWidth: 160
                model: vlcEngine.audioTracks
                textRole: "name"
                currentIndex: {
                    for (var i = 0; i < vlcEngine.audioTracks.length; i++) {
                        if (vlcEngine.audioTracks[i].active) return i
                    }
                    return 0
                }
                onActivated: (idx) => {
                    if (idx >= 0 && idx < vlcEngine.audioTracks.length) {
                        vlcEngine.setAudioTrack(vlcEngine.audioTracks[idx].id)
                    }
                }
            }
        }

        // 10-Band Vertical Equalizer + Preamp
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: Theme.bgCard
            border.width: 1; border.color: Theme.divider
            opacity: vlcEngine.eqEnabled ? 1.0 : 0.45

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6
                LayoutMirroring.enabled: false

                // Preamp column
                ColumnLayout {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 42
                    spacing: 4

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: vlcEngine.eqPreamp.toFixed(0) + "dB"
                        color: Theme.accent
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                    }
                    Slider {
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignHCenter
                        orientation: Qt.Vertical
                        from: -20; to: 20
                        value: vlcEngine.eqPreamp
                        onMoved: vlcEngine.setEqPreamp(value)
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Pre"
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                    }
                }

                Rectangle { Layout.fillHeight: true; width: 1; color: Theme.divider }

                // 10 Frequency Bands
                Repeater {
                    model: 10
                    delegate: ColumnLayout {
                        required property int index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 4

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: (vlcEngine.eqBands[index] || 0).toFixed(0)
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                        Slider {
                            Layout.fillHeight: true
                            Layout.alignment: Qt.AlignHCenter
                            orientation: Qt.Vertical
                            from: -20; to: 20
                            value: vlcEngine.eqBands[index] || 0
                            onMoved: vlcEngine.setEqBand(index, value)
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: vlcEngine.eqBandLabels[index] || ""
                            color: Theme.textMuted
                            font.family: Theme.fontFamily; font.pixelSize: 9
                        }
                    }
                }
            }
        }

        // Audio Output Device, Stereo Mode, Compressor & Spatializer (Figma Audio effects)
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ComboBox {
                Layout.fillWidth: true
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

            ComboBox {
                Layout.preferredWidth: 120
                model: ["stereo", "mono", "left", "right", "reverse", "dolby"]
                currentIndex: Math.max(0, model.indexOf(vlcEngine.audioChannelMode || "stereo"))
                onActivated: (idx) => vlcEngine.setAudioChannelMode(model[idx])
            }

            Text { text: i18n.strings["audio_compressor"] || "Compressor"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            ToggleSwitch { checked: settingsMgr.values["audio_compressor"] === true; onToggled: (v) => settingsMgr.set("audio_compressor", v) }

            Text { text: i18n.strings["audio_spatializer"] || "Spatializer"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            ToggleSwitch { checked: settingsMgr.values["audio_spatializer"] === true; onToggled: (v) => settingsMgr.set("audio_spatializer", v) }
        }

        // Audio & Subtitle Sync Delay Sliders with ±50ms buttons & Reset
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Text { text: i18n.strings["audio_delay"] || "Audio"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                Rectangle {
                    width: 24; height: 22; radius: 5; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { anchors.centerIn: parent; text: "-"; color: Theme.textPrimary; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.adjustAudioDelayMs(-50) }
                }
                StyledSlider {
                    Layout.fillWidth: true
                    from: -2000; to: 2000
                    value: vlcEngine.audioDelayMs
                    onMoved: (v) => vlcEngine.setAudioDelayMs(Math.round(v / 50) * 50)
                }
                Rectangle {
                    width: 24; height: 22; radius: 5; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { anchors.centerIn: parent; text: "+"; color: Theme.textPrimary; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.adjustAudioDelayMs(50) }
                }
                Text { text: vlcEngine.audioDelayMs + "ms"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 10; Layout.preferredWidth: 44 }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Text { text: i18n.strings["subtitle_delay"] || "Sub"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                Rectangle {
                    width: 24; height: 22; radius: 5; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { anchors.centerIn: parent; text: "-"; color: Theme.textPrimary; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.adjustSubtitleDelayMs(-50) }
                }
                StyledSlider {
                    Layout.fillWidth: true
                    from: -2000; to: 2000
                    value: vlcEngine.subtitleDelayMs
                    onMoved: (v) => vlcEngine.setSubtitleDelayMs(Math.round(v / 50) * 50)
                }
                Rectangle {
                    width: 24; height: 22; radius: 5; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    Text { anchors.centerIn: parent; text: "+"; color: Theme.textPrimary; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.adjustSubtitleDelayMs(50) }
                }
                Text { text: vlcEngine.subtitleDelayMs + "ms"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 10; Layout.preferredWidth: 44 }
            }

            Rectangle {
                implicitHeight: 24; implicitWidth: rstSync.implicitWidth + 14; radius: 6; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                Text { id: rstSync; anchors.centerIn: parent; text: i18n.strings["reset"] || "Reset"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.resetTrackSync() }
            }
        }
    }
}
