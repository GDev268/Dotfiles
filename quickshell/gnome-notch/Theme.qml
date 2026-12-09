pragma Singleton
import QtQuick

QtObject {
    // Borderless monochrome macOS Tahoe Liquid Glass palette
    readonly property color glassDeep: Qt.rgba(10 / 255, 12 / 255, 16 / 255, 0.84)
    readonly property color glassSurface: Qt.rgba(14 / 255, 16 / 255, 22 / 255, 0.82)
    readonly property color glassHover: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.08)
    readonly property color glassTile: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.045)
    readonly property color glassTileHover: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.10)
    readonly property color glassActive: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.15)
    readonly property color hairline: Qt.rgba(255 / 255, 255 / 255, 255 / 255, 0.06)

    // Matte frost primary highlight (zero bright/saturated colors)
    readonly property color frost: "#e6eaf0"
    readonly property color frostInk: "#0d1015"
    readonly property color frostSubtle: Qt.rgba(230 / 255, 234 / 255, 240 / 255, 0.72)

    // Text hierarchy
    readonly property color fgPrimary: "#f3f5f8"
    readonly property color fgSecondary: "#9aa1ae"
    readonly property color fgMuted: "#5d6472"
    readonly property color dangerMuted: "#c97b7b"

    // Typography
    readonly property string fontUi: "Adwaita Sans"
    readonly property string fontIcon: "JetBrainsMono Nerd Font"

    // Animation timings
    readonly property int animFast: 140
    readonly property int animNormal: 230
    readonly property int animClose: 160
}
