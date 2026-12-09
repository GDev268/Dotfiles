import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: sweep

    required property var modelData

    property bool active: false

    screen: modelData
    visible: active
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-sweep"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Click-through region
    mask: Region {}

    Connections {
        target: Theme
        function onEraWarped(): void {
            sweep.active = true;
            veilAnim.restart();
        }
    }

    Rectangle {
        id: veil
        y: 0
        width: 180
        height: parent.height
        x: -180
        color: Theme.accent
        opacity: 0.0
    }

    ParallelAnimation {
        id: veilAnim

        NumberAnimation {
            target: veil
            property: "x"
            from: -180
            to: sweep.width
            duration: 420
            easing.type: Easing.OutCubic
        }

        SequentialAnimation {
            NumberAnimation {
                target: veil
                property: "opacity"
                from: 0.0
                to: 0.06
                duration: 150
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: veil
                property: "opacity"
                from: 0.06
                to: 0.0
                duration: 270
                easing.type: Easing.InQuad
            }
        }

        onFinished: sweep.active = false
    }
}
