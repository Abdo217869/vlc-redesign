import QtQuick
import QtQuick.Controls
import ".."

Rectangle {
    id: btn
    property string iconName: "play"
    property string tooltipText: ""
    property bool active: false
    property bool circular: false
    property bool accentFill: false
    property color iconColor: accentFill ? Theme.textOnAccent : (active ? Theme.accent : Theme.hudFg)
    property int iconSize: 17
    property bool dangerHover: false

    signal clicked()

    implicitWidth: 34
    implicitHeight: 34
    radius: circular ? width / 2 : Theme.radiusControl
    color: {
        if (accentFill) return ma.pressed ? Qt.darker(Theme.accent, 1.15) : (ma.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
        if (dangerHover && ma.containsMouse) return Theme.danger
        if (ma.pressed) return Qt.rgba(Theme.hudFg.r, Theme.hudFg.g, Theme.hudFg.b, 0.18)
        if (ma.containsMouse) return Qt.rgba(Theme.hudFg.r, Theme.hudFg.g, Theme.hudFg.b, 0.11)
        if (active) return Theme.accentSoft
        return "transparent"
    }
    border.width: active && !accentFill ? 1 : 0
    border.color: Theme.accentBorder

    Behavior on color { ColorAnimation { duration: 120 } }

    VectorIcon {
        anchors.centerIn: parent
        width: btn.iconSize
        height: btn.iconSize
        name: btn.iconName
        color: (btn.dangerHover && ma.containsMouse) ? "#FFFFFF" : btn.iconColor
        filled: btn.active && (btn.iconName === "bookmarks")
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }

    ToolTip.visible: ma.containsMouse && btn.tooltipText.length > 0
    ToolTip.delay: 450
    ToolTip.text: btn.tooltipText
}
