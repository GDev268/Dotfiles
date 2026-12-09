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
            idx: "01",
            key: "w",
            icon: "󰍲",
            label: "Windows",
            detail: "REBOOT TO WINDOWS",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A reiniciar para o Windows...' -p '/home/gpc/reboot-to-windows.sh'"
        },
        {
            idx: "02",
            key: "h",
            icon: "󰒲",
            label: "Hibernate",
            detail: "SAVE STATE TO DISK",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A hibernar...' -p 'systemctl hibernate'"
        },
        {
            idx: "03",
            key: "e",
            icon: "󰍃",
            label: "Logout",
            detail: "END HYPRLAND SESSION",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A terminar sessão...'"
        },
        {
            idx: "04",
            key: "u",
            icon: "󰤄",
            label: "Suspend",
            detail: "LOW-POWER SLEEP",
            danger: false,
            cmd: "systemctl suspend"
        },
        {
            idx: "05",
            key: "r",
            icon: "󰜉",
            label: "Reboot",
            detail: "SYSTEM RESTART",
            danger: false,
            cmd: "pkill -SIGTERM brave; sleep 1; hyprshutdown -t 'A reiniciar...' -p 'systemctl reboot'"
        },
        {
            idx: "06",
            key: "s",
            icon: "⏻",
            label: "Shutdown",
            detail: "SYSTEM POWEROFF",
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

    implicitWidth: 696
    implicitHeight: 214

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

    NumberAnimation { id: openAnim; target: root; property: "animProgress"; to: 1.0; duration: Theme.animNormal; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: closeAnim
        NumberAnimation { target: root; property: "animProgress"; to: 0.0; duration: Theme.animClose; easing.type: Easing.InCubic }
        ScriptAction { script: { if (!shellState.powerOpen) root.showing = false; } }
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
        Keys.onUpPressed: root.selectedIndex = (root.selectedIndex + 5) % 6
        Keys.onDownPressed: root.selectedIndex = (root.selectedIndex + 1) % 6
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

        // Sonic CD Stage-Select Kinetic Power Rail
        Rectangle {
            anchors.centerIn: parent
            width: 680
            height: 196
            radius: 18
            color: Theme.surfaceBg
            opacity: root.animProgress
            scale: 0.95 + 0.05 * root.animProgress
            Behavior on color { ColorAnimation { duration: Theme.animEra } }

            ColumnLayout {
                anchors {
                    fill: parent
                    margins: 20
                }
                spacing: 14

                // Stage-Select Telemetry Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: root.actions[root.selectedIndex].danger ? Theme.dangerMuted : Theme.accent
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }

                    Text {
                        readonly property var cur: root.actions[root.selectedIndex]
                        text: "ACT " + cur.idx + " // " + cur.detail
                        color: Theme.fgPrimary
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 1.4
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        readonly property var cur: root.actions[root.selectedIndex]
                        text: "[" + cur.key.toUpperCase() + "] OR [⏎]"
                        color: Theme.fgSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: 9
                    }
                }

                // 6-Station Horizontal Kinetic Rail
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    RowLayout {
                        id: railRow
                        anchors.fill: parent
                        spacing: 8

                        Repeater {
                            id: railRep
                            model: root.actions

                            delegate: Item {
                                required property var modelData
                                required property int index
                                readonly property bool isSelected: index === root.selectedIndex

                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Rectangle {
                                    anchors {
                                        fill: parent
                                        topMargin: isSelected ? 0 : 5
                                        bottomMargin: isSelected ? 10 : 5
                                    }
                                    radius: 12
                                    color: isSelected ? Theme.activeBg : Theme.tileBg
                                    scale: isSelected ? 1.04 : 1.0

                                    Behavior on anchors.topMargin { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                    Behavior on anchors.bottomMargin { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.icon
                                            color: modelData.danger && isSelected ? Theme.dangerMuted : (isSelected ? Theme.accent : Theme.fgSecondary)
                                            font.family: Theme.fontIcon
                                            font.pixelSize: 20
                                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.label
                                            color: isSelected ? Theme.fgPrimary : Theme.fgSecondary
                                            font.family: Theme.fontUi
                                            font.pixelSize: 12
                                            font.weight: isSelected ? Font.DemiBold : Font.Normal
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.idx + " · " + modelData.key.toUpperCase()
                                            color: Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: root.selectedIndex = index
                                    onClicked: root.triggerAction(modelData)
                                }
                            }
                        }
                    }

                    // Sliding 2px accent underline rail
                    Rectangle {
                        anchors.bottom: parent.bottom
                        height: 2
                        radius: 1
                        color: root.actions[root.selectedIndex].danger ? Theme.dangerMuted : Theme.accent
                        x: {
                            const item = railRep.itemAt(root.selectedIndex);
                            return item ? item.x + 14 : 0;
                        }
                        width: {
                            const item = railRep.itemAt(root.selectedIndex);
                            return item ? Math.max(20, item.width - 28) : 40;
                        }
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }
                }
            }
        }
    }
}
