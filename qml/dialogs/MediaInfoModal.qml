import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: infoOverlay
    property bool open: false
    property int activeTab: 0  // 0=General, 1=Codecs, 2=Stats
    property var infoData: ({ general: {}, codecs: [], stats: {} })
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    function refreshInfo() {
        infoData = vlcEngine.getMediaInfo()
        if (activeTab === 0) {
            fTitle.text = infoData.general.title || ""
            fArtist.text = infoData.general.artist || ""
            fAlbum.text = infoData.general.album || ""
            fDate.text = infoData.general.date || ""
            fGenre.text = infoData.general.genre || ""
            fDesc.text = infoData.general.description || ""
        }
    }

    onOpenChanged: if (open) refreshInfo()

    Timer {
        interval: 1000
        repeat: true
        running: infoOverlay.open && infoOverlay.activeTab === 2
        onTriggered: infoOverlay.infoData = vlcEngine.getMediaInfo()
    }

    MouseArea { anchors.fill: parent; onClicked: infoOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 620; height: 500
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "info"; color: Theme.accent }
                Text { text: i18n.strings["media_info"] || "Media Information"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: infoOverlay.closeRequested() }
            }

            // 3 Tabs: General / Codec Details / Statistics
            Rectangle {
                Layout.fillWidth: true; height: 34; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                RowLayout {
                    anchors.fill: parent; anchors.margins: 3; spacing: 4
                    Repeater {
                        model: [
                            { idx: 0, key: "tab_general_info" },
                            { idx: 1, key: "tab_codec_info" },
                            { idx: 2, key: "tab_stats_info" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: infoOverlay.activeTab === modelData.idx
                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 7
                            color: sel ? Theme.accent : "transparent"
                            Text { anchors.centerIn: parent; text: i18n.strings[modelData.key] || modelData.key; color: sel ? "#FFFFFF" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: sel ? Font.DemiBold : Font.Medium }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { infoOverlay.activeTab = modelData.idx; infoOverlay.infoData = vlcEngine.getMediaInfo() }
                            }
                        }
                    }
                }
            }

            // TAB 0: General editable metadata
            ColumnLayout {
                visible: infoOverlay.activeTab === 0
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8

                GridLayout {
                    Layout.fillWidth: true; columns: 2; columnSpacing: 10; rowSpacing: 8
                    Text { text: "Title"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Rectangle { Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; TextInput { id: fTitle; anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true } }

                    Text { text: "Artist"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Rectangle { Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; TextInput { id: fArtist; anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true } }

                    Text { text: "Album"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Rectangle { Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; TextInput { id: fAlbum; anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true } }

                    Text { text: "Date"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Rectangle { Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; TextInput { id: fDate; anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true } }

                    Text { text: "Genre"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Rectangle { Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; TextInput { id: fGenre; anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true } }

                    Text { text: "Description"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    Rectangle { Layout.fillWidth: true; height: 32; radius: 7; color: Theme.bgInput; border.width: 1; border.color: Theme.divider; TextInput { id: fDesc; anchors.fill: parent; anchors.margins: 8; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true } }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Location: " + (infoOverlay.infoData.general.url || "")
                    color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideMiddle
                }

                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitHeight: 34; implicitWidth: svLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.accent
                        Text { id: svLbl; anchors.centerIn: parent; text: i18n.strings["save"] || "Save"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.saveMediaMeta(fTitle.text, fArtist.text, fAlbum.text, fDate.text, fGenre.text, fDesc.text) }
                    }
                }
            }

            // TAB 1: Real Codec Tracks from libvlc_media_tracks_get
            ListView {
                visible: infoOverlay.activeTab === 1
                Layout.fillWidth: true; Layout.fillHeight: true
                model: infoOverlay.infoData.codecs || []
                spacing: 8; clip: true
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 64; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "Stream " + modelData.stream + " • " + modelData.type; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; Layout.fillWidth: true }
                            Text { text: modelData.codec || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        }
                        Text {
                            text: [modelData.details, modelData.bitrate > 0 ? Math.round(modelData.bitrate / 1000) + " kbps" : "", modelData.language].filter(Boolean).join("  •  ")
                            color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
                        }
                    }
                }
            }

            // TAB 2: Real Live Statistics (1s refresh)
            ColumnLayout {
                visible: infoOverlay.activeTab === 2
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
                Repeater {
                    model: [
                        { k: "Read Bytes",          v: Math.round((infoOverlay.infoData.stats.read_bytes || 0) / 1024) + " KB" },
                        { k: "Input Bitrate",       v: (infoOverlay.infoData.stats.input_bitrate || 0) + " kb/s" },
                        { k: "Demux Bitrate",       v: (infoOverlay.infoData.stats.demux_bitrate || 0) + " kb/s" },
                        { k: "Video Decoded",       v: (infoOverlay.infoData.stats.decoded_video || 0) + " blocks" },
                        { k: "Frames Displayed",    v: (infoOverlay.infoData.stats.displayed_pictures || 0) + "" },
                        { k: "Frames Lost",         v: (infoOverlay.infoData.stats.lost_pictures || 0) + "" },
                        { k: "Audio Played / Lost", v: (infoOverlay.infoData.stats.played_abuffers || 0) + " / " + (infoOverlay.infoData.stats.lost_abuffers || 0) }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true; height: 36; radius: 8; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            Text { text: modelData.k; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                            Text { text: modelData.v; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
