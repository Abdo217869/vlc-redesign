import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../components"

Rectangle {
    id: libView
    property string section: "home"  // home | videos | music | network | playlists | recents
    property string musicSubTab: "songs"  // songs | albums | artists | genres
    property bool listMode: false

    signal playMedia(string path)
    signal playMediaList(var paths, int startIdx)
    signal openFileClicked()
    signal openNetworkClicked()
    signal newPlaylistClicked()
    signal openSubtitlesBatchClicked()
    signal sectionSelected(string section)
    signal escapePressed()

    color: Theme.bgMain

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // --- Figma library sidebar: 200px, 47px rows ---
        Rectangle {
            Layout.preferredWidth: 200
            Layout.fillHeight: true
            color: Theme.bgSidebar
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 14
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 2
                Repeater {
                    model: [
                        { id: "player",    key: "nav_player",    icon: "play" },
                        { id: "home",      key: "nav_home",      icon: "home" },
                        { id: "videos",    key: "nav_videos",    icon: "video" },
                        { id: "music",     key: "nav_music",     icon: "music" },
                        { id: "network",   key: "nav_network",   icon: "network" },
                        { id: "playlists", key: "nav_playlists", icon: "playlist" },
                        { id: "recents",   key: "nav_recents",   icon: "history" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        property bool sel: libView.section === modelData.id
                        Layout.fillWidth: true
                        height: 47
                        radius: 10
                        color: sel ? Theme.accentSoft : (sbMa.containsMouse ? Qt.rgba(1,1,1,0.06) : "transparent")
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            spacing: 12
                            VectorIcon { width: 17; height: 17; name: modelData.icon; color: sel ? Theme.accent : Theme.textSecondary }
                            Text {
                                text: i18n.strings[modelData.key] || modelData.id
                                color: sel ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontFamily; font.pixelSize: 13
                                font.weight: sel ? Font.DemiBold : Font.Medium
                            }
                            Item { Layout.fillWidth: true }
                        }
                        MouseArea { id: sbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: libView.sectionSelected(modelData.id) }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.margins: 22
        spacing: 16

        // --- Header Toolbar: Section Title, Search, Sort, View Toggle, Add Folder ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: {
                    if (libView.section === "home") return i18n.strings["nav_home"] || "Home"
                    if (libView.section === "videos") return i18n.strings["nav_videos"] || "Videos"
                    if (libView.section === "music") return i18n.strings["nav_music"] || "Music"
                    if (libView.section === "network") return i18n.strings["nav_network"] || "Network"
                    if (libView.section === "playlists") return i18n.strings["nav_playlists"] || "Playlists"
                    return i18n.strings["nav_recents"] || "Recents"
                }
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 20
                font.weight: Font.Bold
            }

            // Music sub-tab pills (Songs / Albums / Artists / Genres)
            Rectangle {
                visible: libView.section === "music"
                radius: Theme.radiusPill
                color: Theme.bgCard
                border.width: 1; border.color: Theme.divider
                implicitHeight: 32
                implicitWidth: mSubRow.implicitWidth + 8

                Row {
                    id: mSubRow
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: [
                            { id: "songs",   key: "songs" },
                            { id: "albums",  key: "albums" },
                            { id: "artists", key: "artists" },
                            { id: "genres",  key: "genres" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            property bool sel: libView.musicSubTab === modelData.id
                            height: 24; width: msLbl.implicitWidth + 20; radius: Theme.radiusPill
                            color: sel ? Theme.accent : "transparent"
                            Text {
                                id: msLbl; anchors.centerIn: parent
                                text: i18n.strings[modelData.key] || modelData.id
                                color: sel ? "#FFFFFF" : Theme.textSecondary
                                font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: sel ? Font.DemiBold : Font.Medium
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: libView.musicSubTab = modelData.id }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Search Input
            Rectangle {
                visible: libView.section === "videos" || libView.section === "music" || libView.section === "home"
                Layout.preferredWidth: 250
                height: 34
                radius: Theme.radiusPill
                color: Theme.bgInput
                border.width: 1
                border.color: searchField.activeFocus ? Theme.accent : Theme.divider

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 10
                    spacing: 6
                    VectorIcon { width: 14; height: 14; name: "search"; color: Theme.textMuted }
                    TextInput {
                        id: searchField
                        Layout.fillWidth: true
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        text: libraryMgr.searchQuery
                        onTextChanged: libraryMgr.searchQuery = text
                        Keys.onEscapePressed: { searchField.focus = false; libView.escapePressed() }

                        Text {
                            visible: !searchField.text
                            text: i18n.strings["search_placeholder"] || "Search media..."
                            color: Theme.textMuted
                            font.family: Theme.fontFamily; font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // Sort selector
            ComboBox {
                visible: libView.section === "videos" || libView.section === "music"
                Layout.preferredWidth: 135
                model: [
                    i18n.strings["sort_date"] || "Date Added",
                    i18n.strings["sort_title"] || "Title",
                    i18n.strings["sort_duration"] || "Duration",
                    i18n.strings["sort_recent"] || "Last Played"
                ]
                onActivated: (idx) => {
                    var keys = ["date", "title", "duration", "recent"]
                    libraryMgr.sortBy = keys[idx] || "date"
                }
            }

            // Contextual primary CTA button (respects dlna_enabled when on network tab)
            Rectangle {
                visible: !(libView.section === "network" && settingsMgr.values["dlna_enabled"] === false)
                implicitHeight: 34
                implicitWidth: ctaRow.implicitWidth + 24
                radius: Theme.radiusPill
                color: ctaMa.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent

                Row {
                    id: ctaRow
                    anchors.centerIn: parent
                    spacing: 6
                    VectorIcon {
                        width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter; color: "#FFFFFF"
                        name: libView.section === "playlists" ? "plus" : (libView.section === "network" ? "refresh" : "folder")
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                        text: {
                            if (libView.section === "playlists") return i18n.strings["new_playlist"] || "New Playlist"
                            if (libView.section === "network") return i18n.strings["discover_devices"] || "Scan Network"
                            if (libView.section === "recents") return i18n.strings["clear_history"] || "Clear History"
                            return i18n.strings["scan_folder"] || "Add Media Folder"
                        }
                    }
                }
                MouseArea {
                    id: ctaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (libView.section === "playlists") {
                            libView.newPlaylistClicked()
                        } else if (libView.section === "network") {
                            networkSvc.discoverDlnaDevices()
                        } else if (libView.section === "recents") {
                            libraryMgr.clearHistory()
                        } else {
                            var dir = dialogHelper.pickFolder(i18n.strings["scan_folder"] || "Add Media Folder")
                            if (dir) {
                                settingsMgr.addWatchedFolder(dir)
                                libraryMgr.scanFolders([dir])
                            }
                        }
                    }
                }
            }
        }

        // --- Scrollable Main Body ---
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: bodyCol.implicitHeight + 40
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: bodyCol
                width: parent.width
                spacing: 22

                // ==================== HOME ====================
                ColumnLayout {
                    visible: libView.section === "home"
                    width: parent.width
                    spacing: 20

                    // Quick Actions Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Repeater {
                            model: [
                                { icon: "folder",   key: "open_file",    act: "file" },
                                { icon: "network",  key: "open_network", act: "net" },
                                { icon: "playlist", key: "new_playlist", act: "pl" },
                                { icon: "subtitles", key: "add_subtitles_batch", act: "sub" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 64
                                radius: Theme.radiusCard
                                color: qaMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                                border.width: 1; border.color: qaMa.containsMouse ? Theme.accentBorder : Theme.divider

                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 14; spacing: 12
                                    Rectangle {
                                        width: 36; height: 36; radius: 10; color: Theme.accentSoft
                                        VectorIcon { anchors.centerIn: parent; width: 17; height: 17; name: modelData.icon; color: Theme.accent }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: i18n.strings[modelData.key] || modelData.key
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    id: qaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.act === "file") libView.openFileClicked()
                                        else if (modelData.act === "net") libView.openNetworkClicked()
                                        else if (modelData.act === "pl") libView.newPlaylistClicked()
                                        else if (modelData.act === "sub") libView.openSubtitlesBatchClicked()
                                    }
                                }
                            }
                        }
                    }

                    // Continue Watching
                    ColumnLayout {
                        visible: libraryMgr.continueWatching.length > 0
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: i18n.strings["continue_watching"] || "Continue Watching"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 14
                            Repeater {
                                model: libraryMgr.continueWatching
                                delegate: MediaCard {
                                    required property var modelData
                                    itemData: modelData
                                    onPlayClicked: (p) => libView.playMedia(p)
                                    onQueueClicked: (p) => vlcEngine.addToQueue(p)
                                }
                            }
                        }
                    }

                    // Recently Added
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: i18n.strings["recently_added"] || "Recently Added"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.Bold }

                        Rectangle {
                            visible: libraryMgr.recentlyAdded.length === 0
                            Layout.fillWidth: true
                            height: 150
                            radius: Theme.radiusCard
                            color: Theme.bgCard
                            border.width: 1; border.color: Theme.divider
                            Column {
                                anchors.centerIn: parent; spacing: 6
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.strings["empty_library_title"] || "Your library is empty"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.strings["empty_library_desc"] || "Add a folder or drag files into VLC."; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 14
                            Repeater {
                                model: libraryMgr.recentlyAdded
                                delegate: MediaCard {
                                    required property var modelData
                                    itemData: modelData
                                    squareThumb: modelData.media_type === "audio"
                                    onPlayClicked: (p) => libView.playMedia(p)
                                    onQueueClicked: (p) => vlcEngine.addToQueue(p)
                                }
                            }
                        }
                    }
                }

                // ==================== VIDEOS ====================
                ColumnLayout {
                    visible: libView.section === "videos"
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        visible: libraryMgr.videos.length === 0
                        Layout.fillWidth: true; height: 180; radius: Theme.radiusCard; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        Column {
                            anchors.centerIn: parent; spacing: 8
                            VectorIcon { anchors.horizontalCenter: parent.horizontalCenter; width: 32; height: 32; name: "video"; color: Theme.textMuted }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.strings["empty_library_title"] || "No videos indexed"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.strings["empty_library_desc"] || "Click Add Media Folder to scan your videos."; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 14
                        Repeater {
                            model: libraryMgr.videos
                            delegate: MediaCard {
                                required property var modelData
                                itemData: modelData
                                onPlayClicked: (p) => libView.playMedia(p)
                                onQueueClicked: (p) => vlcEngine.addToQueue(p)
                            }
                        }
                    }
                }

                // ==================== MUSIC (Songs / Albums / Artists / Genres) ====================
                ColumnLayout {
                    visible: libView.section === "music"
                    width: parent.width
                    spacing: 12

                    // Songs list
                    ColumnLayout {
                        visible: libView.musicSubTab === "songs"
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            visible: libraryMgr.songs.length === 0
                            text: i18n.strings["empty_library_desc"] || "Add your Music folder to populate Songs, Albums, Artists, and Genres."
                            color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13
                        }

                        Repeater {
                            model: libraryMgr.songs
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                height: 52
                                radius: 10
                                color: sRowMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                                border.width: 1; border.color: Theme.divider

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 12
                                    Rectangle {
                                        width: 36; height: 36; radius: 7; color: Theme.accentSoft; clip: true
                                        Image { anchors.fill: parent; visible: (modelData.thumb_url || "").length > 0; source: modelData.thumb_url || ""; fillMode: Image.PreserveAspectCrop }
                                        VectorIcon { anchors.centerIn: parent; visible: (modelData.thumb_url || "").length === 0; width: 16; height: 16; name: "music"; color: Theme.accent }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: modelData.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: [modelData.artist || "Unknown Artist", modelData.album || "Single"].join(" • "); color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                    Text { text: modelData.genre || ""; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                    Text { text: modelData.duration_str || ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                    IconButton { iconName: "plus"; iconSize: 13; implicitWidth: 28; implicitHeight: 28; tooltipText: i18n.strings["add_to_queue"] || "Add to Queue"; onClicked: vlcEngine.addToQueue(modelData.path) }
                                }
                                MouseArea {
                                    id: sRowMa; anchors.fill: parent; anchors.rightMargin: 42; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var paths = libraryMgr.songs.map(function(x) { return x.path })
                                        libView.playMediaList(paths, index)
                                    }
                                }
                            }
                        }
                    }

                    // Albums / Artists / Genres card grids
                    Flow {
                        visible: libView.musicSubTab !== "songs"
                        Layout.fillWidth: true
                        spacing: 14
                        Repeater {
                            model: libView.musicSubTab === "albums" ? libraryMgr.albums : (libView.musicSubTab === "artists" ? libraryMgr.artists : libraryMgr.genres)
                            delegate: Rectangle {
                                required property var modelData
                                width: 196; height: 220; radius: Theme.radiusCard
                                color: grpMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                                border.width: 1; border.color: grpMa.containsMouse ? Theme.accentBorder : Theme.divider

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 8
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 145
                                        radius: libView.musicSubTab === "artists" ? 72 : 10
                                        color: Theme.accentSoft; clip: true
                                        Image { anchors.fill: parent; visible: (modelData.thumb_url || "").length > 0; source: modelData.thumb_url || ""; fillMode: Image.PreserveAspectCrop }
                                        VectorIcon { anchors.centerIn: parent; visible: (modelData.thumb_url || "").length === 0; width: 32; height: 32; name: "music"; color: Theme.accent }
                                    }
                                    Text { Layout.fillWidth: true; text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                    Text { Layout.fillWidth: true; text: modelData.count + " " + (i18n.strings["items_count"] || "tracks"); color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                }
                                MouseArea {
                                    id: grpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var paths = (modelData.tracks || []).map(function(t) { return t.path })
                                        if (paths.length > 0) libView.playMediaList(paths, 0)
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== NETWORK (SMB / DLNA / Saved Streams) ====================
                ColumnLayout {
                    visible: libView.section === "network"
                    width: parent.width
                    spacing: 18

                    // SMB Share Connector (shown when smb_enabled is true)
                    Rectangle {
                        visible: settingsMgr.values["smb_enabled"] !== false
                        Layout.fillWidth: true
                        height: 68; radius: Theme.radiusCard; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 14; spacing: 10
                            VectorIcon { width: 18; height: 18; name: "folder"; color: Theme.accent }
                            Rectangle {
                                Layout.fillWidth: true; height: 36; radius: 8; color: Theme.bgInput; border.width: 1; border.color: smbInput.activeFocus ? Theme.accent : Theme.divider
                                TextInput {
                                    id: smbInput
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; selectByMouse: true
                                    Keys.onEscapePressed: { smbInput.focus = false; libView.escapePressed() }
                                    Text { visible: !smbInput.text; text: "\\\\NAS-SERVER\\Movies  or  smb://192.168.1.10/Media"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                            Rectangle {
                                implicitHeight: 36; implicitWidth: smbBtnLbl.implicitWidth + 24; radius: 8; color: Theme.accent
                                Text { id: smbBtnLbl; anchors.centerIn: parent; text: i18n.strings["add_smb_share"] || "Browse SMB"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: networkSvc.browseSmbShare(smbInput.text) }
                            }
                            Rectangle {
                                implicitHeight: 36; implicitWidth: urlBtnLbl.implicitWidth + 22; radius: 8; color: Theme.bgElevated; border.width: 1; border.color: Theme.dividerBright
                                Text { id: urlBtnLbl; anchors.centerIn: parent; text: i18n.strings["open_network"] || "Open URL"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: libView.openNetworkClicked() }
                            }
                        }
                    }

                    // SMB Browse Results
                    ColumnLayout {
                        visible: settingsMgr.values["smb_enabled"] !== false && networkSvc.smbItems.length > 0
                        Layout.fillWidth: true; spacing: 6
                        Text { text: "SMB: " + networkSvc.currentSmbPath; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Repeater {
                            model: networkSvc.smbItems
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 42; radius: 8; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                    VectorIcon { width: 15; height: 15; name: modelData.is_dir ? "folder" : (modelData.media_type === "audio" ? "music" : "video"); color: Theme.accent }
                                    Text { Layout.fillWidth: true; text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.is_dir) networkSvc.browseSmbShare(modelData.path)
                                        else libView.playMedia(modelData.path)
                                    }
                                }
                            }
                        }
                    }

                    // Discovered DLNA / UPnP Devices + Real ContentDirectory Browser
                    ColumnLayout {
                        visible: settingsMgr.values["dlna_enabled"] !== false
                        Layout.fillWidth: true; spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: i18n.strings["local_network"] || "Local Network (DLNA / UPnP)"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold; Layout.fillWidth: true }
                            Rectangle {
                                visible: networkSvc.dlnaBreadcrumbs.length > 0
                                implicitHeight: 28; implicitWidth: backDlnaLbl.implicitWidth + 20; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                Text { id: backDlnaLbl; anchors.centerIn: parent; text: i18n.strings["back_to_devices"] || "Back to Devices"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: networkSvc.clearDlnaBrowser() }
                            }
                        }

                        // DLNA Breadcrumbs
                        Flow {
                            visible: networkSvc.dlnaBreadcrumbs.length > 0
                            Layout.fillWidth: true; spacing: 6
                            Repeater {
                                model: networkSvc.dlnaBreadcrumbs
                                delegate: Rectangle {
                                    required property var modelData
                                    height: 26; width: bcTxt.implicitWidth + 18; radius: 6; color: Theme.accentSoft
                                    Text { id: bcTxt; anchors.centerIn: parent; text: modelData.title; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: networkSvc.browseDlna(modelData.control_url, modelData.id, modelData.title) }
                                }
                            }
                        }

                        // DLNA Browse Items
                        Repeater {
                            model: networkSvc.dlnaItems
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 42; radius: 8; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                    VectorIcon { width: 15; height: 15; name: modelData.is_dir ? "folder" : (modelData.media_type === "audio" ? "music" : "video"); color: Theme.accent }
                                    Text { Layout.fillWidth: true; text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                                    Text { visible: (modelData.duration || "").length > 0; text: modelData.duration || ""; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.is_dir) networkSvc.browseDlna(modelData.control_url, modelData.id, modelData.name)
                                        else if (modelData.url) libView.playMedia(modelData.url)
                                    }
                                }
                            }
                        }

                        Text {
                            visible: networkSvc.discoveredDevices.length === 0 && networkSvc.dlnaBreadcrumbs.length === 0
                            text: networkSvc.isScanning ? (i18n.strings["scanning_lan"] || "Scanning LAN...") : (i18n.strings["no_devices_found"] || "No DLNA devices found yet.")
                            color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                        }
                        Repeater {
                            model: networkSvc.dlnaBreadcrumbs.length === 0 ? networkSvc.discoveredDevices : []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 52; radius: 10; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                                    VectorIcon { width: 18; height: 18; name: "network"; color: Theme.accent }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text { text: modelData.protocol + " • " + modelData.ip + " • " + modelData.manufacturer; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: networkSvc.browseDlna(modelData.control_url || "", "0", modelData.name)
                                }
                            }
                        }
                    }

                    // Internet Radio (Icecast via real libVLC MediaDiscoverer)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: i18n.strings["internet_radio"] || "Internet Radio (Icecast)"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold; Layout.fillWidth: true }
                            Rectangle {
                                implicitHeight: 28; implicitWidth: radBtn.implicitWidth + 20; radius: 7; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                Text { id: radBtn; anchors.centerIn: parent; text: i18n.strings["load_radio"] || "Load Icecast Radio"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: networkSvc.discoverIcecastRadio() }
                            }
                        }
                        Repeater {
                            model: networkSvc.radioItems
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 42; radius: 8; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                    VectorIcon { width: 15; height: 15; name: "music"; color: Theme.accent }
                                    Text { Layout.fillWidth: true; text: modelData.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; elide: Text.ElideRight }
                                    Text { text: modelData.genre || ""; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: libView.playMedia(modelData.url) }
                            }
                        }
                    }

                    // Saved & Recent Streams
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: i18n.strings["saved_streams"] || "Saved & Recent Streams"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
                        Repeater {
                            model: libraryMgr.networkStreams
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true; height: 52; radius: 10; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 10; spacing: 10
                                    Rectangle {
                                        radius: 6; color: Theme.accentSoft; implicitHeight: 24; implicitWidth: pTxt.implicitWidth + 12
                                        Text { id: pTxt; anchors.centerIn: parent; text: modelData.protocol; color: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Bold }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: modelData.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: modelData.url; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11; elide: Text.ElideMiddle; Layout.fillWidth: true }
                                    }
                                    IconButton { iconName: "play"; iconSize: 14; accentFill: true; circular: true; implicitWidth: 30; implicitHeight: 30; onClicked: libView.playMedia(modelData.url) }
                                    IconButton { iconName: "trash"; iconSize: 14; implicitWidth: 28; implicitHeight: 28; onClicked: libraryMgr.removeNetworkStream(modelData.id) }
                                }
                            }
                        }
                    }
                }

                // ==================== PLAYLISTS ====================
                ColumnLayout {
                    visible: libView.section === "playlists"
                    width: parent.width
                    spacing: 12

                    Rectangle {
                        visible: libraryMgr.playlists.length === 0
                        Layout.fillWidth: true; height: 150; radius: Theme.radiusCard; color: Theme.bgCard; border.width: 1; border.color: Theme.divider
                        Column {
                            anchors.centerIn: parent; spacing: 6
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.strings["create_first_playlist"] || "Create your first playlist"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: i18n.strings["group_media_hint"] || "Group movies, episodes, or music tracks together."; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 14
                        Repeater {
                            model: libraryMgr.playlists
                            delegate: Rectangle {
                                required property var modelData
                                width: 260; height: 162; radius: Theme.radiusCard
                                color: plCardMa.containsMouse ? Theme.bgCardHover : Theme.bgCard
                                border.width: 1; border.color: plCardMa.containsMouse ? Theme.accentBorder : Theme.divider

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 14; spacing: 8
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Rectangle {
                                            width: 40; height: 40; radius: 10
                                            color: modelData.accent_color || Theme.accent
                                            VectorIcon { anchors.centerIn: parent; width: 18; height: 18; name: "playlist"; color: "#FFFFFF" }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true; spacing: 1
                                            Text { text: modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold; elide: Text.ElideRight; Layout.fillWidth: true }
                                            Text { text: modelData.count + " " + (i18n.strings["items_count"] || "items"); color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                        }
                                        IconButton { iconName: "trash"; iconSize: 14; implicitWidth: 28; implicitHeight: 28; onClicked: libraryMgr.deletePlaylist(modelData.id) }
                                    }
                                    Text {
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        text: modelData.description || "Custom VLC Playlist"
                                        color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; wrapMode: Text.WordWrap; elide: Text.ElideRight
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        Rectangle {
                                            Layout.fillWidth: true; height: 30; radius: 8; color: Theme.accent
                                            Text { anchors.centerIn: parent; text: i18n.strings["play"] || "Play"; color: "#FFFFFF"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    var paths = (modelData.items || []).map(function(i) { return i.path })
                                                    if (paths.length > 0) libView.playMediaList(paths, 0)
                                                }
                                            }
                                        }
                                        IconButton {
                                            iconName: "subtitles"; iconSize: 14; implicitWidth: 30; implicitHeight: 30
                                            tooltipText: i18n.strings["add_subtitles_batch"] || "Add Subtitles"
                                            onClicked: libView.openSubtitlesBatchClicked()
                                        }
                                        IconButton {
                                            iconName: "folder"; iconSize: 14; implicitWidth: 30; implicitHeight: 30
                                            tooltipText: i18n.strings["export_playlist"] || "Export Playlist"
                                            onClicked: {
                                                var target = dialogHelper.pickSavePlaylistFile((modelData.name || "playlist") + ".m3u8")
                                                if (target) libraryMgr.exportPlaylist(modelData.id, target)
                                            }
                                        }
                                    }
                                }
                                MouseArea { id: plCardMa; anchors.fill: parent; hoverEnabled: true; z: -1 }
                            }
                        }
                    }
                }

                // ==================== RECENTS ====================
                ColumnLayout {
                    visible: libView.section === "recents"
                    width: parent.width
                    spacing: 8

                    Text {
                        visible: libraryMgr.recents.length === 0
                        text: i18n.strings["no_history_yet"] || "No playback history yet."
                        color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13
                    }

                    Flow {
                        width: parent.width
                        spacing: 14
                        Repeater {
                            model: libraryMgr.recents
                            delegate: MediaCard {
                                required property var modelData
                                itemData: modelData
                                onPlayClicked: (p) => libView.playMedia(p)
                                onQueueClicked: (p) => vlcEngine.addToQueue(p)
                            }
                        }
                    }
                }
            }
        }
    }
    }
}
