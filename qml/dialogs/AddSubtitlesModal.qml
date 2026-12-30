import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: subOverlay
    property bool open: false
    property int activeSubTab: 0  // 0=Current Media, 1=Batch Folder/Playlist, 2=OpenSubtitles
    property string batchMediaFolder: ""
    property string batchSubFolder: ""
    property string statusTxt: ""

    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 92

    Connections {
        target: subtitlesSvc
        function onStatusMessage(msg) { subOverlay.statusTxt = msg }
        function onBatchCompleted(cnt, msg) { subOverlay.statusTxt = msg }
        function onSubtitleDownloaded(path) {
            vlcEngine.addSubtitleFile(path)
            subOverlay.statusTxt = "Applied: " + path
        }
    }

    MouseArea { anchors.fill: parent; onClicked: subOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 640)
        height: 520
        radius: 14
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "subtitles"; color: Theme.accent }
                Text { text: i18n.strings["add_sub_title"] || "Subtitles"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: subOverlay.closeRequested() }
            }

            // 3 Mode Tabs
            Rectangle {
                Layout.fillWidth: true; height: 36; radius: 10; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                RowLayout {
                    anchors.fill: parent; anchors.margins: 3; spacing: 4
                    Repeater {
                        model: [
                            { idx: 0, key: "add_sub_tab_current" },
                            { idx: 1, key: "add_sub_tab_batch" },
                            { idx: 2, key: "add_sub_tab_online" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: subOverlay.activeSubTab === modelData.idx
                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 7
                            color: sel ? Theme.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: i18n.strings[modelData.key] || modelData.key
                                color: sel ? "#FFFFFF" : Theme.textSecondary
                                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: sel ? Font.DemiBold : Font.Medium
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: subOverlay.activeSubTab = modelData.idx }
                        }
                    }
                }
            }

            // --- TAB 0: Current Media Embedded & Local SRT/VTT/ASS ---
            ColumnLayout {
                visible: subOverlay.activeSubTab === 0
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: i18n.strings["subtitle_track"] || "Embedded & Loaded Tracks"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    Rectangle {
                        implicitHeight: 32; implicitWidth: loadSubLbl.implicitWidth + 24; radius: 8; color: Theme.accent
                        Text { id: loadSubLbl; anchors.centerIn: parent; text: "+ " + (i18n.strings["add_subtitle_file"] || "Load .SRT / .VTT"); color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var f = dialogHelper.pickSubtitleFile()
                                if (f) vlcEngine.addSubtitleFile(f)
                            }
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    model: vlcEngine.subtitleTracks
                    spacing: 6; clip: true
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width; height: 40; radius: 8
                        color: modelData.active ? Theme.accentSoft : Theme.bgCard
                        border.width: 1; border.color: modelData.active ? Theme.accent : Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            Text { Layout.fillWidth: true; text: modelData.name; color: modelData.active ? Theme.accent : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: modelData.active ? Font.DemiBold : Font.Normal }
                            VectorIcon { visible: modelData.active; width: 14; height: 14; name: "check"; color: Theme.accent }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.setSubtitleTrack(modelData.id) }
                    }
                }
            }

            // --- TAB 1: Add Subtitles to Playlist / Folder (Figma ×4 workflow) ---
            ColumnLayout {
                visible: subOverlay.activeSubTab === 1
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12

                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: i18n.strings["sub_batch_desc"] || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }

                Rectangle {
                    Layout.fillWidth: true; height: 52; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 10
                        Text { Layout.fillWidth: true; text: subOverlay.batchMediaFolder || "1. Choose Video Folder..."; color: subOverlay.batchMediaFolder ? Theme.textPrimary : Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                        Rectangle {
                            implicitHeight: 30; implicitWidth: 96; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.dividerBright
                            Text { anchors.centerIn: parent; text: i18n.strings["choose_folder"] || "Choose"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { var d = dialogHelper.pickFolder("Select Video Folder"); if (d) subOverlay.batchMediaFolder = d } }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; height: 52; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 10
                        Text { Layout.fillWidth: true; text: subOverlay.batchSubFolder || "2. Subtitles Folder (optional — defaults to same folder)"; color: subOverlay.batchSubFolder ? Theme.textPrimary : Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                        Rectangle {
                            implicitHeight: 30; implicitWidth: 96; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.dividerBright
                            Text { anchors.centerIn: parent; text: i18n.strings["choose_folder"] || "Choose"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { var d = dialogHelper.pickFolder("Select Subtitles Folder"); if (d) subOverlay.batchSubFolder = d } }
                        }
                    }
                }

                RowLayout {
                    spacing: 10
                    Rectangle {
                        implicitHeight: 36; implicitWidth: mfLbl.implicitWidth + 28; radius: 9; color: Theme.accent
                        Text { id: mfLbl; anchors.centerIn: parent; text: i18n.strings["match_subtitles"] || "Auto-Match Folder"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (subOverlay.batchMediaFolder) {
                                    subtitlesSvc.matchSubtitlesInFolder(subOverlay.batchMediaFolder, subOverlay.batchSubFolder)
                                }
                            }
                        }
                    }
                    Rectangle {
                        implicitHeight: 36; implicitWidth: mpLbl.implicitWidth + 24; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.dividerBright
                        Text { id: mpLbl; anchors.centerIn: parent; text: (i18n.strings["match_current_queue"] || "Match Current Queue") + " (" + vlcEngine.queue.length + ")"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var subDir = subOverlay.batchSubFolder || subOverlay.batchMediaFolder
                                if (subDir && vlcEngine.queue.length > 0) {
                                    var paths = vlcEngine.queue.map(function(q) { return q.path })
                                    subtitlesSvc.matchSubtitlesToPlaylist(paths, subDir)
                                }
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // --- TAB 2: Search OpenSubtitles Online ---
            ColumnLayout {
                visible: subOverlay.activeSubTab === 2
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10

                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 8; color: Theme.bgInput; border.width: 1; border.color: osQuery.activeFocus ? Theme.accent : Theme.divider
                        TextInput {
                            id: osQuery
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true
                            text: vlcEngine.currentTitle || ""
                            Text { visible: !osQuery.text; text: i18n.strings["sub_search_query"] || "Movie or episode name..."; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    ComboBox {
                        id: osLang
                        Layout.preferredWidth: 74
                        model: ["en", "ar", "fr", "es", "de"]
                    }
                    Rectangle {
                        implicitHeight: 36; implicitWidth: osBtn.implicitWidth + 24; radius: 8; color: Theme.accent
                        Text { id: osBtn; anchors.centerIn: parent; text: subtitlesSvc.isBusy ? "..." : (i18n.strings["sub_search_btn"] || "Search"); color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: subtitlesSvc.searchOpenSubtitles(osQuery.text, osLang.currentText, settingsMgr.values["opensubtitles_api_key"] || "", vlcEngine.currentPath)
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    model: subtitlesSvc.searchResults
                    spacing: 6; clip: true
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width; height: 48; radius: 8; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Text { Layout.fillWidth: true; text: modelData.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium; elide: Text.ElideRight }
                                Text { text: modelData.language + " • " + modelData.downloads + " downloads"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            }
                            Rectangle {
                                implicitHeight: 28; implicitWidth: dlLbl.implicitWidth + 18; radius: 7; color: Theme.accent
                                Text { id: dlLbl; anchors.centerIn: parent; text: i18n.strings["sub_download_apply"] || "Apply"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: subtitlesSvc.downloadSubtitle(modelData) }
                            }
                        }
                    }
                }
            }

            // Status bar
            Text {
                visible: subOverlay.statusTxt.length > 0
                Layout.fillWidth: true
                text: subOverlay.statusTxt
                color: Theme.accent
                font.family: Theme.fontFamily; font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }
}
