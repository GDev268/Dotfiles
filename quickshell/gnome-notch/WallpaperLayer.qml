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

    property real targetMouseX: 0.5
    property real targetMouseY: 0.5
    property real smoothMouseX: targetMouseX
    property real smoothMouseY: targetMouseY
    property bool hoveringPlanet: false
    property real hoverScale: hoveringPlanet ? 1.08 : 1.0
    property real ringProgress: 0.0

    Behavior on smoothMouseX { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
    Behavior on smoothMouseY { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
    Behavior on hoverScale { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }

    onHoveringPlanetChanged: {
        if (hoveringPlanet) {
            ringAnim.restart();
        }
    }

    NumberAnimation {
        id: ringAnim
        target: wall
        property: "ringProgress"
        from: 0.0
        to: 1.35
        duration: 420
        easing.type: Easing.OutExpo
        onFinished: wall.ringProgress = 0.0
    }

    function isPointOnPlanetOrChain(px: real, py: real, w: real, h: real): bool {
        if (w <= 0 || h <= 0) return false;
        const R = Math.min(w, h) * 0.275;
        const cx = w * 0.5;
        const cy = h * 0.485;
        if (Math.hypot(px - cx, py - cy) <= R * 1.08) return true;

        // Check lower-right chain corridor
        const sx = cx + R * 0.35;
        const sy = cy + R * 0.95;
        const ex = cx + R * 0.94;
        const ey = h + 20.0;
        const dx = ex - sx;
        const dy = ey - sy;
        const len2 = dx * dx + dy * dy;
        if (len2 <= 0) return false;
        const t = Math.max(0.0, Math.min(1.0, ((px - sx) * dx + (py - sy) * dy) / len2));
        return Math.hypot(px - (sx + t * dx), py - (sy + t * dy)) <= 48.0;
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
            onHoveredChanged: {
                if (!hovered) {
                    wall.hoveringPlanet = false;
                }
            }
            onPointChanged: {
                if (rootStage.width <= 0 || rootStage.height <= 0) return;
                wall.targetMouseX = Math.max(0.0, Math.min(1.0, point.position.x / rootStage.width));
                wall.targetMouseY = Math.max(0.0, Math.min(1.0, point.position.y / rootStage.height));
                wall.hoveringPlanet = wall.isPointOnPlanetOrChain(point.position.x, point.position.y, rootStage.width, rootStage.height);
            }
        }

        ShaderEffect {
            anchors.fill: parent
            fragmentShader: Qt.resolvedUrl("assets/little_planet_v5.frag.qsb")

            property vector2d uResolution: Qt.vector2d(width, height)
            property vector2d uMouse: Qt.vector2d(wall.smoothMouseX, wall.smoothMouseY)
            property real uHoverScale: wall.hoverScale
            property real uRingProgress: wall.ringProgress
            property real uWipe: Theme.wipeProgress
            property real uCurEra: wall.eraIndex(Theme.activeEra)
            property real uPrevEra: wall.eraIndex(Theme.prevEra)
            property real uWiping: Theme.wiping ? 1.0 : 0.0
        }
    }
}
