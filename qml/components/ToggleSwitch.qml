import QtQuick
import ".."

Rectangle {
    id: sw
    property bool checked: false
    signal toggled(bool value)

    implicitWidth: 42
    implicitHeight: 24
    radius: 12
    color: checked ? Theme.accent : (Theme.isDark ? "#3A3A40" : "#D1D1D8")
    Behavior on color { ColorAnimation { duration: 150 } }

    Rectangle {
        width: 18
        height: 18
        radius: 9
        y: 3
        x: sw.checked ? sw.width - width - 3 : 3
        color: "#FFFFFF"
        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            sw.checked = !sw.checked
            sw.toggled(sw.checked)
        }
    }
}
