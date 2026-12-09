import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

PanelWindow {
    id: home

    required property var modelData

    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property bool isEmptyWorkspace: {
        if (!hyprMonitor || !hyprMonitor.activeWorkspace) return false;
        const tops = hyprMonitor.activeWorkspace.toplevels.values;
        return !tops || tops.length === 0;
    }

    readonly property var activePlayer: {
        const players = Mpris.players.values;
        if (!players || players.length === 0) return null;
        for (const p of players) {
            if (p.playbackState === MprisPlaybackState.Playing) return p;
        }
        return null;
    }
    readonly property bool mediaPlaying: activePlayer !== null

    readonly property var sink: Pipewire.defaultAudioSink
    property real leftLevel: 0.0
    property real rightLevel: 0.0

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    PwNodePeakMonitor {
        id: peakMonitor
        node: home.sink
        enabled: home.isEmptyWorkspace && home.mediaPlaying && home.sink !== null
        onPeaksChanged: {
            const p = peakMonitor.peaks;
            if (!p || p.length === 0) {
                home.leftLevel = 0;
                home.rightLevel = 0;
            } else if (p.length === 1) {
                home.leftLevel = Math.min(1.0, p[0]);
                home.rightLevel = Math.min(1.0, p[0]);
            } else {
                home.leftLevel = Math.min(1.0, p[0]);
                home.rightLevel = Math.min(1.0, p[1]);
            }
        }
    }

    Behavior on leftLevel { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
    Behavior on rightLevel { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    screen: modelData
    color: "transparent"
    visible: container.opacity > 0.01

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "gnome-notch-home"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {}

    Item {
        id: container
        anchors.fill: parent
        opacity: home.isEmptyWorkspace ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutCubic
            }
        }

        // Centered clock + dynamic lerp media block
        Item {
            id: centerBlock
            anchors.centerIn: parent
            width: 520
            height: 220

            // Clock block: smoothly lerps upward when media plays, back to center when paused/stopped
            Column {
                id: clockBlock
                anchors.horizontalCenter: parent.horizontalCenter
                y: home.mediaPlaying ? 12 : 54
                spacing: 4

                Behavior on y {
                    NumberAnimation {
                        duration: 420
                        easing.type: Easing.OutCubic
                    }
                }

                // Wide-tracked Space Mono kicker centered (discrete slide-in on era change)
                Row {
                    id: kickerRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    property real shiftX: 0
                    transform: Translate { x: kickerRow.shiftX }

                    ParallelAnimation {
                        id: kickerEraAnim
                        NumberAnimation {
                            target: kickerRow
                            property: "shiftX"
                            from: -8
                            to: 0
                            duration: 420
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: kickerRow
                            property: "opacity"
                            from: 0.45
                            to: 1.0
                            duration: 380
                            easing.type: Easing.OutCubic
                        }
                    }

                    Connections {
                        target: Theme
                        function onActiveEraChanged(): void {
                            if (home.isEmptyWorkspace) kickerEraAnim.restart();
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: Theme.accent
                        Behavior on color { ColorAnimation { duration: Theme.animEra } }
                    }

                    Text {
                        text: Qt.formatDateTime(clock.date, "ddd dd MMM").toUpperCase() + "  ·  " + Theme.eraLabel
                        color: Theme.fgSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.letterSpacing: 2.2
                        Behavior on color { ColorAnimation { duration: Theme.animEra } }
                    }
                }

                // Bold 84px Space Grotesk clock centered
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: Theme.fgPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: 84
                    font.weight: Font.Bold
                    font.letterSpacing: -3
                    Behavior on color { ColorAnimation { duration: Theme.animEra } }
                }
            }

            // Sonic CD Rotating Disc + Real PipeWire Stereo Channel Blade Meter
            Item {
                id: mediaBlock
                anchors.horizontalCenter: parent.horizontalCenter
                y: 136
                width: 480
                height: 68
                opacity: home.mediaPlaying ? 1.0 : 0.0
                scale: home.mediaPlaying ? 1.0 : 0.96

                Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

                Column {
                    anchors.centerIn: parent
                    spacing: 12

                    // Rotating CD Disc + Track/Artist
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 14

                        // 46x46 Rotating CD Disc
                        Item {
                            id: cdDisc
                            width: 46
                            height: 46
                            anchors.verticalCenter: parent.verticalCenter

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 7500
                                loops: Animation.Infinite
                                running: home.isEmptyWorkspace && home.mediaPlaying
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: 23
                                color: Theme.surfaceBg

                                Image {
                                    anchors.fill: parent
                                    visible: home.activePlayer && home.activePlayer.trackArtUrl !== ""
                                    source: home.activePlayer ? home.activePlayer.trackArtUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                // Fallback brushed disc groove if no art
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: !(home.activePlayer && home.activePlayer.trackArtUrl !== "")
                                    width: 30
                                    height: 30
                                    radius: 15
                                    color: Theme.activeBg
                                }
                            }

                            // Center spindle ring & hole
                            Rectangle {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                radius: 8
                                color: Qt.rgba(1, 1, 1, 0.14)
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 10
                                height: 10
                                radius: 5
                                color: Theme.wallpaperBg
                                Behavior on color { ColorAnimation { duration: 700 } }
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: 280
                                text: home.activePlayer ? (home.activePlayer.trackTitle || "Playing") : ""
                                color: Theme.fgPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Behavior on color { ColorAnimation { duration: Theme.animEra } }
                            }

                            Text {
                                width: 280
                                text: {
                                    if (!home.activePlayer) return "";
                                    const parts = [];
                                    if (home.activePlayer.trackArtist) parts.push(home.activePlayer.trackArtist);
                                    if (home.activePlayer.identity) parts.push(home.activePlayer.identity);
                                    return parts.join(" · ");
                                }
                                color: Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                Behavior on color { ColorAnimation { duration: Theme.animEra } }
                            }
                        }
                    }

                    // Sonic CD Sound-Test Stereo Channel Intensity Speed-Blades (L / R)
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10

                        // Left Channel (8 slanted blades expanding from center-out)
                        Row {
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                text: "L"
                                color: Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Repeater {
                                model: 8
                                delegate: Item {
                                    required property int index
                                    // Index 7 is closest to center (lowest threshold), 0 is outer crest
                                    readonly property real thresh: (7 - index + 1) / 8.0
                                    readonly property bool active: home.leftLevel >= thresh * 0.82
                                    readonly property bool crest: index <= 1 && active

                                    width: 8
                                    height: 10
                                    anchors.verticalCenter: parent.verticalCenter

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 5
                                        height: active ? 10 : 5
                                        radius: 2
                                        rotation: 16
                                        color: crest
                                            ? Theme.accent
                                            : (active ? Theme.fgPrimary : Qt.rgba(1, 1, 1, 0.14))

                                        Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                    }
                                }
                            }
                        }

                        // Center divider dot
                        Rectangle {
                            width: 4
                            height: 4
                            radius: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.accent
                            Behavior on color { ColorAnimation { duration: Theme.animEra } }
                        }

                        // Right Channel (8 slanted blades expanding from center-out)
                        Row {
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                                model: 8
                                delegate: Item {
                                    required property int index
                                    readonly property real thresh: (index + 1) / 8.0
                                    readonly property bool active: home.rightLevel >= thresh * 0.82
                                    readonly property bool crest: index >= 6 && active

                                    width: 8
                                    height: 10
                                    anchors.verticalCenter: parent.verticalCenter

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 5
                                        height: active ? 10 : 5
                                        radius: 2
                                        rotation: -16
                                        color: crest
                                            ? Theme.accent
                                            : (active ? Theme.fgPrimary : Qt.rgba(1, 1, 1, 0.14))

                                        Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                    }
                                }
                            }

                            Text {
                                text: "R"
                                color: Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }
        }
    }
}
