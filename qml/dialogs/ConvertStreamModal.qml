import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: csOverlay
    property bool open: false
    property int activeTab: 0  // 0=Convert/Save, 1=HTTP Stream, 2=Cast (Chromecast)
    property string srcPath: ""
    property string dstPath: ""
    property string profile: "mp4"
    signal closeRequested()

    visible: open
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.56)
    z: 93

    onOpenChanged: {
        if (open) {
            if (!srcPath && vlcEngine.currentPath) srcPath = vlcEngine.currentPath
            if (activeTab === 2) vlcEngine.refreshRenderers()
        }
    }

    MouseArea { anchors.fill: parent; onClicked: csOverlay.closeRequested() }

    Rectangle {
        anchors.centerIn: parent
        width: 560; height: 430
        radius: Theme.radiusModal
        color: Theme.bgModal
        border.width: 1; border.color: Theme.dividerBright
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 14

            RowLayout {
                Layout.fillWidth: true
                VectorIcon { width: 18; height: 18; name: "network"; color: Theme.accent }
                Text { text: (i18n.strings["convert_save"] || "Convert") + " • " + (i18n.strings["stream_output"] || "Stream") + " • Cast"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold; Layout.fillWidth: true }
                IconButton { iconName: "close"; iconSize: 14; onClicked: csOverlay.closeRequested() }
            }

            Rectangle {
                Layout.fillWidth: true; height: 34; radius: 9; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                RowLayout {
                    anchors.fill: parent; anchors.margins: 3; spacing: 4
                    Repeater {
                        model: [
                            { idx: 0, key: "convert_save" },
                            { idx: 1, key: "stream_output" },
                            { idx: 2, key: "cast_to_device" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: csOverlay.activeTab === modelData.idx
                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 7
                            color: sel ? Theme.accent : "transparent"
                            Text { anchors.centerIn: parent; text: i18n.strings[modelData.key] || modelData.key; color: sel ? "#FFFFFF" : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: sel ? Font.DemiBold : Font.Medium; elide: Text.ElideRight }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { csOverlay.activeTab = modelData.idx; if (modelData.idx === 2) vlcEngine.refreshRenderers() }
                            }
                        }
                    }
                }
            }

            // TAB 0: Convert / Save
            ColumnLayout {
                visible: csOverlay.activeTab === 0
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10

                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { Layout.fillWidth: true; text: csOverlay.srcPath || (i18n.strings["source_file"] || "Choose source file..."); color: csOverlay.srcPath ? Theme.textPrimary : Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                    Rectangle {
                        implicitHeight: 30; implicitWidth: 82; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        Text { anchors.centerIn: parent; text: i18n.strings["browse_files"] || "Browse"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { var f = dialogHelper.pickMediaFile(); if (f) csOverlay.srcPath = f } }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { text: i18n.strings["format_profile"] || "Format"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    ComboBox {
                        model: ["mp4", "mkv", "webm", "mp3", "flac", "ogg"]
                        onActivated: (idx) => csOverlay.profile = model[idx]
                    }
                }

                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { Layout.fillWidth: true; text: csOverlay.dstPath || (i18n.strings["output_file"] || "Choose output destination..."); color: csOverlay.dstPath ? Theme.textPrimary : Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                    Rectangle {
                        implicitHeight: 30; implicitWidth: 82; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        Text { anchors.centerIn: parent; text: i18n.strings["save"] || "Save As"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { var f = dialogHelper.pickSaveConvertFile("converted." + csOverlay.profile, csOverlay.profile); if (f) csOverlay.dstPath = f } }
                    }
                }

                // Conversion Progress Bar
                Rectangle {
                    visible: vlcEngine.isConverting || vlcEngine.convertProgress > 0
                    Layout.fillWidth: true; height: 8; radius: 4; color: Theme.bgCard
                    Rectangle { width: parent.width * vlcEngine.convertProgress; height: parent.height; radius: 4; color: Theme.accent }
                }
                Text { visible: vlcEngine.convertStatus.length > 0; text: vlcEngine.convertStatus + " (" + Math.round(vlcEngine.convertProgress * 100) + "%)"; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 11 }

                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: vlcEngine.isConverting
                        implicitHeight: 34; implicitWidth: 96; radius: Theme.radiusPill; color: Theme.danger
                        Text { anchors.centerIn: parent; text: i18n.strings["cancel"] || "Cancel"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.cancelConvert() }
                    }
                    Rectangle {
                        visible: !vlcEngine.isConverting
                        implicitHeight: 34; implicitWidth: scLbl.implicitWidth + 28; radius: Theme.radiusPill; color: Theme.accent
                        Text { id: scLbl; anchors.centerIn: parent; text: i18n.strings["start_convert"] || "Start Conversion"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.startConvert(csOverlay.srcPath, csOverlay.dstPath, csOverlay.profile) }
                    }
                }
            }

            // TAB 1: Stream over HTTP
            ColumnLayout {
                visible: csOverlay.activeTab === 1
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "HTTP Port"; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    SpinBox { id: portSpin; from: 1024; to: 65535; value: 8080 }
                }

                Rectangle {
                    visible: vlcEngine.isStreaming
                    Layout.fillWidth: true; height: 48; radius: 9; color: Theme.accentSoft; border.width: 1; border.color: Theme.accentBorder
                    Text { anchors.centerIn: parent; text: vlcEngine.streamUrl; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
                }

                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitHeight: 36; implicitWidth: stLbl.implicitWidth + 28; radius: Theme.radiusPill
                        color: vlcEngine.isStreaming ? Theme.danger : Theme.accent
                        Text { id: stLbl; anchors.centerIn: parent; text: vlcEngine.isStreaming ? (i18n.strings["stop_stream"] || "Stop Stream") : (i18n.strings["start_stream"] || "Start HTTP Stream"); color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: vlcEngine.isStreaming ? vlcEngine.stopHttpStream() : vlcEngine.startHttpStream(portSpin.value)
                        }
                    }
                }
            }

            // TAB 2: Cast to Device (Chromecast / RendererDiscoverer)
            ColumnLayout {
                visible: csOverlay.activeTab === 2
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: vlcEngine.activeRendererName ? ("Casting: " + vlcEngine.activeRendererName) : (i18n.strings["cast_to_device"] || "Cast to Device"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; Layout.fillWidth: true }
                    Rectangle {
                        visible: vlcEngine.activeRendererName.length > 0
                        implicitHeight: 28; implicitWidth: spcLbl.implicitWidth + 18; radius: 7; color: Theme.danger
                        Text { id: spcLbl; anchors.centerIn: parent; text: i18n.strings["stop_casting"] || "Stop Casting"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.stopCasting() }
                    }
                    IconButton { iconName: "refresh"; iconSize: 14; implicitWidth: 28; implicitHeight: 28; onClicked: vlcEngine.refreshRenderers() }
                }

                Text { visible: vlcEngine.renderers.length === 0; text: i18n.strings["no_renderers"] || "No Chromecast devices found on LAN"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12 }

                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    model: vlcEngine.renderers
                    spacing: 6; clip: true
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width; height: 46; radius: 8
                        color: modelData.active ? Theme.accentSoft : Theme.bgCard
                        border.width: 1; border.color: modelData.active ? Theme.accent : Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                            VectorIcon { width: 16; height: 16; name: "network"; color: Theme.accent }
                            Text { Layout.fillWidth: true; text: modelData.name + " (" + modelData.type + ")"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vlcEngine.castToRenderer(modelData.index) }
                    }
                }
            }
        }
    }
}
