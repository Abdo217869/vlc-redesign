import QtQuick

Item {
    id: root
    property string name: "play"
    property color color: "#F5F5F7"
    property real strokeWidth: 2.2
    property bool filled: false

    implicitWidth: 18
    implicitHeight: 18
    width: 18
    height: 18

    function hexColor(c) {
        var r = Math.round(c.r * 255)
        var g = Math.round(c.g * 255)
        var b = Math.round(c.b * 255)
        function h(v) { return (v < 16 ? "0" : "") + v.toString(16) }
        return "#" + h(r) + h(g) + h(b)
    }

    function buildSvg(n, col, sw, fillFlag) {
        var body = ""
        var s = "stroke='" + col + "' stroke-width='" + sw + "' stroke-linecap='round' stroke-linejoin='round' fill='none'"
        var f = "fill='" + col + "' stroke='none'"

        if (n === "play") {
            body = "<polygon points='7,4.5 19.5,12 7,19.5' " + f + "/>"
        } else if (n === "pause") {
            body = "<rect x='6' y='5' width='4.2' height='14' rx='1' " + f + "/><rect x='13.8' y='5' width='4.2' height='14' rx='1' " + f + "/>"
        } else if (n === "stop") {
            body = "<rect x='6' y='6' width='12' height='12' rx='1.5' " + f + "/>"
        } else if (n === "prev") {
            body = "<line x1='6' y1='5' x2='6' y2='19' " + s + "/><polygon points='18,5.5 9,12 18,18.5' " + f + "/>"
        } else if (n === "next") {
            body = "<line x1='18' y1='5' x2='18' y2='19' " + s + "/><polygon points='6,5.5 15,12 6,18.5' " + f + "/>"
        } else if (n === "skip_back") {
            body = "<path d='M3 12a9 9 0 1 0 3-6.7L3 8' " + s + "/><polyline points='3 3 3 8 8 8' " + s + "/>"
        } else if (n === "skip_forward") {
            body = "<path d='M21 12a9 9 0 1 1-3-6.7L21 8' " + s + "/><polyline points='21 3 21 8 16 8' " + s + "/>"
        } else if (n === "volume") {
            body = "<polygon points='11 5 6 9 2 9 2 15 6 15 11 19 11 5' " + s + "/><path d='M15.5 8.5a5 5 0 0 1 0 7' " + s + "/><path d='M18.8 5.8a9 9 0 0 1 0 12.4' " + s + "/>"
        } else if (n === "mute") {
            body = "<polygon points='11 5 6 9 2 9 2 15 6 15 11 19 11 5' " + s + "/><line x1='22' y1='9' x2='16' y2='15' " + s + "/><line x1='16' y1='9' x2='22' y2='15' " + s + "/>"
        } else if (n === "fullscreen") {
            body = "<polyline points='15 3 21 3 21 9' " + s + "/><polyline points='9 21 3 21 3 15' " + s + "/><polyline points='21 15 21 21 15 21' " + s + "/><polyline points='3 9 3 3 9 3' " + s + "/>"
        } else if (n === "exit_fullscreen") {
            body = "<polyline points='4 14 10 14 10 20' " + s + "/><polyline points='20 10 14 10 14 4' " + s + "/><polyline points='14 20 14 14 20 14' " + s + "/><polyline points='10 4 10 10 4 10' " + s + "/>"
        } else if (n === "queue" || n === "playlist") {
            body = "<line x1='3' y1='6' x2='15' y2='6' " + s + "/><line x1='3' y1='12' x2='15' y2='12' " + s + "/><line x1='3' y1='18' x2='11' y2='18' " + s + "/><polygon points='16 14 21 17 16 20' " + f + "/>"
        } else if (n === "subtitles") {
            body = "<rect x='2.5' y='5' width='19' height='14' rx='2.5' " + s + "/><line x1='6.5' y1='12' x2='11' y2='12' " + s + "/><line x1='13.5' y1='12' x2='17.5' y2='12' " + s + "/><line x1='6.5' y1='15.5' x2='14' y2='15.5' " + s + "/>"
        } else if (n === "audio" || n === "equalizer") {
            body = "<line x1='6' y1='4' x2='6' y2='20' " + s + "/><line x1='12' y1='4' x2='12' y2='20' " + s + "/><line x1='18' y1='4' x2='18' y2='20' " + s + "/><circle cx='6' cy='14' r='2.2' " + f + "/><circle cx='12' cy='9' r='2.2' " + f + "/><circle cx='18' cy='15' r='2.2' " + f + "/>"
        } else if (n === "settings") {
            body = "<circle cx='12' cy='12' r='3' " + s + "/><path d='M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 1 1 0 4h-.09c-.66 0-1.25.4-1.51 1z' " + s + "/>"
        } else if (n === "speed") {
            body = "<path d='M4 15a8 8 0 1 1 16 0' " + s + "/><line x1='12' y1='15' x2='17' y2='10' " + s + "/><circle cx='12' cy='15' r='1.6' " + f + "/>"
        } else if (n === "chapters") {
            body = "<line x1='8' y1='6' x2='21' y2='6' " + s + "/><line x1='8' y1='12' x2='21' y2='12' " + s + "/><line x1='8' y1='18' x2='21' y2='18' " + s + "/><circle cx='4' cy='6' r='1.2' " + f + "/><circle cx='4' cy='12' r='1.2' " + f + "/><circle cx='4' cy='18' r='1.2' " + f + "/>"
        } else if (n === "bookmarks") {
            body = "<path d='M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z' " + (fillFlag ? f : s) + "/>"
        } else if (n === "ab_loop" || n === "repeat") {
            body = "<polyline points='17 1 21 5 17 9' " + s + "/><path d='M3 11V9a4 4 0 0 1 4-4h14' " + s + "/><polyline points='7 23 3 19 7 15' " + s + "/><path d='M21 13v2a4 4 0 0 1-4 4H3' " + s + "/>"
        } else if (n === "shuffle") {
            body = "<polyline points='16 3 21 3 21 8' " + s + "/><line x1='4' y1='20' x2='21' y2='3' " + s + "/><polyline points='21 16 21 21 16 21' " + s + "/><line x1='15' y1='15' x2='21' y2='21' " + s + "/><line x1='4' y1='4' x2='9' y2='9' " + s + "/>"
        } else if (n === "sleep_timer") {
            body = "<path d='M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z' " + s + "/>"
        } else if (n === "snapshot") {
            body = "<path d='M23 19a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4l2-3h6l2 3h4a2 2 0 0 1 2 2z' " + s + "/><circle cx='12' cy='13' r='3.8' " + s + "/>"
        } else if (n === "record") {
            body = "<circle cx='12' cy='12' r='8' " + s + "/><circle cx='12' cy='12' r='4' " + f + "/>"
        } else if (n === "mini_player") {
            body = "<rect x='3' y='5' width='18' height='14' rx='2' " + s + "/><rect x='11.5' y='11.5' width='7' height='5' rx='1' " + f + "/>"
        } else if (n === "search") {
            body = "<circle cx='11' cy='11' r='7' " + s + "/><line x1='21' y1='21' x2='16.65' y2='16.65' " + s + "/>"
        } else if (n === "home") {
            body = "<path d='M3 9.5L12 3l9 6.5V20a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z' " + s + "/><polyline points='9 21 9 13 15 13 15 21' " + s + "/>"
        } else if (n === "video" || n === "video_effects") {
            body = "<polygon points='23 7 16 12 23 17 23 7' " + s + "/><rect x='1.5' y='5.5' width='14.5' height='13' rx='2' " + s + "/>"
        } else if (n === "music") {
            body = "<path d='M9 18V5l12-2v13' " + s + "/><circle cx='6' cy='18' r='3' " + s + "/><circle cx='18' cy='16' r='3' " + s + "/>"
        } else if (n === "network" || n === "cast") {
            body = "<circle cx='12' cy='12' r='9' " + s + "/><line x1='3' y1='12' x2='21' y2='12' " + s + "/><ellipse cx='12' cy='12' rx='4' ry='9' " + s + "/>"
        } else if (n === "history") {
            body = "<circle cx='12' cy='12' r='9' " + s + "/><polyline points='12 7 12 12 15.5 14' " + s + "/>"
        } else if (n === "folder") {
            body = "<path d='M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h5l2 3h9a2 2 0 0 1 2 2z' " + s + "/>"
        } else if (n === "plus") {
            body = "<line x1='12' y1='5' x2='12' y2='19' " + s + "/><line x1='5' y1='12' x2='19' y2='12' " + s + "/>"
        } else if (n === "close") {
            body = "<line x1='6' y1='6' x2='18' y2='18' " + s + "/><line x1='18' y1='6' x2='6' y2='18' " + s + "/>"
        } else if (n === "minimize") {
            body = "<line x1='5' y1='12' x2='19' y2='12' " + s + "/>"
        } else if (n === "maximize") {
            body = "<rect x='5.5' y='5.5' width='13' height='13' rx='1.5' " + s + "/>"
        } else if (n === "profile") {
            body = "<path d='M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2' " + s + "/><circle cx='12' cy='7' r='4' " + s + "/>"
        } else if (n === "customize") {
            body = "<line x1='4' y1='7' x2='20' y2='7' " + s + "/><line x1='4' y1='12' x2='20' y2='12' " + s + "/><line x1='4' y1='17' x2='20' y2='17' " + s + "/><circle cx='9' cy='7' r='2.1' " + f + "/><circle cx='15' cy='12' r='2.1' " + f + "/><circle cx='11' cy='17' r='2.1' " + f + "/>"
        } else if (n === "keyboard") {
            body = "<rect x='2.5' y='6' width='19' height='12' rx='2' " + s + "/><line x1='6' y1='10' x2='8' y2='10' " + s + "/><line x1='11' y1='10' x2='13' y2='10' " + s + "/><line x1='16' y1='10' x2='18' y2='10' " + s + "/><line x1='7' y1='14' x2='17' y2='14' " + s + "/>"
        } else if (n === "trash") {
            body = "<polyline points='3 6 5 6 21 6' " + s + "/><path d='M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6' " + s + "/><path d='M10 11v6' " + s + "/><path d='M14 11v6' " + s + "/><path d='M9 6V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2' " + s + "/>"
        } else if (n === "check") {
            body = "<polyline points='5 12.5 10 17.5 19 7' " + s + "/>"
        } else if (n === "info" || n === "media_info") {
            body = "<circle cx='12' cy='12' r='9' " + s + "/><line x1='12' y1='16' x2='12' y2='12' " + s + "/><circle cx='12' cy='8' r='1.1' " + f + "/>"
        } else if (n === "eye_off") {
            body = "<path d='M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94' " + s + "/><path d='M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19' " + s + "/><line x1='2' y1='2' x2='22' y2='22' " + s + "/>"
        } else if (n === "refresh") {
            body = "<polyline points='23 4 23 10 17 10' " + s + "/><path d='M20.49 15a9 9 0 1 1-2.12-9.36L23 10' " + s + "/>"
        }
        return "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>" + body + "</svg>")
    }

    Image {
        anchors.fill: parent
        sourceSize.width: 96
        sourceSize.height: 96
        smooth: true
        mipmap: true
        fillMode: Image.PreserveAspectFit
        source: root.buildSvg(root.name, root.hexColor(root.color), root.strokeWidth, root.filled)
    }
}
