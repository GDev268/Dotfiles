import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray

PanelWindow {
    id: bar

    required property var modelData
    required property var shellState

    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property string monName: hyprMonitor ? hyprMonitor.name : (modelData ? modelData.name : "")

    readonly property var monitorWorkspaces: {
        const all = Hyprland.workspaces.values;
        if (!all) return [];
        const list = [];
        for (const ws of all) {
            if (!ws || ws.id < 0) continue;
            if (ws.monitor && ws.monitor.name === bar.monName) {
                list.push(ws);
            }
        }
        list.sort((a, b) => a.id - b.id);
        return list;
    }

    readonly property int activeWsId: hyprMonitor && hyprMonitor.activeWorkspace ? hyprMonitor.activeWorkspace.id : -1

    readonly property string activeAppTitle: {
        const top = Hyprland.activeToplevel;
        if (!top || !top.lastIpcObject) return "";
        let cls = top.lastIpcObject.class || "";
        if (!cls) return "";
        const parts = cls.split(".");
        let name = parts[parts.length - 1];
        if (name.toLowerCase() === "zen") return "Zen Browser";
        name = name.replace(/[-_]/g, " ");
        return name.length > 0 ? name.charAt(0).toUpperCase() + name.slice(1) : "";
    }

    readonly property var sink: Pipewire.defaultAudioSink

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    screen: modelData
    color: "transparent"
    implicitHeight: 30
    anchors {
        top: true
        left: true
        right: true
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "gnome-notch-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // ==================== LEFT ZONE: BARE MORPHING DOTS + BOLD APP ====================
    RowLayout {
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
            leftMargin: 16
        }
        spacing: 12

        // Bare morphing pill-dot workspaces directly on the bar (zero outer pill)
        Item {
            implicitWidth: wsRow.implicitWidth
            implicitHeight: 22

            WheelHandler {
                onWheel: event => {
                    if (event.angleDelta.y > 0) {
                        Hyprland.dispatch("workspace r-1");
                    } else if (event.angleDelta.y < 0) {
                        Hyprland.dispatch("workspace r+1");
                    }
                }
            }

            Row {
                id: wsRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: bar.monitorWorkspaces

                    delegate: Item {
                        required property var modelData
                        readonly property bool isActive: modelData.id === bar.activeWsId

                        width: isActive ? 20 : (wsDotMouse.containsMouse ? 10 : 5)
                        height: 20

                        Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width
                            height: 5
                            radius: 3
                            color: isActive
                                ? Theme.accent
                                : (wsDotMouse.containsMouse ? Theme.fgPrimary : Theme.fgMuted)

                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        }

                        MouseArea {
                            id: wsDotMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: modelData.activate()
                        }
                    }
                }
            }
        }

        // Bold active app title
        Rectangle {
            visible: bar.activeAppTitle.length > 0
            implicitWidth: appTitleText.implicitWidth + 12
            implicitHeight: 22
            radius: 7
            color: appMouse.containsMouse ? Theme.hoverBg : "transparent"

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Text {
                id: appTitleText
                anchors.centerIn: parent
                text: bar.activeAppTitle
                color: Theme.fgPrimary
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Bold
                Behavior on color { ColorAnimation { duration: Theme.animEra } }
            }

            MouseArea {
                id: appMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: Quickshell.execDetached(["/home/gpc/.local/bin/wayhud"])
            }
        }
    }

    // ==================== RIGHT ZONE: BARE TRAY + CORNER SEMI-NOTCH ====================
    RowLayout {
        anchors {
            right: rightNotch.left
            verticalCenter: parent.verticalCenter
            rightMargin: 18
        }
        spacing: 8

        Repeater {
            model: SystemTray.items

            delegate: Item {
                id: trayItem
                required property var modelData
                width: 20
                height: 22

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 14
                    source: trayItem.modelData.icon
                    asynchronous: true
                }

                QsMenuAnchor {
                    id: menuAnchor
                    menu: trayItem.modelData.menu
                    anchor.window: bar
                    anchor.item: trayItem
                    anchor.edges: Edges.Bottom | Edges.Right
                    anchor.gravity: Edges.Bottom | Edges.Left
                    anchor.margins.top: 6
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: mouse => {
                        const item = trayItem.modelData;
                        if (mouse.button === Qt.MiddleButton) {
                            item.activate();
                        } else if (item.hasMenu) {
                            menuAnchor.anchor.updateAnchor();
                            menuAnchor.open();
                        } else {
                            item.activate();
                        }
                    }
                }
            }
        }
    }

    // Concave left shoulder for right-corner semi-notch
    Shape {
        anchors {
            right: rightNotch.left
            top: rightNotch.top
        }
        width: 12
        height: 12
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: rightNotch.color
            startX: 0; startY: 0
            PathLine { x: 12; y: 0 }
            PathLine { x: 12; y: 12 }
            PathArc {
                x: 0; y: 0
                radiusX: 12; radiusY: 12
                direction: PathArc.Counterclockwise
            }
        }
    }

    // Top-right corner semi-notch (Stylized Era Initial -> Full Word on hover + Control Center)
    Rectangle {
        id: rightNotch
        anchors {
            top: parent.top
            right: parent.right
        }
        height: 30
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: 14
        bottomRightRadius: 0
        readonly property real localWipeX: Math.max(0, Math.min(width, (bar.width * Theme.wipeProgress) - (bar.width - width)))
        color: Theme.wiping ? Theme.prevDeepBg : Theme.deepBg

        // Phase-locked left-to-right era wipe across the top-right semi-notch
        Item {
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
            }
            width: Math.round(rightNotch.localWipeX)
            clip: true
            visible: Theme.wiping

            Rectangle {
                width: rightNotch.width
                height: rightNotch.height
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: rightNotch.bottomLeftRadius
                bottomRightRadius: 0
                color: Theme.deepBg
            }

            Rectangle {
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    right: parent.right
                }
                width: 2
                color: Theme.accent
                opacity: (rightNotch.localWipeX > 1 && rightNotch.localWipeX < rightNotch.width - 1) ? 0.45 : 0.0
            }
        }

        property bool eraPeeking: false
        readonly property bool expanded: rightHover.hovered || shellState.controlCenterOpen || eraPeeking
        implicitWidth: rightRow.implicitWidth + 24

        Timer {
            id: eraPeekTimer
            interval: 1400
            repeat: false
            onTriggered: rightNotch.eraPeeking = false
        }

        Connections {
            target: Theme
            function onActiveEraChanged(): void {
                rightNotch.eraPeeking = true;
                eraPeekTimer.restart();
            }
            function onAutoEraChanged(): void {
                rightNotch.eraPeeking = true;
                eraPeekTimer.restart();
            }
        }

        Behavior on implicitWidth { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.animEra } }

        HoverHandler { id: rightHover }

        WheelHandler {
            onWheel: event => {
                if (!bar.sink || !bar.sink.audio) return;
                const delta = event.angleDelta.y > 0 ? 0.05 : -0.05;
                bar.sink.audio.volume = Math.max(0.0, Math.min(1.5, bar.sink.audio.volume + delta));
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    shellState.togglePower();
                } else if (mouse.button === Qt.MiddleButton) {
                    Theme.cycleEra();
                } else {
                    shellState.toggleControlCenter();
                }
            }
        }

        RowLayout {
            id: rightRow
            anchors.centerIn: parent
            spacing: 8

            // Stylized Era Initial + Lerping Remainder Word
            Row {
                spacing: 0
                Layout.alignment: Qt.AlignVCenter

                Text {
                    text: Theme.eraInitial
                    color: Theme.accent
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    Behavior on color { ColorAnimation { duration: Theme.animEra } }
                }

                Item {
                    clip: true
                    height: restTxt.implicitHeight
                    implicitWidth: rightNotch.expanded ? restTxt.implicitWidth : 0
                    opacity: rightNotch.expanded ? 1.0 : 0.0

                    Behavior on implicitWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 160 } }

                    Text {
                        id: restTxt
                        text: Theme.eraRest
                        color: Theme.fgSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.letterSpacing: 1.0
                        anchors.baseline: undefined
                        y: 2
                    }
                }
            }

            Text {
                text: "󰕮"
                color: shellState.controlCenterOpen ? Theme.accent : Theme.fgSecondary
                font.family: Theme.fontIcon
                font.pixelSize: 13
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }
        }
    }
}
