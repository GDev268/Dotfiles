import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: wall

    required property var modelData

    function eraIndex(era: string): real {
        if (era === "past") return 0.0;
        if (era === "future") return 2.0;
        return 1.0;
    }

    screen: modelData
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "gnome-notch-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    ShaderEffect {
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("assets/little_planet_v10.frag.qsb")

        property vector2d uResolution: Qt.vector2d(width, height)
        property real uWipe: Theme.wipeProgress
        property real uCurEra: wall.eraIndex(Theme.activeEra)
        property real uPrevEra: wall.eraIndex(Theme.prevEra)
        property real uWiping: Theme.wiping ? 1.0 : 0.0
    }
}
