import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray

PanelWindow {
    id: bar

    required property var modelData
    required property var notifService
    required property var shellState

    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property string monName: hyprMonitor ? hyprMonitor.name : (modelData ? modelData.name : "")

    // Filter workspaces belonging to this monitor, sorted numerically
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

    readonly property int activeWsIndex: {
        const activeId = hyprMonitor && hyprMonitor.activeWorkspace ? hyprMonitor.activeWorkspace.id : -1;
        for (let i = 0; i < monitorWorkspaces.length; i++) {
            if (monitorWorkspaces[i].id === activeId) return i;
        }
        return -1;
    }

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

    readonly property var activePlayer: {
        const players = Mpris.players.values;
        if (!players || players.length === 0) return null;
        for (const p of players) {
            if (p.playbackState === MprisPlaybackState.Playing) return p;
        }
        return players[0];
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: sink && sink.audio ? sink.audio.muted : false
    readonly property int audioVol: sink && sink.audio ? Math.round(sink.audio.volume * 100) : 0

    readonly property bool btEnabled: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
    readonly property bool netWired: {
        const devs = Networking.devices.values;
        if (!devs) return false;
        for (const d of devs) {
            if (d.type === DeviceType.Wired && d.connected) return true;
        }
        return false;
    }
    readonly property bool netWifi: {
        const devs = Networking.devices.values;
        if (!devs) return false;
        for (const d of devs) {
            if (d.type === DeviceType.Wifi && d.connected) return true;
        }
        return false;
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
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

    // ==================== LEFT ZONE: WORKSPACES + ACTIVE APP ====================
    RowLayout {
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
            leftMargin: 12
        }
        spacing: 8

        // Workspace strip with smooth lerped active pill
        Item {
            id: wsContainer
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

            // Sliding active background pill (lerp)
            Rectangle {
                id: activeWsPill
                visible: bar.activeWsIndex >= 0
                y: 0
                height: 22
                radius: 7
                color: Theme.glassActive
                x: {
                    if (bar.activeWsIndex < 0 || bar.activeWsIndex >= wsRepeater.count) return 0;
                    const item = wsRepeater.itemAt(bar.activeWsIndex);
                    return item ? item.x : 0;
                }
                width: {
                    if (bar.activeWsIndex < 0 || bar.activeWsIndex >= wsRepeater.count) return 22;
                    const item = wsRepeater.itemAt(bar.activeWsIndex);
                    return item ? item.width : 22;
                }

                Behavior on x { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
            }

            Row {
                id: wsRow
                spacing: 2

                Repeater {
                    id: wsRepeater
                    model: bar.monitorWorkspaces

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool isActive: index === bar.activeWsIndex

                        implicitWidth: Math.max(22, wsText.implicitWidth + 12)
                        height: 22
                        radius: 7
                        color: !isActive && wsMouse.containsMouse ? Theme.glassHover : "transparent"

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Text {
                            id: wsText
                            anchors.centerIn: parent
                            text: String(modelData.id)
                            color: isActive ? Theme.fgPrimary : (wsMouse.containsMouse ? Theme.fgPrimary : Theme.fgSecondary)
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: isActive ? Font.DemiBold : Font.Medium
                        }

                        MouseArea {
                            id: wsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: modelData.activate()
                        }
                    }
                }
            }
        }

        // Bold active app title (macOS style)
        Rectangle {
            visible: bar.activeAppTitle.length > 0
            implicitWidth: appTitleText.implicitWidth + 14
            implicitHeight: 22
            radius: 7
            color: appMouse.containsMouse ? Theme.glassHover : "transparent"

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Text {
                id: appTitleText
                anchors.centerIn: parent
                text: bar.activeAppTitle
                color: Theme.fgPrimary
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Bold
            }

            MouseArea {
                id: appMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: Quickshell.execDetached(["/home/gpc/.local/bin/wayhud"])
            }
        }
    }

    // ==================== CENTER ZONE: DYNAMIC OBSIDIAN NOTCH ====================
    Rectangle {
        id: notchPill
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
        }
        height: 30
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: 16
        bottomRightRadius: 16
        color: notchHover.hovered || shellState.notchOpen
            ? Qt.rgba(18 / 255, 21 / 255, 28 / 255, 0.90)
            : Theme.glassDeep

        readonly property int padH: notchHover.hovered || shellState.notchOpen ? 20 : 16
        implicitWidth: notchContent.implicitWidth + padH * 2

        Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        HoverHandler { id: notchHover }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    notifService.toggleDnd();
                } else if (mouse.button === Qt.MiddleButton && bar.activePlayer && bar.activePlayer.canTogglePlaying) {
                    bar.activePlayer.togglePlaying();
                } else {
                    shellState.toggleNotch();
                }
            }
        }

        RowLayout {
            id: notchContent
            anchors.centerIn: parent
            spacing: 10

            // Compact MPRIS track (auto-hides when nothing playing)
            RowLayout {
                visible: bar.activePlayer !== null && bar.activePlayer.playbackState !== MprisPlaybackState.Stopped
                spacing: 5

                Text {
                    text: bar.activePlayer && bar.activePlayer.playbackState === MprisPlaybackState.Playing ? "󰎈" : "󰏤"
                    color: bar.activePlayer && bar.activePlayer.playbackState === MprisPlaybackState.Playing ? Theme.frost : Theme.fgMuted
                    font.family: Theme.fontIcon
                    font.pixelSize: 12
                }

                Text {
                    Layout.maximumWidth: 145
                    text: bar.activePlayer ? (bar.activePlayer.trackTitle || "") : ""
                    color: bar.activePlayer && bar.activePlayer.playbackState === MprisPlaybackState.Playing ? Theme.fgPrimary : Theme.fgSecondary
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                Rectangle {
                    implicitWidth: 1
                    implicitHeight: 11
                    color: Theme.hairline
                }
            }

            // Clock
            Text {
                text: Qt.formatDateTime(clock.date, "ddd MMM d  HH:mm")
                color: Theme.fgPrimary
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            // Notification / DND icon colored by unread level (no number outside)
            Text {
                text: notifService.dnd ? "󰂛" : "󰂚"
                color: {
                    if (notifService.dnd) return Theme.fgMuted;
                    if (notifService.count <= 0) return Theme.fgSecondary;
                    if (notifService.hasCritical || notifService.count >= 6) return "#ff453a";
                    if (notifService.count >= 3) return "#ff9f0a";
                    return "#409cff";
                }
                font.family: Theme.fontIcon
                font.pixelSize: 13

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }
        }
    }

    // ==================== RIGHT ZONE: TRAY + STATUS CLUSTER ====================
    RowLayout {
        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
            rightMargin: 12
        }
        spacing: 6

        // SystemTray
        Row {
            visible: SystemTray.items.values.length > 0
            spacing: 6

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

        // Unified status pill (scroll for volume, click for Control Center)
        Rectangle {
            implicitWidth: statusRow.implicitWidth + 14
            implicitHeight: 22
            radius: 7
            color: ccHover.hovered || shellState.controlCenterOpen ? Theme.glassActive : "transparent"

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            HoverHandler { id: ccHover }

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
                    if (mouse.button === Qt.MiddleButton && bar.sink && bar.sink.audio) {
                        bar.sink.audio.muted = !bar.sink.audio.muted;
                    } else if (mouse.button === Qt.RightButton) {
                        shellState.togglePower();
                    } else {
                        shellState.toggleControlCenter();
                    }
                }
            }

            RowLayout {
                id: statusRow
                anchors.centerIn: parent
                spacing: 9

                // Volume
                RowLayout {
                    spacing: 4
                    Text {
                        text: bar.audioMuted ? "󰖁" : (bar.audioVol < 45 ? "󰖀" : "󰕾")
                        color: bar.audioMuted ? Theme.fgMuted : Theme.fgPrimary
                        font.family: Theme.fontIcon
                        font.pixelSize: 13
                    }
                    Text {
                        text: bar.audioMuted ? "muted" : bar.audioVol + "%"
                        color: bar.audioMuted ? Theme.fgMuted : Theme.fgSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }

                // Bluetooth
                Text {
                    text: ""
                    color: bar.btEnabled ? Theme.fgPrimary : Theme.fgMuted
                    font.family: Theme.fontIcon
                    font.pixelSize: 12
                }

                // Network
                Text {
                    text: bar.netWired ? "󰈀" : (bar.netWifi ? "" : "󰤭")
                    color: (bar.netWired || bar.netWifi) ? Theme.fgPrimary : Theme.fgMuted
                    font.family: Theme.fontIcon
                    font.pixelSize: 12
                }

                // Control Center toggle glyph
                Text {
                    text: "󰕮"
                    color: shellState.controlCenterOpen ? Theme.frost : Theme.fgSecondary
                    font.family: Theme.fontIcon
                    font.pixelSize: 13
                }
            }
        }
    }
}
