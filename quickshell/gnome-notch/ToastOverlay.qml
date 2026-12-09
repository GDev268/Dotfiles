import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications

PanelWindow {
    id: root

    required property var service
    required property var targetScreen

    screen: targetScreen
    visible: service.activeToasts.length > 0 && !service.popoverOpen
    color: "transparent"

    anchors {
        top: true
    }

    margins {
        top: 38
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-toast"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    implicitWidth: 404
    implicitHeight: Math.max(1, toastColumn.implicitHeight + 16)

    ColumnLayout {
        id: toastColumn
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 4
        }
        spacing: 8

        Repeater {
            model: service.activeToasts

            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property var notif: modelData.notif
                readonly property bool isCritical: notif && notif.urgency === NotificationUrgency.Critical
                property real enterProgress: 0.0

                Component.onCompleted: enterAnim.restart()

                NumberAnimation {
                    id: enterAnim
                    target: card
                    property: "enterProgress"
                    from: 0.0
                    to: 1.0
                    duration: 240
                    easing.type: Easing.OutCubic
                }

                Layout.fillWidth: true
                implicitHeight: cardInner.implicitHeight + 22
                radius: 18
                color: Theme.glassSurface
                opacity: enterProgress
                transformOrigin: Item.Top
                scale: 0.93 + 0.07 * enterProgress
                transform: Translate {
                    y: (1.0 - card.enterProgress) * -14
                }

                HoverHandler {
                    onHoveredChanged: service.setToastHovered(card.modelData.id, hovered)
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            service.removeToast(card.modelData.id);
                            return;
                        }
                        if (card.notif && card.notif.actions) {
                            for (const act of card.notif.actions) {
                                if (act.identifier === "default") {
                                    act.invoke();
                                    service.removeToast(card.modelData.id);
                                    return;
                                }
                            }
                        }
                        service.removeToast(card.modelData.id);
                    }
                }

                ColumnLayout {
                    id: cardInner
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 11
                    }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        ClippingRectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignTop
                            radius: 9
                            color: Qt.rgba(1, 1, 1, 0.08)

                            Image {
                                anchors.fill: parent
                                visible: card.notif && card.notif.image !== ""
                                source: card.notif ? card.notif.image : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 24
                                visible: !(card.notif && card.notif.image !== "") && source !== ""
                                source: service.resolveIcon(card.notif)
                                asynchronous: true
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !(card.notif && card.notif.image !== "") && service.resolveIcon(card.notif) === ""
                                text: "󰂚"
                                color: "#a7abb3"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 16
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: card.notif && card.notif.appName ? card.notif.appName : "Notification"
                                    color: "#9aa2af"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: card.isCritical
                                    implicitWidth: critLabel.implicitWidth + 10
                                    implicitHeight: 16
                                    radius: 8
                                    color: Qt.rgba(201 / 255, 123 / 255, 123 / 255, 0.22)

                                    Text {
                                        id: critLabel
                                        anchors.centerIn: parent
                                        text: "Urgent"
                                        color: Theme.dangerMuted
                                        font.family: Theme.fontUi
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: card.notif ? card.notif.summary : ""
                                color: "#f5f7fa"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: card.notif ? card.notif.body : ""
                                textFormat: Text.StyledText
                                color: "#c0c6d0"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            Layout.alignment: Qt.AlignTop
                            radius: 11
                            color: closeMouse.containsMouse
                                ? Qt.rgba(1, 1, 1, 0.16)
                                : Qt.rgba(1, 1, 1, 0.07)

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: closeMouse.containsMouse ? "#ffffff" : "#9aa2af"
                                font.pixelSize: 11
                            }

                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: service.dismissToastAndNotification(card.notif)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: {
                            if (!card.notif || !card.notif.actions) return false;
                            return card.notif.actions.some(a => a.identifier !== "default");
                        }

                        Repeater {
                            model: card.notif ? card.notif.actions.filter(a => a.identifier !== "default") : []

                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 28
                                radius: 8
                                color: actMouse.containsMouse
                                    ? Theme.glassActive
                                    : Theme.glassTile

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.text
                                    color: "#e8ecf2"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    id: actMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        modelData.invoke();
                                        service.removeToast(card.modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
