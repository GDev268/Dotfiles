import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications

PanelWindow {
    id: root

    required property var service
    required property var targetScreen

    property real nowMs: Date.now()
    property real lastFocusClearMs: 0

    property bool showing: service.popoverOpen
    property real animProgress: 0.0

    // Calendar state (month is 0-11)
    property int todayYear: 2026
    property int todayMonth: 0
    property int todayDay: 1
    property int viewYear: 2026
    property int viewMonth: 0
    property int selectedYear: 2026
    property int selectedMonth: 0
    property int selectedDay: 1

    // Persistent in-memory EDS cache across open/close
    property var monthCache: ({})
    property var upcomingEvents: []
    property bool eventsLoading: false

    readonly property var currentMonthData: monthCache[isoViewMonth()] || null
    readonly property var markedDays: currentMonthData ? (currentMonthData.markedDays || []) : []
    readonly property var selectedDayEvents: {
        if (!currentMonthData || !currentMonthData.eventsByDay) return [];
        return currentMonthData.eventsByDay[isoSelectedDate()] || [];
    }
    readonly property bool viewingToday: selectedYear === todayYear && selectedMonth === todayMonth && selectedDay === todayDay
    readonly property bool showingUpcomingFallback: viewingToday && selectedDayEvents.length === 0 && upcomingEvents.length > 0
    readonly property var displayedEvents: showingUpcomingFallback ? upcomingEvents : selectedDayEvents

    readonly property var activePlayer: {
        const players = Mpris.players.values;
        if (!players || players.length === 0) return null;
        for (const p of players) {
            if (p.playbackState === MprisPlaybackState.Playing) return p;
        }
        return players[0];
    }

    screen: targetScreen
    visible: showing || animProgress > 0.01
    color: "transparent"

    anchors {
        top: true
    }

    margins {
        top: 34
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-popover"
    WlrLayershell.keyboardFocus: service.popoverOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: 644
    implicitHeight: Math.min(500, Math.max(380, mainRow.implicitHeight + 48))

    function pad2(n: int): string {
        return n < 10 ? "0" + n : String(n);
    }

    function isoSelectedDate(): string {
        return selectedYear + "-" + pad2(selectedMonth + 1) + "-" + pad2(selectedDay);
    }

    function isoViewMonth(): string {
        return viewYear + "-" + pad2(viewMonth + 1);
    }

    function syncToday(): void {
        const d = new Date();
        todayYear = d.getFullYear();
        todayMonth = d.getMonth();
        todayDay = d.getDate();
    }

    function jumpToToday(): void {
        syncToday();
        viewYear = todayYear;
        viewMonth = todayMonth;
        selectedYear = todayYear;
        selectedMonth = todayMonth;
        selectedDay = todayDay;
        if (!monthCache[isoViewMonth()]) {
            fetchMonth(false);
        }
    }

    function shiftMonth(delta: int): void {
        let m = viewMonth + delta;
        let y = viewYear;
        if (m < 0) {
            m = 11;
            y -= 1;
        } else if (m > 11) {
            m = 0;
            y += 1;
        }
        viewYear = y;
        viewMonth = m;
        if (!monthCache[isoViewMonth()]) {
            fetchMonth(false);
        }
    }

    function selectCell(cell): void {
        const monthChanged = (cell.year !== viewYear || cell.month !== viewMonth);
        selectedYear = cell.year;
        selectedMonth = cell.month;
        selectedDay = cell.day;
        viewYear = cell.year;
        viewMonth = cell.month;
        if (monthChanged && !monthCache[isoViewMonth()]) {
            fetchMonth(false);
        }
    }

    function buildCalendarCells(y: int, m: int): var {
        const firstDay = new Date(y, m, 1);
        const leadOffset = (firstDay.getDay() + 6) % 7;
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const prevMonthDays = new Date(y, m, 0).getDate();

        const cells = [];
        for (let i = 0; i < 42; i++) {
            let cy = y;
            let cm = m;
            let cd = 0;
            let inMonth = false;

            if (i < leadOffset) {
                cd = prevMonthDays - leadOffset + i + 1;
                cm = m - 1;
                if (cm < 0) {
                    cm = 11;
                    cy = y - 1;
                }
            } else if (i < leadOffset + daysInMonth) {
                cd = i - leadOffset + 1;
                inMonth = true;
            } else {
                cd = i - (leadOffset + daysInMonth) + 1;
                cm = m + 1;
                if (cm > 11) {
                    cm = 0;
                    cy = y + 1;
                }
            }

            cells.push({
                year: cy,
                month: cm,
                day: cd,
                inMonth: inMonth
            });
        }
        return cells;
    }

    function monthYearLabel(y: int, m: int): string {
        const names = [
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December"
        ];
        return names[m] + " " + y;
    }

    function selectedDateLabel(): string {
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return months[selectedMonth] + " " + selectedDay;
    }

    function todayWeekdayLabel(): string {
        const d = new Date(todayYear, todayMonth, todayDay);
        const weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        return weekdays[d.getDay()];
    }

    function todayShortDateLabel(): string {
        const months = [
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December"
        ];
        return months[todayMonth] + " " + todayDay;
    }

    function fetchMonth(syncRemote: bool): void {
        if (edsProcess.running) return;
        eventsLoading = true;
        const cmd = [
            "python3",
            Quickshell.shellDir + "/eds-events.py",
            "--month", isoViewMonth()
        ];
        if (syncRemote) {
            cmd.push("--sync");
        }
        edsProcess.command = cmd;
        edsProcess.running = true;
    }

    Component.onCompleted: {
        syncToday();
        viewYear = todayYear;
        viewMonth = todayMonth;
        selectedYear = todayYear;
        selectedMonth = todayMonth;
        selectedDay = todayDay;
        fetchMonth(true);
    }

    Connections {
        target: service
        function onPopoverOpenChanged(): void {
            if (service.popoverOpen) {
                root.showing = true;
                root.nowMs = Date.now();
                root.jumpToToday();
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
        duration: 240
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
            script: {
                if (!service.popoverOpen) {
                    root.showing = false;
                }
            }
        }
    }

    HyprlandFocusGrab {
        active: service.popoverOpen
        windows: [root]
        onCleared: {
            root.lastFocusClearMs = Date.now();
            service.popoverOpen = false;
        }
    }

    Timer {
        interval: 600000
        repeat: true
        running: true
        onTriggered: root.fetchMonth(true)
    }

    Timer {
        interval: 30000
        repeat: true
        running: service.popoverOpen
        onTriggered: root.nowMs = Date.now()
    }

    Timer {
        interval: 1000
        repeat: true
        running: service.popoverOpen && root.activePlayer !== null && root.activePlayer.playbackState === MprisPlaybackState.Playing
        onTriggered: {
            if (root.activePlayer && root.activePlayer.positionSupported) {
                root.activePlayer.positionChanged();
            }
        }
    }

    Process {
        id: edsProcess
        stdout: StdioCollector {
            onStreamFinished: {
                root.eventsLoading = false;
                try {
                    const parsed = JSON.parse(this.text || "{}");
                    if (parsed.month) {
                        const nextCache = Object.assign({}, root.monthCache);
                        nextCache[parsed.month] = {
                            markedDays: parsed.markedDays || [],
                            eventsByDay: parsed.eventsByDay || {}
                        };
                        root.monthCache = nextCache;
                    }
                    if (parsed.upcoming !== undefined) {
                        root.upcomingEvents = parsed.upcoming || [];
                    }
                } catch (e) {}
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: service.popoverOpen = false

        Rectangle {
            id: shellCard
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: 8
                rightMargin: 8
                topMargin: 4 + (1.0 - root.animProgress) * -14
                bottomMargin: 8
            }
            height: parent.height - 14
            radius: 22
            color: Theme.glassSurface
            opacity: root.animProgress
            transformOrigin: Item.Top
            scale: 0.94 + 0.06 * root.animProgress

            RowLayout {
                id: mainRow
                anchors {
                    fill: parent
                    margins: 18
                }
                spacing: 18

                // ================= LEFT: MEDIA + NOTIFICATIONS =================
                ColumnLayout {
                    Layout.preferredWidth: 312
                    Layout.fillHeight: true
                    spacing: 12

                    // Borderless minimal MPRIS strip
                    ColumnLayout {
                        visible: root.activePlayer !== null
                        Layout.fillWidth: true
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ClippingRectangle {
                                Layout.preferredWidth: 42
                                Layout.preferredHeight: 42
                                radius: 10
                                color: Qt.rgba(1, 1, 1, 0.07)

                                Image {
                                    anchors.fill: parent
                                    visible: root.activePlayer && root.activePlayer.trackArtUrl !== ""
                                    source: root.activePlayer ? root.activePlayer.trackArtUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !(root.activePlayer && root.activePlayer.trackArtUrl !== "")
                                    text: "󰎈"
                                    color: "#8e96a3"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 18
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: root.activePlayer && root.activePlayer.trackTitle
                                        ? root.activePlayer.trackTitle
                                        : "Playing"
                                    color: "#f5f7fa"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.activePlayer ? (root.activePlayer.trackArtist || root.activePlayer.identity || "") : ""
                                    color: "#8b93a1"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            RowLayout {
                                spacing: 2

                                Rectangle {
                                    implicitWidth: 26
                                    implicitHeight: 26
                                    radius: 13
                                    color: prevMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                    opacity: root.activePlayer && root.activePlayer.canGoPrevious ? 0.9 : 0.3

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒮"
                                        color: "#f5f7fa"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    MouseArea {
                                        id: prevMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: if (root.activePlayer && root.activePlayer.canGoPrevious) root.activePlayer.previous()
                                    }
                                }

                                Rectangle {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: 14
                                    color: playMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.activePlayer && root.activePlayer.playbackState === MprisPlaybackState.Playing ? "󰏤" : "󰐊"
                                        color: "#ffffff"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: playMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: if (root.activePlayer && root.activePlayer.canTogglePlaying) root.activePlayer.togglePlaying()
                                    }
                                }

                                Rectangle {
                                    implicitWidth: 26
                                    implicitHeight: 26
                                    radius: 13
                                    color: nextMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                    opacity: root.activePlayer && root.activePlayer.canGoNext ? 0.9 : 0.3

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒭"
                                        color: "#f5f7fa"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    MouseArea {
                                        id: nextMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: if (root.activePlayer && root.activePlayer.canGoNext) root.activePlayer.next()
                                    }
                                }
                            }
                        }

                        // Razor-thin progress bar
                        Rectangle {
                            visible: root.activePlayer && root.activePlayer.lengthSupported && root.activePlayer.length > 0
                            Layout.fillWidth: true
                            implicitHeight: 2
                            radius: 1
                            color: Qt.rgba(1, 1, 1, 0.10)

                            Rectangle {
                                height: parent.height
                                radius: 1
                                color: Theme.frost
                                width: {
                                    if (!root.activePlayer || !root.activePlayer.length || root.activePlayer.length <= 0) return 0;
                                    const ratio = Math.max(0, Math.min(1, root.activePlayer.position / root.activePlayer.length));
                                    return parent.width * ratio;
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            implicitHeight: 1
                            color: Qt.rgba(1, 1, 1, 0.07)
                        }
                    }

                    // Minimal Notifications Header (with inline DND & Clear)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "Notifications"
                            color: "#f5f7fa"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        Text {
                            visible: service.count > 0
                            text: String(service.count)
                            color: Theme.frost
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Item { Layout.fillWidth: true }

                        // Quiet DND pill
                        Rectangle {
                            implicitWidth: 26
                            implicitHeight: 24
                            radius: 8
                            color: service.dnd
                                ? Theme.glassActive
                                : (dndMouse.containsMouse ? Theme.glassHover : "transparent")

                            Text {
                                anchors.centerIn: parent
                                text: service.dnd ? "󰂛" : "󰂚"
                                color: service.dnd ? Theme.frost : Theme.fgSecondary
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: dndMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: service.toggleDnd()
                            }
                        }

                        // Quiet borderless Clear
                        Rectangle {
                            visible: service.count > 0
                            implicitWidth: clearTxt.implicitWidth + 12
                            implicitHeight: 24
                            radius: 8
                            color: clearMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                            Text {
                                id: clearTxt
                                anchors.centerIn: parent
                                text: "Clear"
                                color: clearMouse.containsMouse ? "#f5f7fa" : "#8b93a1"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: service.clearAll()
                            }
                        }
                    }

                    // Notifications List
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 220

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            visible: service.count === 0

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: service.dnd ? "󰂛" : "󰂚"
                                color: "#4e5561"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 24
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: service.dnd ? "Do Not Disturb" : "All caught up"
                                color: "#6e7684"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                            }
                        }

                        Flickable {
                            id: notifScroll
                            anchors.fill: parent
                            visible: service.count > 0
                            clip: true
                            contentWidth: width
                            contentHeight: notifListCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: notifListCol
                                width: notifScroll.width
                                spacing: 4

                                Repeater {
                                    model: service.notifications

                                    delegate: Rectangle {
                                        id: histItem
                                        required property var modelData
                                        readonly property var notif: modelData

                                        Layout.fillWidth: true
                                        implicitHeight: histInner.implicitHeight + 16
                                        radius: 12
                                        color: histHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.025)

                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        HoverHandler { id: histHover }

                                        ColumnLayout {
                                            id: histInner
                                            anchors {
                                                left: parent.left
                                                right: parent.right
                                                top: parent.top
                                                margins: 8
                                            }
                                            spacing: 5

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 9

                                                ClippingRectangle {
                                                    Layout.preferredWidth: 28
                                                    Layout.preferredHeight: 28
                                                    Layout.alignment: Qt.AlignTop
                                                    radius: 7
                                                    color: Qt.rgba(1, 1, 1, 0.06)

                                                    Image {
                                                        anchors.fill: parent
                                                        visible: histItem.notif && histItem.notif.image !== ""
                                                        source: histItem.notif ? histItem.notif.image : ""
                                                        fillMode: Image.PreserveAspectCrop
                                                        asynchronous: true
                                                    }

                                                    IconImage {
                                                        anchors.centerIn: parent
                                                        implicitSize: 18
                                                        visible: !(histItem.notif && histItem.notif.image !== "") && source !== ""
                                                        source: service.resolveIcon(histItem.notif)
                                                        asynchronous: true
                                                    }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: !(histItem.notif && histItem.notif.image !== "") && service.resolveIcon(histItem.notif) === ""
                                                        text: "󰂚"
                                                        color: "#7f8894"
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 6

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: histItem.notif && histItem.notif.appName ? histItem.notif.appName : "Notification"
                                                            color: "#8b93a1"
                                                            font.family: "Adwaita Sans"
                                                            font.pixelSize: 10
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            text: histItem.notif ? service.formatRelativeTime(histItem.notif.id, root.nowMs) : ""
                                                            color: "#67707e"
                                                            font.family: "Adwaita Sans"
                                                            font.pixelSize: 10
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        visible: text.length > 0
                                                        text: histItem.notif ? histItem.notif.summary : ""
                                                        color: "#f5f7fa"
                                                        font.family: "Adwaita Sans"
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        visible: text.length > 0
                                                        text: histItem.notif ? histItem.notif.body : ""
                                                        textFormat: Text.StyledText
                                                        color: "#adb5c2"
                                                        font.family: "Adwaita Sans"
                                                        font.pixelSize: 11
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.preferredWidth: 20
                                                    Layout.preferredHeight: 20
                                                    Layout.alignment: Qt.AlignTop
                                                    radius: 10
                                                    opacity: histHover.hovered || histCloseMouse.containsMouse ? 1.0 : 0.35
                                                    color: histCloseMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "✕"
                                                        color: "#aeb5c0"
                                                        font.pixelSize: 10
                                                    }

                                                    MouseArea {
                                                        id: histCloseMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        onClicked: service.dismissToastAndNotification(histItem.notif)
                                                    }
                                                }
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                visible: {
                                                    if (!histItem.notif || !histItem.notif.actions) return false;
                                                    return histItem.notif.actions.some(a => a.identifier !== "default");
                                                }

                                                Repeater {
                                                    model: histItem.notif ? histItem.notif.actions.filter(a => a.identifier !== "default") : []

                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        Layout.fillWidth: true
                                                        implicitHeight: 22
                                                        radius: 6
                                                        color: histActMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: modelData.text
                                                            color: "#e8ecf2"
                                                            font.family: "Adwaita Sans"
                                                            font.pixelSize: 10
                                                            elide: Text.ElideRight
                                                        }

                                                        MouseArea {
                                                            id: histActMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            onClicked: {
                                                                modelData.invoke();
                                                                service.popoverOpen = false;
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
                    }
                }

                // Hairline vertical divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: Qt.rgba(1, 1, 1, 0.08)
                }

                // ================= RIGHT: CALENDAR + EVENTS =================
                ColumnLayout {
                    Layout.preferredWidth: 276
                    Layout.fillHeight: true
                    spacing: 10

                    // Clean typographic date header + ghost controls
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                text: root.todayWeekdayLabel()
                                color: "#8b93a1"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }

                            Text {
                                text: root.todayShortDateLabel()
                                color: "#f5f7fa"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                            }
                        }

                        Rectangle {
                            visible: !root.viewingToday
                            implicitWidth: todayBtnLbl.implicitWidth + 12
                            implicitHeight: 24
                            radius: 7
                            color: todayMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                            Text {
                                id: todayBtnLbl
                                anchors.centerIn: parent
                                text: "Today"
                                color: Theme.frost
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }

                            MouseArea {
                                id: todayMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.jumpToToday()
                            }
                        }

                        Rectangle {
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 8
                            opacity: root.eventsLoading ? 0.4 : 0.85
                            color: syncMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰑐"
                                color: "#aeb5c0"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: syncMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.fetchMonth(true)
                            }
                        }

                        Rectangle {
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 8
                            color: openCalMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰃭"
                                color: "#aeb5c0"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
                            }

                            MouseArea {
                                id: openCalMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    service.popoverOpen = false;
                                    Quickshell.execDetached(["gnome-calendar"]);
                                }
                            }
                        }
                    }

                    // Borderless month grid
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true

                            Rectangle {
                                implicitWidth: 24
                                implicitHeight: 24
                                radius: 12
                                color: prevMoMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "‹"
                                    color: "#aeb5c0"
                                    font.pixelSize: 15
                                }

                                MouseArea {
                                    id: prevMoMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.shiftMonth(-1)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.monthYearLabel(root.viewYear, root.viewMonth)
                                color: "#dde4e8"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                implicitWidth: 24
                                implicitHeight: 24
                                radius: 12
                                color: nextMoMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "›"
                                    color: "#aeb5c0"
                                    font.pixelSize: 15
                                }

                                MouseArea {
                                    id: nextMoMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.shiftMonth(1)
                                }
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 7
                            rowSpacing: 2
                            columnSpacing: 2

                            Repeater {
                                model: ["M", "T", "W", "T", "F", "S", "S"]
                                delegate: Text {
                                    required property string modelData
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    color: "#67707e"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                            }

                            Repeater {
                                model: root.buildCalendarCells(root.viewYear, root.viewMonth)

                                delegate: Item {
                                    id: dayCell
                                    required property var modelData
                                    readonly property bool isToday: modelData.year === root.todayYear && modelData.month === root.todayMonth && modelData.day === root.todayDay
                                    readonly property bool isSelected: modelData.year === root.selectedYear && modelData.month === root.selectedMonth && modelData.day === root.selectedDay
                                    readonly property bool hasEvent: modelData.inMonth && root.markedDays.indexOf(modelData.day) !== -1

                                    Layout.fillWidth: true
                                    implicitHeight: 28

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 26
                                        height: 26
                                        radius: 13
                                        color: {
                                            if (dayCell.isToday) return Theme.frost;
                                            if (dayCell.isSelected) return Theme.glassActive;
                                            if (dayMouse.containsMouse) return Theme.glassHover;
                                            return "transparent";
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: String(dayCell.modelData.day)
                                            color: {
                                                if (dayCell.isToday) return Theme.frostInk;
                                                if (!dayCell.modelData.inMonth) return "#49505c";
                                                return Theme.fgPrimary;
                                            }
                                            font.family: Theme.fontUi
                                            font.pixelSize: 11
                                            font.weight: dayCell.isToday || dayCell.isSelected ? Font.DemiBold : Font.Normal
                                        }

                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 2
                                            width: 3
                                            height: 3
                                            radius: 2
                                            visible: dayCell.hasEvent
                                            color: dayCell.isToday ? Theme.frostInk : Theme.frostSubtle
                                        }
                                    }

                                    MouseArea {
                                        id: dayMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: root.selectCell(dayCell.modelData)
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }

                    // Minimal Events Section
                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (root.showingUpcomingFallback) return "Upcoming";
                            if (root.viewingToday) return "Today";
                            return root.selectedDateLabel();
                        }
                        color: "#8b93a1"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 64

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            visible: root.displayedEvents.length === 0
                            text: root.eventsLoading ? "Syncing..." : "No events"
                            color: "#67707e"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                        }

                        Flickable {
                            id: eventsScroll
                            anchors.fill: parent
                            visible: root.displayedEvents.length > 0
                            clip: true
                            contentWidth: width
                            contentHeight: eventsCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: eventsCol
                                width: eventsScroll.width
                                spacing: 6

                                Repeater {
                                    model: root.displayedEvents

                                    delegate: RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            Layout.preferredWidth: 3
                                            Layout.preferredHeight: 24
                                            radius: 2
                                            color: Theme.frostSubtle
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.summary || ""
                                                color: "#f5f7fa"
                                                font.family: "Adwaita Sans"
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: {
                                                    const prefix = modelData.dateLabel ? modelData.dateLabel + " · " : "";
                                                    return prefix + modelData.time;
                                                }
                                                color: "#8b93a1"
                                                font.family: "Adwaita Sans"
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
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
    }
}
