pragma Singleton
import QtQuick

QtObject {
    property bool isDark: true
    property color accent: "#FF8800"
    property bool glassBlur: true
    property real uiScale: 1.0

    // Core surfaces matching VLC-Redesign.fig tokens
    readonly property color bgMain: isDark ? "#1B1B1B" : "#F3F3F6"
    readonly property color bgCanvas: isDark ? "#101010" : "#E8E8EE"
    readonly property color bgElevated: isDark ? "#232326" : "#FFFFFF"
    readonly property color bgCard: isDark ? "#2A2A2E" : "#FFFFFF"
    readonly property color bgCardHover: isDark ? "#333338" : "#ECECF2"
    readonly property color bgInput: isDark ? "#1E1E21" : "#F0F0F4"
    readonly property color bgSidebar: isDark ? "#18181B" : "#F7F7FA"

    // Glassmorphic translucent HUD & modal surfaces
    readonly property color bgGlass: isDark
        ? (glassBlur ? Qt.rgba(0.11, 0.11, 0.12, 0.80) : Qt.rgba(0.11, 0.11, 0.12, 0.96))
        : (glassBlur ? Qt.rgba(0.97, 0.97, 0.99, 0.84) : Qt.rgba(0.97, 0.97, 0.99, 0.97))

    readonly property color bgGlassSoft: isDark
        ? (glassBlur ? Qt.rgba(0.17, 0.17, 0.19, 0.72) : Qt.rgba(0.17, 0.17, 0.19, 0.92))
        : (glassBlur ? Qt.rgba(0.92, 0.92, 0.95, 0.78) : Qt.rgba(0.92, 0.92, 0.95, 0.95))

    readonly property color bgModal: isDark
        ? (glassBlur ? Qt.rgba(0.12, 0.12, 0.13, 0.93) : "#1E1E20")
        : (glassBlur ? Qt.rgba(0.98, 0.98, 0.99, 0.95) : "#FFFFFF")

    // Borders / Dividers
    readonly property color divider: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color dividerBright: isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.16)

    // Typography colors
    readonly property color textPrimary: isDark ? "#F5F5F7" : "#161618"
    readonly property color textSecondary: isDark ? "#A6A6AF" : "#55555E"
    readonly property color textMuted: isDark ? "#72727C" : "#868692"
    readonly property color textOnAccent: "#FFFFFF"

    // Player HUD always maintains legible high contrast over video
    readonly property color hudBg: isDark ? Qt.rgba(0.09, 0.09, 0.10, 0.78) : Qt.rgba(0.97, 0.97, 0.98, 0.85)
    readonly property color hudFg: isDark ? "#F5F5F7" : "#161618"
    readonly property color hudMuted: isDark ? "#B0B0B8" : "#585862"
    readonly property color hudBorder: isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.12)

    // Semantic colors
    readonly property color danger: "#E53935"
    readonly property color success: "#34C759"
    readonly property color warning: "#F5B800"

    // Accent helpers
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, isDark ? 0.18 : 0.14)
    readonly property color accentBorder: Qt.rgba(accent.r, accent.g, accent.b, 0.45)

    // Typography & Spacing
    readonly property string fontFamily: "Inter"
    readonly property int radiusModal: 14
    readonly property int radiusCard: 12
    readonly property int radiusControl: 8
    readonly property int radiusPill: 999
}
