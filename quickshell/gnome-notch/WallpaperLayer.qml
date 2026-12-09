import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: wall

    required property var modelData

    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property bool isEmptyWorkspace: {
        if (!hyprMonitor || !hyprMonitor.activeWorkspace) return true;
        const tops = hyprMonitor.activeWorkspace.toplevels.values;
        return !tops || tops.length === 0;
    }

    function eraIndex(era: string): real {
        if (era === "past") return 0.0;
        if (era === "future") return 2.0;
        return 1.0;
    }

    property real targetMouseX: 0.5
    property real targetMouseY: 0.5
    property real smoothMouseX: targetMouseX
    property real smoothMouseY: targetMouseY
    property real animTime: 0.0

    Behavior on smoothMouseX { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }
    Behavior on smoothMouseY { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }

    // 30fps breathing clock — only runs when desktop is visible (0% GPU while working/gaming)
    Timer {
        interval: 33
        repeat: true
        running: wall.isEmptyWorkspace
        onTriggered: {
            wall.animTime += 0.033;
            if (wall.animTime > 6283.18) wall.animTime = 0.0;
        }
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

    Item {
        id: rootStage
        anchors.fill: parent

        HoverHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onPointChanged: {
                if (rootStage.width <= 0 || rootStage.height <= 0) return;
                wall.targetMouseX = Math.max(0.0, Math.min(1.0, point.position.x / rootStage.width));
                wall.targetMouseY = Math.max(0.0, Math.min(1.0, point.position.y / rootStage.height));
            }
        }

        ShaderEffect {
            anchors.fill: parent
            fragmentShader: Qt.resolvedUrl("assets/little_planet_v2.frag.qsb")

            property vector2d uResolution: Qt.vector2d(width, height)
            property vector2d uMouse: Qt.vector2d(wall.smoothMouseX, wall.smoothMouseY)
            property real uTime: wall.animTime
            property real uWipe: Theme.wipeProgress
            property real uCurEra: wall.eraIndex(Theme.activeEra)
            property real uPrevEra: wall.eraIndex(Theme.prevEra)
            property real uWiping: Theme.wiping ? 1.0 : 0.0
        }
    }
}
