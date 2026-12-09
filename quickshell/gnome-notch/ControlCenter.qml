import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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

    property int cpuPercent: 0
    property int ramPercent: 0
    property real prevCpuTotal: 0
    property real prevCpuIdle: 0

    property string weatherTemp: "--°"
    property string weatherIcon: "󰖐"
    property string weatherDesc: "Weather"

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

    function mapWmoIcon(code: int): var {
        if (code === 0) return { icon: "󰖙", desc: "Clear" };
        if (code <= 3) return { icon: "󰖕", desc: "Cloudy" };
        if (code <= 48) return { icon: "󰖑", desc: "Fog" };
        if (code <= 67 || (code >= 80 && code <= 82)) return { icon: "󰖗", desc: "Rain" };
        if (code <= 77 || (code >= 85 && code <= 86)) return { icon: "󰖘", desc: "Snow" };
        if (code >= 95) return { icon: "󰖓", desc: "Storm" };
        return { icon: "󰖐", desc: "Cloudy" };
    }

    function refreshStats(): void {
        if (!statsProc.running) statsProc.running = true;
    }

    function refreshWeather(): void {
        if (!weatherProc.running) weatherProc.running = true;
    }

    function openNetworkApp(): void {
        shellState.controlCenterOpen = false;
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "nm-connection-editor"]);
    }

    function openBluetoothApp(): void {
        shellState.controlCenterOpen = false;
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "alacritty", "--title", "tui_menu", "-e", "/home/gpc/.cargo/bin/bluetui"]);
    }

    function openBtop(): void {
        shellState.controlCenterOpen = false;
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "alacritty", "--title", "btop", "-e", "btop"]);
    }

    function openAudioMixer(): void {
        shellState.controlCenterOpen = false;
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "alacritty", "--title", "tui_menu", "-e", "/home/gpc/.local/bin/pulsemixer"]);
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

    implicitWidth: 332
    implicitHeight: ccCol.implicitHeight + 48

    Connections {
        target: shellState
        function onControlCenterOpenChanged(): void {
            if (shellState.controlCenterOpen) {
                root.showing = true;
                root.refreshStats();
                keyScope.forceActiveFocus();
                openAnim.restart();
            } else {
                closeAnim.restart();
            }
        }
    }

    Component.onCompleted: {
        refreshWeather();
        refreshStats();
    }

    Timer {
        interval: 2000
        repeat: true
        running: shellState.controlCenterOpen
        onTriggered: root.refreshStats()
    }

    Timer {
        interval: 1800000
        repeat: true
        running: true
        onTriggered: root.refreshWeather()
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

    Process {
        id: statsProc
        command: ["sh", "-c", "head -n1 /proc/stat; awk '/MemTotal|MemAvailable/ {print $1, $2}' /proc/meminfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = (this.text || "").trim().split("\n");
                if (lines.length >= 3) {
                    const parts = lines[0].trim().split(/\s+/);
                    if (parts.length >= 5) {
                        const user = Number(parts[1]) || 0;
                        const nice = Number(parts[2]) || 0;
                        const sys = Number(parts[3]) || 0;
                        const idle = Number(parts[4]) || 0;
                        const iowait = Number(parts[5]) || 0;
                        const total = user + nice + sys + idle + iowait + (Number(parts[6]) || 0) + (Number(parts[7]) || 0);
                        const idleAll = idle + iowait;
                        if (root.prevCpuTotal > 0 && total > root.prevCpuTotal) {
                            const dt = total - root.prevCpuTotal;
                            const di = idleAll - root.prevCpuIdle;
                            root.cpuPercent = Math.max(0, Math.min(100, Math.round(((dt - di) / dt) * 100)));
                        }
                        root.prevCpuTotal = total;
                        root.prevCpuIdle = idleAll;
                    }
                    let memTotal = 0;
                    let memAvail = 0;
                    for (let i = 1; i < lines.length; i++) {
                        if (lines[i].startsWith("MemTotal:")) memTotal = Number(lines[i].split(/\s+/)[1]) || 0;
                        if (lines[i].startsWith("MemAvailable:")) memAvail = Number(lines[i].split(/\s+/)[1]) || 0;
                    }
                    if (memTotal > 0) {
                        root.ramPercent = Math.max(0, Math.min(100, Math.round(((memTotal - memAvail) / memTotal) * 100)));
                    }
                }
            }
        }
    }

    Process {
        id: weatherProc
        command: ["curl", "-fsS", "--max-time", "5", "https://api.open-meteo.com/v1/forecast?latitude=41.408&longitude=-8.519&current=temperature_2m,weather_code"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text || "{}");
                    if (data.current) {
                        root.weatherTemp = Math.round(data.current.temperature_2m) + "°";
                        const mapped = root.mapWmoIcon(Number(data.current.weather_code));
                        root.weatherIcon = mapped.icon;
                        root.weatherDesc = mapped.desc;
                    }
                } catch (e) {}
            }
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
                topMargin: 4 + (1.0 - root.animProgress) * -10
            }
            height: ccCol.implicitHeight + 32
            radius: 16
            color: Theme.surfaceBg
            opacity: root.animProgress
            transformOrigin: Item.TopRight
            scale: 0.95 + 0.05 * root.animProgress
            Behavior on color { ColorAnimation { duration: Theme.animEra } }

            ColumnLayout {
                id: ccCol
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 16
                }
                spacing: 12

                // Time Warp Era Switcher
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "TIME WARP ERA"
                            color: Theme.fgSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.letterSpacing: 1.2
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: (Theme.autoEra ? "AUTO · " : "") + Theme.eraLabel
                            color: Theme.accent
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: [
                                { id: "auto", label: "AUTO" },
                                { id: "past", label: "PAST" },
                                { id: "present", label: "PRESENT" },
                                { id: "future", label: "FUTURE" }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool selected: (modelData.id === "auto" && Theme.autoEra)
                                    || (!Theme.autoEra && Theme.manualEra === modelData.id)

                                Layout.fillWidth: true
                                implicitHeight: 28
                                radius: 8
                                color: selected ? Theme.accent : (eraM.containsMouse ? Theme.hoverBg : Theme.tileBg)
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: selected ? Theme.accentInk : Theme.fgSecondary
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.weight: selected ? Font.Bold : Font.Normal
                                }

                                MouseArea {
                                    id: eraM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: Theme.setEraMode(modelData.id)
                                }
                            }
                        }
                    }
                }

                // Weather + Telemetry Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 10
                        color: Theme.tileBg

                        ColumnLayout {
                            anchors {
                                fill: parent
                                margins: 10
                            }
                            spacing: 1

                            Text {
                                text: "FAMALICÃO · PT"
                                color: Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                font.letterSpacing: 1.0
                            }
                            RowLayout {
                                spacing: 6
                                Text {
                                    text: root.weatherIcon
                                    color: Theme.accent
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 15
                                }
                                Text {
                                    text: root.weatherTemp
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                }
                                Text {
                                    text: root.weatherDesc
                                    color: Theme.fgSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    Rectangle {
                        implicitWidth: 116
                        implicitHeight: 54
                        radius: 10
                        color: sysMonMouse.containsMouse ? Theme.hoverBg : Theme.tileBg
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        MouseArea {
                            id: sysMonMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.openBtop()
                        }

                        ColumnLayout {
                            anchors {
                                fill: parent
                                margins: 10
                            }
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "CPU"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 9 }
                                Item { Layout.fillWidth: true }
                                Text { text: root.cpuPercent + "%"; color: Theme.fgPrimary; font.family: Theme.fontMono; font.pixelSize: 10; font.weight: Font.Bold }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "RAM"; color: Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 9 }
                                Item { Layout.fillWidth: true }
                                Text { text: root.ramPercent + "%"; color: Theme.fgPrimary; font.family: Theme.fontMono; font.pixelSize: 10; font.weight: Font.Bold }
                            }
                        }
                    }
                }

                // Connectivity & DND (Tap = Toggle, Hold 450ms or Right-Click = Open Settings App)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Wi-Fi / Network
                    Rectangle {
                        id: netTile
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 10
                        clip: true
                        color: (root.netWired || root.wifiEnabled)
                            ? (netMouse.containsMouse ? Theme.activeBg : Theme.accentSoft)
                            : (netMouse.containsMouse ? Theme.hoverBg : Theme.tileBg)
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        property real holdProg: 0.0
                        NumberAnimation {
                            id: netHoldAnim
                            target: netTile
                            property: "holdProg"
                            from: 0.0; to: 1.0
                            duration: 450
                            onFinished: {
                                netTile.holdProg = 0.0;
                                root.openNetworkApp();
                            }
                        }

                        Column {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 10
                                rightMargin: 10
                            }
                            spacing: 3

                            RowLayout {
                                width: parent.width
                                Text {
                                    text: root.netWired ? "Ethernet" : "Wi-Fi"
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color: (root.netWired || root.wifiEnabled) ? Theme.accent : Theme.fgMuted
                                }
                            }
                            Text {
                                text: root.netWired ? "Connected" : (root.wifiEnabled ? "On · Hold cfg" : "Off")
                                color: Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                            }
                        }

                        Rectangle {
                            anchors { left: parent.left; bottom: parent.bottom }
                            height: 2
                            width: parent.width * netTile.holdProg
                            color: Theme.accent
                        }

                        MouseArea {
                            id: netMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            property bool held: false
                            onPressed: mouse => {
                                held = false;
                                if (mouse.button === Qt.LeftButton) netHoldAnim.restart();
                            }
                            onReleased: {
                                if (netHoldAnim.running) {
                                    netHoldAnim.stop();
                                    netTile.holdProg = 0.0;
                                }
                            }
                            onCanceled: {
                                netHoldAnim.stop();
                                netTile.holdProg = 0.0;
                            }
                            onPressAndHold: held = true
                            onClicked: mouse => {
                                if (held) return;
                                if (mouse.button === Qt.RightButton || root.netWired) {
                                    root.openNetworkApp();
                                } else {
                                    Networking.wifiEnabled = !Networking.wifiEnabled;
                                }
                            }
                        }
                    }

                    // Bluetooth
                    Rectangle {
                        id: btTile
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 10
                        clip: true
                        color: root.btEnabled
                            ? (btMouse.containsMouse ? Theme.activeBg : Theme.accentSoft)
                            : (btMouse.containsMouse ? Theme.hoverBg : Theme.tileBg)
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        property real holdProg: 0.0
                        NumberAnimation {
                            id: btHoldAnim
                            target: btTile
                            property: "holdProg"
                            from: 0.0; to: 1.0
                            duration: 450
                            onFinished: {
                                btTile.holdProg = 0.0;
                                root.openBluetoothApp();
                            }
                        }

                        Column {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 10
                                rightMargin: 10
                            }
                            spacing: 3

                            RowLayout {
                                width: parent.width
                                Text {
                                    text: "BT"
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color: root.btEnabled ? Theme.accent : Theme.fgMuted
                                }
                            }
                            Text {
                                text: !root.btEnabled ? "Off" : (root.btConnectedCount > 0 ? root.btConnectedCount + " active" : "On · Hold cfg")
                                color: Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                            }
                        }

                        Rectangle {
                            anchors { left: parent.left; bottom: parent.bottom }
                            height: 2
                            width: parent.width * btTile.holdProg
                            color: Theme.accent
                        }

                        MouseArea {
                            id: btMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            property bool held: false
                            onPressed: mouse => {
                                held = false;
                                if (mouse.button === Qt.LeftButton) btHoldAnim.restart();
                            }
                            onReleased: {
                                if (btHoldAnim.running) {
                                    btHoldAnim.stop();
                                    btTile.holdProg = 0.0;
                                }
                            }
                            onCanceled: {
                                btHoldAnim.stop();
                                btTile.holdProg = 0.0;
                            }
                            onPressAndHold: held = true
                            onClicked: mouse => {
                                if (held) return;
                                if (mouse.button === Qt.RightButton) {
                                    root.openBluetoothApp();
                                } else if (root.btAdapter) {
                                    root.btAdapter.enabled = !root.btAdapter.enabled;
                                }
                            }
                        }
                    }

                    // DND
                    Rectangle {
                        implicitWidth: 74
                        implicitHeight: 54
                        radius: 10
                        color: notifService.dnd
                            ? (dndMouse.containsMouse ? Theme.activeBg : Theme.accentSoft)
                            : (dndMouse.containsMouse ? Theme.hoverBg : Theme.tileBg)
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Column {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 10
                                rightMargin: 10
                            }
                            spacing: 3

                            RowLayout {
                                width: parent.width
                                Text {
                                    text: "DND"
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color: notifService.dnd ? Theme.accent : Theme.fgMuted
                                }
                            }
                            Text {
                                text: notifService.dnd ? "On" : "Off"
                                color: Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                            }
                        }

                        MouseArea {
                            id: dndMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: notifService.toggleDnd()
                        }
                    }
                }

                // Sound Output (Drag slider, tap icon to mute, Hold 450ms or Mixer button to open pulsemixer)
                Rectangle {
                    id: soundTile
                    Layout.fillWidth: true
                    implicitHeight: 62
                    radius: 10
                    clip: true
                    color: Theme.tileBg

                    property real holdProg: 0.0
                    NumberAnimation {
                        id: soundHoldAnim
                        target: soundTile
                        property: "holdProg"
                        from: 0.0; to: 1.0
                        duration: 450
                        onFinished: {
                            soundTile.holdProg = 0.0;
                            root.openAudioMixer();
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: mouse => {
                            if (mouse.button === Qt.LeftButton) soundHoldAnim.restart();
                            else if (mouse.button === Qt.RightButton) root.openAudioMixer();
                        }
                        onReleased: {
                            if (soundHoldAnim.running) {
                                soundHoldAnim.stop();
                                soundTile.holdProg = 0.0;
                            }
                        }
                        onCanceled: {
                            soundHoldAnim.stop();
                            soundTile.holdProg = 0.0;
                        }
                    }

                    ColumnLayout {
                        anchors {
                            fill: parent
                            margins: 11
                        }
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "SOUND OUTPUT"
                                color: Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                font.letterSpacing: 1.0
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: root.audioMuted ? "MUTED" : Math.round(root.audioVol * 100) + "%"
                                color: Theme.fgPrimary
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                implicitWidth: 22; implicitHeight: 22; radius: 7
                                color: muteM.containsMouse ? Theme.hoverBg : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: root.audioMuted ? "󰖁" : (root.audioVol < 0.45 ? "󰖀" : "󰕾")
                                    color: root.audioMuted ? Theme.fgMuted : Theme.accent
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 13
                                }
                                MouseArea {
                                    id: muteM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        if (root.sink && root.sink.audio) {
                                            root.sink.audio.muted = !root.sink.audio.muted;
                                        }
                                    }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 16

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 6
                                    radius: 3
                                    color: Theme.hoverBg

                                    Rectangle {
                                        height: parent.height
                                        radius: 3
                                        color: root.audioMuted ? Theme.fgMuted : Theme.accent
                                        width: parent.width * Math.min(1.0, root.audioVol)
                                        Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                                    }
                                }

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - width, parent.width * Math.min(1.0, root.audioVol) - width / 2))
                                    width: 12; height: 12; radius: 6
                                    color: Theme.fgPrimary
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
                                    onPositionChanged: mouse => { if (pressed) setFromX(mouse.x); }
                                }
                            }

                            Rectangle {
                                implicitWidth: mixTxt.implicitWidth + 10; implicitHeight: 20; radius: 6
                                color: mixM.containsMouse ? Theme.hoverBg : "transparent"
                                Text { id: mixTxt; anchors.centerIn: parent; text: "Mixer"; color: Theme.fgSecondary; font.family: Theme.fontMono; font.pixelSize: 9 }
                                MouseArea { id: mixM; anchors.fill: parent; hoverEnabled: true; onClicked: root.openAudioMixer() }
                            }
                        }
                    }

                    Rectangle {
                        anchors { left: parent.left; bottom: parent.bottom }
                        height: 2
                        width: parent.width * soundTile.holdProg
                        color: Theme.accent
                    }
                }

                // Bottom quick row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: 8
                        color: pwrBtnM.containsMouse ? Theme.hoverBg : Theme.tileBg

                        Text {
                            anchors.centerIn: parent
                            text: "⏻  Power Menu"
                            color: pwrBtnM.containsMouse ? Theme.fgPrimary : Theme.fgSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: pwrBtnM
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
