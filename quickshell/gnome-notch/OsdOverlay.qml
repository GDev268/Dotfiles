import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pipewire

PanelWindow {
    id: root

    required property var targetScreen

    property bool osdActive: false
    property real animProgress: 0.0
    property string osdIcon: "󰕾"
    property real osdValue: 0.0
    property bool osdMuted: false
    property bool initialized: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real sinkVol: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool sinkMuted: sink && sink.audio ? sink.audio.muted : false

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    function show(icon: string, value: real, muted: bool): void {
        osdIcon = icon;
        osdValue = Math.max(0.0, Math.min(1.0, value));
        osdMuted = muted;
        osdActive = true;
        openAnim.restart();
        hideTimer.restart();
    }

    function showVolume(): void {
        if (!initialized) return;
        const icon = sinkMuted ? "󰖁" : (sinkVol < 0.45 ? "󰖀" : "󰕾");
        show(icon, Math.min(1.0, sinkVol), sinkMuted);
    }

    onSinkVolChanged: showVolume()
    onSinkMutedChanged: showVolume()

    Timer {
        interval: 1200
        running: true
        repeat: false
        onTriggered: root.initialized = true
    }

    Timer {
        id: hideTimer
        interval: 1600
        repeat: false
        onTriggered: closeAnim.restart()
    }

    NumberAnimation {
        id: openAnim
        target: root
        property: "animProgress"
        to: 1.0
        duration: 180
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: root
            property: "animProgress"
            to: 0.0
            duration: 160
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: root.osdActive = false
        }
    }

    screen: targetScreen
    visible: osdActive || animProgress > 0.01
    color: "transparent"

    anchors {
        top: true
    }

    margins {
        top: 42
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    implicitWidth: 224
    implicitHeight: 46

    Rectangle {
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: 4 + (1.0 - root.animProgress) * -10
        }
        width: 212
        height: 36
        radius: 18
        color: Theme.glassDeep
        opacity: root.animProgress
        scale: 0.94 + 0.06 * root.animProgress

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 14
                rightMargin: 14
            }
            spacing: 10

            Text {
                text: root.osdIcon
                color: root.osdMuted ? Theme.fgMuted : Theme.fgPrimary
                font.family: Theme.fontIcon
                font.pixelSize: 14
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 5
                radius: 3
                color: Theme.glassHover

                Rectangle {
                    height: parent.height
                    radius: 3
                    color: root.osdMuted ? Theme.fgMuted : Theme.frost
                    width: parent.width * root.osdValue

                    Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }
            }

            Text {
                Layout.preferredWidth: 30
                horizontalAlignment: Text.AlignRight
                text: root.osdMuted ? "—" : Math.round(root.osdValue * 100) + "%"
                color: Theme.fgSecondary
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }
    }
}
