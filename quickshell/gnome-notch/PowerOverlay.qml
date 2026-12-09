import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: root

    required property var shellState
    required property var targetScreen

    property bool showing: shellState.powerOpen
    property real animProgress: 0.0
    property int selectedIndex: 0

    readonly property var actions: [
        {
            key: "w",
            icon: "󰍲",
            label: "Windows",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A reiniciar para o Windows...' -p '/home/gpc/reboot-to-windows.sh'"
        },
        {
            key: "h",
            icon: "󰒲",
            label: "Hibernate",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A hibernar...' -p 'systemctl hibernate'"
        },
        {
            key: "e",
            icon: "󰍃",
            label: "Logout",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A terminar sessão...'"
        },
        {
            key: "u",
            icon: "󰤄",
            label: "Suspend",
            danger: false,
            cmd: "systemctl suspend"
        },
        {
            key: "r",
            icon: "󰜉",
            label: "Reboot",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A reiniciar...' -p 'systemctl reboot'"
        },
        {
            key: "s",
            icon: "⏻",
            label: "Shutdown",
            danger: true,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A desligar...' -p 'systemctl poweroff'"
        }
    ]

    function triggerAction(action): void {
        shellState.powerOpen = false;
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "sh", "-c", action.cmd]);
    }

    screen: targetScreen
    visible: showing || animProgress > 0.01
    color: "transparent"

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-power"
    WlrLayershell.keyboardFocus: shellState.powerOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    implicitWidth: 500
    implicitHeight: 274

    Connections {
        target: shellState
        function onPowerOpenChanged(): void {
            if (shellState.powerOpen) {
                root.showing = true;
                root.selectedIndex = 0;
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
                if (!shellState.powerOpen) root.showing = false;
            }
        }
    }

    HyprlandFocusGrab {
        active: shellState.powerOpen
        windows: [root]
        onCleared: shellState.powerOpen = false
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: shellState.powerOpen = false
        Keys.onLeftPressed: root.selectedIndex = (root.selectedIndex + 5) % 6
        Keys.onRightPressed: root.selectedIndex = (root.selectedIndex + 1) % 6
        Keys.onUpPressed: root.selectedIndex = (root.selectedIndex + 3) % 6
        Keys.onDownPressed: root.selectedIndex = (root.selectedIndex + 3) % 6
        Keys.onTabPressed: root.selectedIndex = (root.selectedIndex + 1) % 6
        Keys.onBacktabPressed: root.selectedIndex = (root.selectedIndex + 5) % 6
        Keys.onReturnPressed: root.triggerAction(root.actions[root.selectedIndex])
        Keys.onEnterPressed: root.triggerAction(root.actions[root.selectedIndex])
        Keys.onSpacePressed: root.triggerAction(root.actions[root.selectedIndex])
        Keys.onPressed: event => {
            const k = (event.text || "").toLowerCase();
            for (const act of root.actions) {
                if (act.key === k) {
                    root.triggerAction(act);
                    event.accepted = true;
                    return;
                }
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 484
            height: 256
            radius: 24
            color: Theme.glassSurface
            opacity: root.animProgress
            scale: 0.94 + 0.06 * root.animProgress

            GridLayout {
                anchors {
                    fill: parent
                    margins: 18
                }
                columns: 3
                rowSpacing: 10
                columnSpacing: 10

                Repeater {
                    model: root.actions

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: index === root.selectedIndex

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 16
                        color: isSelected ? Theme.glassActive : Theme.glassTile
                        scale: isSelected ? 1.03 : 1.0

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.icon
                                color: modelData.danger && isSelected ? Theme.dangerMuted : Theme.fgPrimary
                                font.family: Theme.fontIcon
                                font.pixelSize: 22
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: Theme.fgPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: isSelected ? Font.DemiBold : Font.Medium
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.key.toUpperCase()
                                color: isSelected ? Theme.fgSecondary : Theme.fgMuted
                                font.family: Theme.fontUi
                                font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.selectedIndex = index
                            onClicked: root.triggerAction(modelData)
                        }
                    }
                }
            }
        }
    }
}
