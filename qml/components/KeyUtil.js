.pragma library

function keyCodeToName(key) {
    if (key >= Qt.Key_A && key <= Qt.Key_Z) {
        return String.fromCharCode(65 + (key - Qt.Key_A))
    }
    if (key >= Qt.Key_0 && key <= Qt.Key_9) {
        return String.fromCharCode(48 + (key - Qt.Key_0))
    }
    if (key >= Qt.Key_F1 && key <= Qt.Key_F12) {
        return "F" + (1 + (key - Qt.Key_F1))
    }
    switch (key) {
    case Qt.Key_Space: return "Space"
    case Qt.Key_Left: return "Left"
    case Qt.Key_Right: return "Right"
    case Qt.Key_Up: return "Up"
    case Qt.Key_Down: return "Down"
    case Qt.Key_Return:
    case Qt.Key_Enter: return "Enter"
    case Qt.Key_Escape: return "Esc"
    case Qt.Key_Tab: return "Tab"
    case Qt.Key_Comma: return ","
    case Qt.Key_Period: return "."
    case Qt.Key_Slash: return "/"
    case Qt.Key_BracketLeft: return "["
    case Qt.Key_BracketRight: return "]"
    case Qt.Key_Equal: return "="
    case Qt.Key_Minus: return "-"
    case Qt.Key_Plus: return "+"
    case Qt.Key_PageUp: return "PageUp"
    case Qt.Key_PageDown: return "PageDown"
    case Qt.Key_Home: return "Home"
    case Qt.Key_End: return "End"
    case Qt.Key_MediaPlay:
    case Qt.Key_MediaTogglePlayPause: return "MediaPlay"
    case Qt.Key_MediaPause: return "MediaPause"
    case Qt.Key_MediaStop: return "MediaStop"
    case Qt.Key_MediaNext: return "MediaNext"
    case Qt.Key_MediaPrevious: return "MediaPrevious"
    case Qt.Key_VolumeUp: return "VolumeUp"
    case Qt.Key_VolumeDown: return "VolumeDown"
    case Qt.Key_VolumeMute: return "VolumeMute"
    default: return ""
    }
}

function isModifierOnly(key) {
    return key === Qt.Key_Control || key === Qt.Key_Shift || key === Qt.Key_Alt || key === Qt.Key_Meta || key === Qt.Key_AltGr
}

function eventToSequence(event) {
    if (!event || isModifierOnly(event.key)) return ""
    var keyName = keyCodeToName(event.key)
    if (!keyName) return ""

    var parts = []
    if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl")
    if (event.modifiers & Qt.ShiftModifier) parts.push("Shift")
    if (event.modifiers & Qt.AltModifier) parts.push("Alt")
    parts.push(keyName)
    return parts.join("+")
}

function isTextInputFocused(activeItem) {
    if (!activeItem) return false
    return typeof activeItem.selectByMouse !== "undefined" || typeof activeItem.cursorPosition !== "undefined"
}
