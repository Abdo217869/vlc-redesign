import QtQuick
import ".."

Item {
    id: slider
    property real from: 0.0
    property real to: 1.0
    property real value: 0.0
    property real trackHeight: 4
    property color fillColor: Theme.accent
    property bool hovered: ma.containsMouse || ma.pressed
    signal moved(real newValue)

    implicitWidth: 120
    implicitHeight: 22

    readonly property real norm: (to > from) ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: slider.hovered ? slider.trackHeight + 2 : slider.trackHeight
        radius: height / 2
        color: Theme.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.16)
        Behavior on height { NumberAnimation { duration: 100 } }

        Rectangle {
            width: parent.width * slider.norm
            height: parent.height
            radius: parent.radius
            color: slider.fillColor
        }
    }

    Rectangle {
        width: slider.hovered ? 14 : 10
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(parent.width - width, parent.width * slider.norm - width / 2))
        color: "#FFFFFF"
        border.width: 2
        border.color: slider.fillColor
        opacity: slider.hovered ? 1.0 : 0.85
        Behavior on width { NumberAnimation { duration: 100 } }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function updatePos(mx) {
            var r = Math.max(0, Math.min(1, mx / Math.max(1, width)))
            var v = slider.from + r * (slider.to - slider.from)
            slider.value = v
            slider.moved(v)
        }
        onPressed: (mouse) => updatePos(mouse.x)
        onPositionChanged: (mouse) => { if (pressed) updatePos(mouse.x) }
    }
}
