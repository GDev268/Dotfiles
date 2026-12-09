import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: wall

    required property var modelData

    property real targetParallaxX: 0.0
    property real targetParallaxY: 0.0
    property real parallaxX: targetParallaxX
    property real parallaxY: targetParallaxY

    Behavior on parallaxX { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
    Behavior on parallaxY { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }

    function eraWallpaperColor(era: string): color {
        if (era === "past") return "#1E1812";
        if (era === "future") return "#141224";
        return "#101928";
    }

    function eraAssetUrl(era: string): url {
        if (era === "past") return Qt.resolvedUrl("assets/planet-past.png");
        if (era === "future") return Qt.resolvedUrl("assets/planet-future.png");
        return Qt.resolvedUrl("assets/planet-present.png");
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
                const nx = (point.position.x / rootStage.width) - 0.5;
                const ny = (point.position.y / rootStage.height) - 0.5;
                wall.targetParallaxX = -nx * 16;
                wall.targetParallaxY = -ny * 10;
            }
        }

        // Base (previous) era
        Item {
            anchors.fill: parent
            z: 0

            Rectangle {
                anchors.fill: parent
                color: wall.eraWallpaperColor(Theme.prevEra)
            }

            Image {
                width: rootStage.width + 32
                height: rootStage.height + 24
                x: -16 + wall.parallaxX
                y: -12 + wall.parallaxY
                source: wall.eraAssetUrl(Theme.prevEra)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                cache: true
            }
        }

        // Clipped left-to-right slider reveal for the active era (phase-locked to Theme.wipeProgress)
        Item {
            id: wipeContainer
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
            }
            z: 1
            width: Math.round(rootStage.width * Theme.wipeProgress)
            clip: true

            Item {
                width: rootStage.width
                height: rootStage.height

                Rectangle {
                    anchors.fill: parent
                    color: wall.eraWallpaperColor(Theme.activeEra)
                }

                Image {
                    width: rootStage.width + 32
                    height: rootStage.height + 24
                    x: -16 + wall.parallaxX
                    y: -12 + wall.parallaxY
                    scale: 0.985 + 0.015 * Theme.wipeProgress
                    source: wall.eraAssetUrl(Theme.activeEra)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    cache: true
                }
            }
        }

        // Subtle 2px leading edge hairline during left-to-right wipe
        Rectangle {
            z: 2
            x: Math.max(0, wipeContainer.width - 1)
            y: 0
            width: 2
            height: parent.height
            color: Theme.accent
            opacity: Theme.wiping ? 0.26 : 0.0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }
    }
}
