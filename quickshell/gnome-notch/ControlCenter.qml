import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire

PanelWindow {
    id: root

    required property var notifService
    required property var shellState
    required property var targetScreen

    property bool showing: shellState.controlCenterOpen
    property real animProgress: 0.0
    property real lastFocusClearMs: 0

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: sink && sink.audio ? sink.audio.muted : false
    readonly property real audioVol: sink && sink.audio ? Math.max(0, Math.min(1.5, sink.audio.volume)) : 0
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter ? btAdapter.enabled : false
    readonly property int btConnectedCount: {
        const devs = Bluetooth.devices.values;
        if (!devs) return 0;
        let c = 0;
        for (const d of devs) {
            if (d.connected) c++;
        }
        return c;
    }
    readonly property bool netWired: {
        const devs = Networking.devices.values;
        if (!devs) return false;
        for (const d of devs) {
            if (d.type === DeviceType.Wired && d.connected) return true;
        }
        return false;
    }
    readonly property bool wifiEnabled: Networking.wifiEnabled

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    screen: targetScreen
    visible: showing || animProgress > 0.01
    color: "transparent"

    anchors {
        top: true
        right: true
    }

    margins {
        top: 34
        right: 10
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-cc"
    WlrLayershell.keyboardFocus: shellState.controlCenterOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: 308
    implicitHeight: ccCol.implicitHeight + 48

    Connections {
        target: shellState
        function onControlCenterOpenChanged(): void {
            if (shellState.controlCenterOpen) {
                root.showing = true;
                keyScope.forceActiveFocus();
                openAnim.restart();
            } else {
                closeAnim.restart();
            }
        }
    }

    NumberAnimation {
        id: openAnim
        target: root
        property: "animProgress"
        to: 1.0
        duration: Theme.animNormal
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: root
            property: "animProgress"
            to: 0.0
            duration: Theme.animClose
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                if (!shellState.controlCenterOpen) root.showing = false;
            }
        }
    }

    HyprlandFocusGrab {
        active: shellState.controlCenterOpen
        windows: [root]
        onCleared: {
            root.lastFocusClearMs = Date.now();
            shellState.controlCenterOpen = false;
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: shellState.controlCenterOpen = false

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: 6
                rightMargin: 6
                topMargin: 4 + (1.0 - root.animProgress) * -12
            }
            height: ccCol.implicitHeight + 32
            radius: 20
            color: Theme.glassSurface
            opacity: root.animProgress
            transformOrigin: Item.TopRight
            scale: 0.94 + 0.06 * root.animProgress

            ColumnLayout {
                id: ccCol
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 16
                }
                spacing: 12

                // Quick connectivity & DND tiles (borderless)
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 8
                    columnSpacing: 8

                    // Network tile
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 14
                        color: (root.netWired || root.wifiEnabled)
                            ? (netMouse.containsMouse ? Theme.glassActive : Theme.glassTileHover)
                            : (netMouse.containsMouse ? Theme.glassHover : Theme.glassTile)

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 12
                                rightMargin: 10
                            }
                            spacing: 10

                            Rectangle {
                                implicitWidth: 30
                                implicitHeight: 30
                                radius: 15
                                color: (root.netWired || root.wifiEnabled) ? Theme.frost : Theme.glassHover

                                Text {
                                    anchors.centerIn: parent
                                    text: root.netWired ? "󰈀" : (root.wifiEnabled ? "" : "󰤭")
                                    color: (root.netWired || root.wifiEnabled) ? Theme.frostInk : Theme.fgSecondary
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 13
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    text: root.netWired ? "Ethernet" : "Wi-Fi"
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: root.netWired ? "Connected" : (root.wifiEnabled ? "On" : "Off")
                                    color: Theme.fgSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                }
                            }
                        }

                        MouseArea {
                            id: netMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton || root.netWired) {
                                    shellState.controlCenterOpen = false;
                                    Quickshell.execDetached(["nm-connection-editor"]);
                                } else {
                                    Networking.wifiEnabled = !Networking.wifiEnabled;
                                }
                            }
                        }
                    }

                    // Bluetooth tile
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 14
                        color: root.btEnabled
                            ? (btMouse.containsMouse ? Theme.glassActive : Theme.glassTileHover)
                            : (btMouse.containsMouse ? Theme.glassHover : Theme.glassTile)

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 12
                                rightMargin: 10
                            }
                            spacing: 10

                            Rectangle {
                                implicitWidth: 30
                                implicitHeight: 30
                                radius: 15
                                color: root.btEnabled ? Theme.frost : Theme.glassHover

                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    color: root.btEnabled ? Theme.frostInk : Theme.fgSecondary
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 13
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    text: "Bluetooth"
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: !root.btEnabled ? "Off" : (root.btConnectedCount > 0 ? root.btConnectedCount + " connected" : "On")
                                    color: Theme.fgSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                }
                            }
                        }

                        MouseArea {
                            id: btMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    shellState.controlCenterOpen = false;
                                    Quickshell.execDetached(["gnome-control-center", "bluetooth"]);
                                } else if (root.btAdapter) {
                                    root.btAdapter.enabled = !root.btAdapter.enabled;
                                }
                            }
                        }
                    }
                }

                // Do Not Disturb wide tile
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 46
                    radius: 14
                    color: notifService.dnd
                        ? (dndMouse.containsMouse ? Theme.glassActive : Theme.glassTileHover)
                        : (dndMouse.containsMouse ? Theme.glassHover : Theme.glassTile)

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 12
                            rightMargin: 12
                        }
                        spacing: 10

                        Rectangle {
                            implicitWidth: 28
                            implicitHeight: 28
                            radius: 14
                            color: notifService.dnd ? Theme.frost : Theme.glassHover

                            Text {
                                anchors.centerIn: parent
                                text: notifService.dnd ? "󰂛" : "󰂚"
                                color: notifService.dnd ? Theme.frostInk : Theme.fgSecondary
                                font.family: Theme.fontIcon
                                font.pixelSize: 13
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Do Not Disturb"
                            color: Theme.fgPrimary
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Text {
                            text: notifService.dnd ? "On" : "Off"
                            color: Theme.fgSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                        }
                    }

                    MouseArea {
                        id: dndMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: notifService.toggleDnd()
                    }
                }

                // Sound slider (borderless glass track + lerped fill)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 62
                    radius: 14
                    color: Theme.glassTile

                    ColumnLayout {
                        anchors {
                            fill: parent
                            margins: 12
                        }
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "Sound"
                                color: Theme.fgSecondary
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.audioMuted ? "Muted" : Math.round(root.audioVol * 100) + "%"
                                color: Theme.fgPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: 11
                                color: muteMouse.containsMouse ? Theme.glassHover : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: root.audioMuted ? "󰖁" : (root.audioVol < 0.45 ? "󰖀" : "󰕾")
                                    color: root.audioMuted ? Theme.fgMuted : Theme.fgPrimary
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: muteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        if (root.sink && root.sink.audio) {
                                            root.sink.audio.muted = !root.sink.audio.muted;
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: volTrack
                                Layout.fillWidth: true
                                implicitHeight: 16
                                radius: 8
                                color: Theme.glassHover

                                Rectangle {
                                    height: parent.height
                                    radius: 8
                                    color: root.audioMuted ? Theme.fgMuted : Theme.frost
                                    width: Math.max(16, Math.min(parent.width, parent.width * Math.min(1.0, root.audioVol)))

                                    Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    function setFromX(mx: real): void {
                                        if (!root.sink || !root.sink.audio) return;
                                        const ratio = Math.max(0, Math.min(1.0, mx / width));
                                        root.sink.audio.muted = false;
                                        root.sink.audio.volume = ratio;
                                    }
                                    onPressed: mouse => setFromX(mouse.x)
                                    onPositionChanged: mouse => {
                                        if (pressed) setFromX(mouse.x);
                                    }
                                }
                            }
                        }
                    }
                }

                // Minimal bottom actions
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 10
                        color: mixerMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile

                        Text {
                            anchors.centerIn: parent
                            text: "󰓃  Audio Mixer"
                            color: Theme.fgSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: mixerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                shellState.controlCenterOpen = false;
                                Quickshell.execDetached(["alacritty", "--title", "tui_menu", "-e", "/home/gpc/.local/bin/pulsemixer"]);
                            }
                        }
                    }

                    Rectangle {
                        implicitWidth: 38
                        implicitHeight: 34
                        radius: 10
                        color: pwrMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile

                        Text {
                            anchors.centerIn: parent
                            text: "⏻"
                            color: pwrMouse.containsMouse ? Theme.dangerMuted : Theme.fgSecondary
                            font.family: Theme.fontIcon
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: pwrMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: shellState.togglePower()
                        }
                    }
                }
            }
        }
    }
}
