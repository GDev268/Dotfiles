import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications

PanelWindow {
    id: notchWin

    required property var modelData
    required property var notifService
    required property var shellState
    required property var focusTimer
    required property var targetScreen

    readonly property bool isTargetScreen: modelData === targetScreen
    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property bool monitorFullscreen: {
        if (!hyprMonitor || !hyprMonitor.activeWorkspace) return false;
        const ws = hyprMonitor.activeWorkspace;
        if (ws.hasFullscreen) return true;
        if (ws.lastIpcObject && ws.lastIpcObject.hasfullscreen) return true;
        return false;
    }
    readonly property bool isExpanded: shellState.notchOpen && isTargetScreen
    readonly property var currentToast: (notifService.activeToasts.length > 0 && isTargetScreen)
        ? notifService.activeToasts[0]
        : null
    readonly property bool isToast: !isExpanded && currentToast !== null
    readonly property bool isOsd: !isExpanded && !isToast && shellState.osdActive && isTargetScreen
    readonly property bool isWarp: !isExpanded && !isToast && !isOsd && shellState.warpActive && isTargetScreen

    readonly property var activePlayer: {
        const players = Mpris.players.values;
        if (!players || players.length === 0) return null;
        for (const p of players) {
            if (p.playbackState === MprisPlaybackState.Playing) return p;
        }
        return players[0];
    }
    readonly property bool mediaPlaying: activePlayer !== null && activePlayer.playbackState === MprisPlaybackState.Playing
    readonly property bool isHoverMedia: !isExpanded && !isToast && !isOsd && !isWarp && notchHover.hovered && activePlayer !== null && activePlayer.playbackState !== MprisPlaybackState.Stopped

    readonly property string mode: {
        if (isExpanded) return "expanded";
        if (isToast) return "toast";
        if (isOsd) return "osd";
        if (isWarp) return "warp";
        if (isHoverMedia) return "hover";
        return "idle";
    }

    property real nowMs: Date.now()
    property real lastFocusClearMs: 0
    property bool scrubbing: false
    property real scrubRatio: 0.0

    // Calendar state
    property int todayYear: 2026
    property int todayMonth: 0
    property int todayDay: 1
    property int viewYear: 2026
    property int viewMonth: 0
    property int selectedYear: 2026
    property int selectedMonth: 0
    property int selectedDay: 1
    property int calSlideDir: 0
    property real calSlideX: 0
    property real calSlideOpacity: 1.0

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

    ColorQuantizer {
        id: artQuantizer
        source: notchWin.activePlayer && notchWin.activePlayer.trackArtUrl ? notchWin.activePlayer.trackArtUrl : ""
        depth: 2
        rescaleSize: 32
    }

    readonly property color artWashColor: {
        if (!notchWin.activePlayer || !notchWin.activePlayer.trackArtUrl || !artQuantizer.colors || artQuantizer.colors.length === 0) {
            return Theme.tileBg;
        }
        const c = artQuantizer.colors[0];
        return Qt.hsla(c.hslHue, Math.min(0.32, c.hslSaturation), 0.45, 0.14);
    }

    // Drain bar animation for live toast
    property real toastDrain: 1.0
    onCurrentToastChanged: {
        if (currentToast) {
            toastDrainAnim.stop();
            toastDrain = 1.0;
            toastDrainAnim.duration = currentToast.timeoutMs > 0 ? currentToast.timeoutMs : 3500;
            toastDrainAnim.start();
        } else {
            toastDrainAnim.stop();
        }
    }

    NumberAnimation {
        id: toastDrainAnim
        target: notchWin
        property: "toastDrain"
        from: 1.0
        to: 0.0
        easing.type: Easing.Linear
    }

    function pad2(n: int): string { return n < 10 ? "0" + n : String(n); }
    function isoSelectedDate(): string { return selectedYear + "-" + pad2(selectedMonth + 1) + "-" + pad2(selectedDay); }
    function isoViewMonth(): string { return viewYear + "-" + pad2(viewMonth + 1); }

    function formatMMSS(sec: real): string {
        const s = Math.max(0, Math.floor(sec));
        return pad2(Math.floor(s / 60)) + ":" + pad2(s % 60);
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
        if (!monthCache[isoViewMonth()]) fetchMonth(false);
    }

    function shiftMonth(delta: int): void {
        calSlideDir = delta;
        let m = viewMonth + delta;
        let y = viewYear;
        if (m < 0) { m = 11; y -= 1; }
        else if (m > 11) { m = 0; y += 1; }
        viewYear = y;
        viewMonth = m;
        calSlideAnim.restart();
        if (!monthCache[isoViewMonth()]) fetchMonth(false);
    }

    function selectCell(cell): void {
        const monthChanged = (cell.year !== viewYear || cell.month !== viewMonth);
        selectedYear = cell.year;
        selectedMonth = cell.month;
        selectedDay = cell.day;
        viewYear = cell.year;
        viewMonth = cell.month;
        if (monthChanged && !monthCache[isoViewMonth()]) fetchMonth(false);
    }

    function buildCalendarCells(y: int, m: int): var {
        const firstDay = new Date(y, m, 1);
        const leadOffset = (firstDay.getDay() + 6) % 7;
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const prevMonthDays = new Date(y, m, 0).getDate();
        const cells = [];
        for (let i = 0; i < 42; i++) {
            let cy = y, cm = m, cd = 0, inMonth = false;
            if (i < leadOffset) {
                cd = prevMonthDays - leadOffset + i + 1;
                cm = m - 1;
                if (cm < 0) { cm = 11; cy = y - 1; }
            } else if (i < leadOffset + daysInMonth) {
                cd = i - leadOffset + 1;
                inMonth = true;
            } else {
                cd = i - (leadOffset + daysInMonth) + 1;
                cm = m + 1;
                if (cm > 11) { cm = 0; cy = y + 1; }
            }
            cells.push({ year: cy, month: cm, day: cd, inMonth: inMonth });
        }
        return cells;
    }

    function monthYearLabel(y: int, m: int): string {
        const names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
        return names[m] + " " + y;
    }

    function selectedDateLabel(): string {
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return months[selectedMonth] + " " + selectedDay;
    }

    function fetchMonth(syncRemote: bool): void {
        if (!isTargetScreen || edsProcess.running) return;
        eventsLoading = true;
        const cmd = ["python3", Quickshell.shellDir + "/eds-events.py", "--month", isoViewMonth()];
        if (syncRemote) cmd.push("--sync");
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
        if (isTargetScreen) fetchMonth(true);
    }

    onIsExpandedChanged: {
        if (isExpanded) {
            nowMs = Date.now();
            jumpToToday();
            keyScope.forceActiveFocus();
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Timer {
        interval: 600000
        repeat: true
        running: notchWin.isTargetScreen
        onTriggered: notchWin.fetchMonth(true)
    }

    Timer {
        interval: 30000
        repeat: true
        running: notchWin.isExpanded
        onTriggered: notchWin.nowMs = Date.now()
    }

    Timer {
        interval: 1000
        repeat: true
        running: notchWin.isExpanded && notchWin.activePlayer !== null && notchWin.activePlayer.playbackState === MprisPlaybackState.Playing && !notchWin.scrubbing
        onTriggered: {
            if (notchWin.activePlayer && notchWin.activePlayer.positionSupported) {
                notchWin.activePlayer.positionChanged();
            }
        }
    }

    Process {
        id: edsProcess
        stdout: StdioCollector {
            onStreamFinished: {
                notchWin.eventsLoading = false;
                try {
                    const parsed = JSON.parse(this.text || "{}");
                    if (parsed.month) {
                        const nextCache = Object.assign({}, notchWin.monthCache);
                        nextCache[parsed.month] = {
                            markedDays: parsed.markedDays || [],
                            eventsByDay: parsed.eventsByDay || {}
                        };
                        notchWin.monthCache = nextCache;
                    }
                    if (parsed.upcoming !== undefined) {
                        notchWin.upcomingEvents = parsed.upcoming || [];
                    }
                } catch (e) {}
            }
        }
    }

    SequentialAnimation {
        id: calSlideAnim
        PropertyAction { target: notchWin; property: "calSlideOpacity"; value: 0.0 }
        PropertyAction { target: notchWin; property: "calSlideX"; value: notchWin.calSlideDir * 20 }
        ParallelAnimation {
            NumberAnimation { target: notchWin; property: "calSlideX"; to: 0; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: notchWin; property: "calSlideOpacity"; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        }
    }

    HyprlandFocusGrab {
        active: notchWin.isExpanded
        windows: [notchWin]
        onCleared: {
            notchWin.lastFocusClearMs = Date.now();
            shellState.notchOpen = false;
        }
    }

    screen: modelData
    visible: !monitorFullscreen || isExpanded
    color: "transparent"
    anchors {
        top: true
    }
    margins {
        top: 0
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-dynamic"
    WlrLayershell.keyboardFocus: isExpanded ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: 740
    implicitHeight: 492

    mask: Region {
        item: notchHitbox
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (notchWin.isExpanded) shellState.notchOpen = false;
        }

        // Hitbox covering notchBody + concave ears
        Item {
            id: notchHitbox
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
            }
            width: notchBody.width + 24
            height: notchBody.height

            HoverHandler {
                id: notchHover
                onHoveredChanged: {
                    if (notchWin.isToast && notchWin.currentToast) {
                        notifService.setToastHovered(notchWin.currentToast.id, hovered);
                        if (hovered) toastDrainAnim.pause();
                        else toastDrainAnim.resume();
                    }
                }
            }

            // Left concave shoulder
            Shape {
                anchors {
                    right: notchBody.left
                    top: notchBody.top
                }
                width: 12
                height: 12
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: notchBody.color
                    startX: 0; startY: 0
                    PathLine { x: 12; y: 0 }
                    PathLine { x: 12; y: 12 }
                    PathArc { x: 0; y: 0; radiusX: 12; radiusY: 12; direction: PathArc.Counterclockwise }
                }
            }

            // Right concave shoulder
            Shape {
                anchors {
                    left: notchBody.right
                    top: notchBody.top
                }
                width: 12
                height: 12
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: notchBody.color
                    startX: 0; startY: 0
                    PathLine { x: 12; y: 0 }
                    PathArc { x: 0; y: 12; radiusX: 12; radiusY: 12; direction: PathArc.Counterclockwise }
                    PathLine { x: 0; y: 0 }
                }
            }

            Rectangle {
                id: notchBody
                anchors {
                    top: parent.top
                    horizontalCenter: parent.horizontalCenter
                }
                clip: true
                topLeftRadius: 0
                topRightRadius: 0
                bottomLeftRadius: notchWin.mode === "expanded" || notchWin.mode === "toast" ? 18 : 14
                bottomRightRadius: bottomLeftRadius

                readonly property color targetBg: (notchWin.mode === "expanded" || notchWin.mode === "toast")
                    ? Theme.surfaceBg
                    : Theme.deepBg
                readonly property color prevBg: (notchWin.mode === "expanded" || notchWin.mode === "toast")
                    ? Theme.prevSurfaceBg
                    : Theme.prevDeepBg
                readonly property real screenW: notchWin.screen ? notchWin.screen.width : 1920
                readonly property real localWipeX: Math.max(0, Math.min(width, (screenW * Theme.wipeProgress) - ((screenW - width) * 0.5)))

                color: Theme.wiping ? prevBg : targetBg

                // Phase-locked left-to-right era wipe across the notch body
                Item {
                    anchors {
                        top: parent.top
                        bottom: parent.bottom
                        left: parent.left
                    }
                    width: Math.round(notchBody.localWipeX)
                    clip: true
                    visible: Theme.wiping

                    Rectangle {
                        width: notchBody.width
                        height: notchBody.height
                        topLeftRadius: 0
                        topRightRadius: 0
                        bottomLeftRadius: notchBody.bottomLeftRadius
                        bottomRightRadius: notchBody.bottomRightRadius
                        color: notchBody.targetBg
                    }

                    Rectangle {
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            right: parent.right
                        }
                        width: 2
                        color: Theme.accent
                        opacity: (notchBody.localWipeX > 1 && notchBody.localWipeX < notchBody.width - 1) ? 0.45 : 0.0
                    }
                }

                width: {
                    switch (notchWin.mode) {
                        case "expanded": return 684;
                        case "toast": return 416;
                        case "osd": return 336;
                        case "warp": return 284;
                        case "hover": return Math.max(idleContent.implicitWidth + 72, Math.min(440, hoverContent.implicitWidth + 56));
                        default: return idleContent.implicitWidth + 32;
                    }
                }

                height: {
                    switch (notchWin.mode) {
                        case "expanded": return 468;
                        case "toast": return Math.min(188, toastCol.implicitHeight + 24);
                        case "osd": return 42;
                        case "warp": return 34;
                        case "hover": return 44;
                        default: return 30;
                    }
                }

                Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                Behavior on bottomLeftRadius { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animEra } }

                // Click handler for collapsed / hover / toast states
                MouseArea {
                    anchors.fill: parent
                    enabled: notchWin.mode !== "expanded"
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: mouse => {
                        if (notchWin.mode === "toast" && notchWin.currentToast) {
                            if (mouse.button === Qt.RightButton) {
                                notifService.removeToast(notchWin.currentToast.id);
                            } else {
                                notifService.removeToast(notchWin.currentToast.id);
                            }
                            return;
                        }
                        if (mouse.button === Qt.RightButton) {
                            notifService.toggleDnd();
                        } else if (mouse.button === Qt.MiddleButton && notchWin.activePlayer && notchWin.activePlayer.canTogglePlaying) {
                            notchWin.activePlayer.togglePlaying();
                        } else {
                            shellState.toggleNotch();
                        }
                    }
                }

                // ==================== 1. IDLE CONTENT ====================
                RowLayout {
                    id: idleContent
                    anchors.centerIn: parent
                    spacing: 10
                    opacity: notchWin.mode === "idle" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    // Live media EQ + track
                    RowLayout {
                        visible: notchWin.activePlayer !== null && notchWin.activePlayer.playbackState !== MprisPlaybackState.Stopped
                        spacing: 6

                        Row {
                            visible: notchWin.mediaPlaying
                            spacing: 2
                            height: 11

                            Repeater {
                                model: [
                                    { lo: 3, hi: 10, ms: 340 },
                                    { lo: 4, hi: 11, ms: 260 },
                                    { lo: 3, hi: 9, ms: 400 },
                                    { lo: 4, hi: 10, ms: 300 }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    width: 2
                                    height: modelData.lo
                                    radius: 1
                                    anchors.bottom: parent.bottom
                                    color: Theme.accent
                                    SequentialAnimation on height {
                                        running: notchWin.mediaPlaying && notchWin.mode === "idle"
                                        loops: Animation.Infinite
                                        NumberAnimation { to: modelData.hi; duration: modelData.ms; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: modelData.lo; duration: modelData.ms; easing.type: Easing.InOutSine }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: !notchWin.mediaPlaying
                            text: "󰏤"
                            color: Theme.fgMuted
                            font.family: Theme.fontIcon
                            font.pixelSize: 11
                        }

                        Text {
                            Layout.maximumWidth: 132
                            text: notchWin.activePlayer ? (notchWin.activePlayer.trackTitle || "") : ""
                            color: notchWin.mediaPlaying ? Theme.fgPrimary : Theme.fgSecondary
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }

                    // Active Focus Timer indicator
                    RowLayout {
                        visible: focusTimer.running
                        spacing: 5

                        Rectangle {
                            width: 5
                            height: 5
                            radius: 3
                            color: Theme.accent
                        }
                        Text {
                            text: notchWin.formatMMSS(focusTimer.remainingSec)
                            color: Theme.accent
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                    }

                    // Tabular Space Mono clock
                    Text {
                        text: Qt.formatDateTime(clock.date, "ddd MMM d  HH:mm")
                        color: Theme.fgPrimary
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }

                    // Unread bell colored by count (no number outside)
                    Text {
                        text: notifService.dnd ? "󰂛" : "󰂚"
                        color: {
                            if (notifService.dnd) return Theme.fgMuted;
                            if (notifService.count <= 0) return Theme.fgSecondary;
                            if (notifService.hasCritical || notifService.count >= 6) return "#E06C75";
                            if (notifService.count >= 3) return "#D8A657";
                            return "#6C9EF8";
                        }
                        font.family: Theme.fontIcon
                        font.pixelSize: 13
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }
                }

                // ==================== 2. HOVER MEDIA CONTROLS ====================
                RowLayout {
                    id: hoverContent
                    anchors.centerIn: parent
                    spacing: 14
                    opacity: notchWin.mode === "hover" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Row {
                        visible: notchWin.mediaPlaying
                        spacing: 2
                        height: 11
                        Repeater {
                            model: [
                                { lo: 3, hi: 10, ms: 320 },
                                { lo: 4, hi: 11, ms: 240 },
                                { lo: 3, hi: 9, ms: 380 }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: 2
                                height: modelData.lo
                                radius: 1
                                anchors.bottom: parent.bottom
                                color: Theme.accent
                                SequentialAnimation on height {
                                    running: notchWin.mediaPlaying && notchWin.mode === "hover"
                                    loops: Animation.Infinite
                                    NumberAnimation { to: modelData.hi; duration: modelData.ms; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: modelData.lo; duration: modelData.ms; easing.type: Easing.InOutSine }
                                }
                            }
                        }
                    }

                    Text {
                        Layout.maximumWidth: 168
                        text: notchWin.activePlayer ? (notchWin.activePlayer.trackTitle || "Playing") : ""
                        color: Theme.fgPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        spacing: 4

                        Rectangle {
                            implicitWidth: 28; implicitHeight: 28; radius: 14
                            color: hPrev.containsMouse ? Theme.hoverBg : "transparent"
                            Text { anchors.centerIn: parent; text: "󰒮"; color: Theme.fgPrimary; font.family: Theme.fontIcon; font.pixelSize: 13 }
                            MouseArea { id: hPrev; anchors.fill: parent; hoverEnabled: true; onClicked: if (notchWin.activePlayer && notchWin.activePlayer.canGoPrevious) notchWin.activePlayer.previous() }
                        }
                        Rectangle {
                            implicitWidth: 28; implicitHeight: 28; radius: 14
                            color: Theme.accentSoft
                            Text { anchors.centerIn: parent; text: notchWin.mediaPlaying ? "󰏤" : "󰐊"; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 13 }
                            MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: if (notchWin.activePlayer && notchWin.activePlayer.canTogglePlaying) notchWin.activePlayer.togglePlaying() }
                        }
                        Rectangle {
                            implicitWidth: 28; implicitHeight: 28; radius: 14
                            color: hNext.containsMouse ? Theme.hoverBg : "transparent"
                            Text { anchors.centerIn: parent; text: "󰒭"; color: Theme.fgPrimary; font.family: Theme.fontIcon; font.pixelSize: 13 }
                            MouseArea { id: hNext; anchors.fill: parent; hoverEnabled: true; onClicked: if (notchWin.activePlayer && notchWin.activePlayer.canGoNext) notchWin.activePlayer.next() }
                        }
                    }
                }

                // ==================== 3. TIME WARP WHISPER ====================
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    opacity: notchWin.mode === "warp" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: Theme.accent
                    }
                    Text {
                        text: "TIME WARP  ·  " + Theme.eraLabel
                        color: Theme.fgPrimary
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1.5
                    }
                }

                // ==================== 4. IN-NOTCH OSD ====================
                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 18
                        rightMargin: 18
                    }
                    spacing: 12
                    opacity: notchWin.mode === "osd" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Text {
                        text: shellState.osdIcon
                        color: shellState.osdMuted ? Theme.fgMuted : Theme.accent
                        font.family: Theme.fontIcon
                        font.pixelSize: 14
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 5
                        radius: 3
                        color: Theme.hoverBg

                        Rectangle {
                            height: parent.height
                            radius: 3
                            color: shellState.osdMuted ? Theme.fgMuted : Theme.accent
                            width: parent.width * shellState.osdValue
                            Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }
                    }

                    Text {
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        text: shellState.osdMuted ? "MUTE" : Math.round(shellState.osdValue * 100) + "%"
                        color: Theme.fgSecondary
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }
                }

                // ==================== 5. MERGED LIVE NOTIFICATION ====================
                Item {
                    anchors.fill: parent
                    opacity: notchWin.mode === "toast" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 170 } }

                    readonly property var tNotif: notchWin.currentToast ? notchWin.currentToast.notif : null

                    ColumnLayout {
                        id: toastCol
                        width: 384
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            top: parent.top
                            topMargin: 10
                        }
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ClippingRectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                Layout.alignment: Qt.AlignTop
                                radius: 9
                                color: Theme.tileBg

                                Image {
                                    anchors.fill: parent
                                    visible: notchWin.currentToast && notchWin.currentToast.notif && notchWin.currentToast.notif.image !== ""
                                    source: (notchWin.currentToast && notchWin.currentToast.notif) ? notchWin.currentToast.notif.image : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: 22
                                    visible: !(notchWin.currentToast && notchWin.currentToast.notif && notchWin.currentToast.notif.image !== "") && source !== ""
                                    source: (notchWin.currentToast && notchWin.currentToast.notif) ? notifService.resolveIcon(notchWin.currentToast.notif) : ""
                                    asynchronous: true
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !(notchWin.currentToast && notchWin.currentToast.notif && notchWin.currentToast.notif.image !== "") && (!notchWin.currentToast || !notchWin.currentToast.notif || notifService.resolveIcon(notchWin.currentToast.notif) === "")
                                    text: "󰂚"
                                    color: Theme.accent
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 15
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: (notchWin.currentToast && notchWin.currentToast.notif && notchWin.currentToast.notif.appName)
                                        ? notchWin.currentToast.notif.appName.toUpperCase()
                                        : "NOTIFICATION"
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.letterSpacing: 1.0
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: (notchWin.currentToast && notchWin.currentToast.notif) ? notchWin.currentToast.notif.summary : ""
                                    color: Theme.fgPrimary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: (notchWin.currentToast && notchWin.currentToast.notif) ? notchWin.currentToast.notif.body : ""
                                    textFormat: Text.StyledText
                                    color: Theme.fgSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                Layout.alignment: Qt.AlignTop
                                radius: 11
                                color: tCloseMouse.containsMouse ? Theme.hoverBg : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: Theme.fgSecondary
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    id: tCloseMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        if (notchWin.currentToast) notifService.dismissToastAndNotification(notchWin.currentToast.notif);
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            visible: notchWin.currentToast && notchWin.currentToast.notif && notchWin.currentToast.notif.actions
                                && notchWin.currentToast.notif.actions.some(a => a.identifier !== "default")

                            Repeater {
                                model: (notchWin.currentToast && notchWin.currentToast.notif)
                                    ? notchWin.currentToast.notif.actions.filter(a => a.identifier !== "default")
                                    : []

                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: 8
                                    color: tActMouse.containsMouse ? Theme.activeBg : Theme.tileBg

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.text
                                        color: Theme.fgPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }

                                    MouseArea {
                                        id: tActMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            modelData.invoke();
                                            if (notchWin.currentToast) notifService.removeToast(notchWin.currentToast.id);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Draining timeout line along bottom of merged toast (inset inside rounded corners)
                    Item {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 18
                            rightMargin: 18
                            bottomMargin: 5
                        }
                        height: 2

                        Rectangle {
                            anchors.fill: parent
                            radius: 1
                            color: Theme.tileBg
                        }

                        Rectangle {
                            anchors {
                                left: parent.left
                                top: parent.top
                                bottom: parent.bottom
                            }
                            radius: 1
                            width: parent.width * notchWin.toastDrain
                            color: Theme.accent
                        }
                    }
                }

                // ==================== 6. EXPANDED 2-COLUMN COMMAND MENU ====================
                RowLayout {
                    id: expandedRow
                    anchors {
                        fill: parent
                        leftMargin: 20
                        rightMargin: 20
                        topMargin: 16
                        bottomMargin: 18
                    }
                    spacing: 20
                    opacity: notchWin.mode === "expanded" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 190 } }

                    // -------- LEFT COLUMN: SCRUBBABLE MEDIA CARD + SCROLLABLE INBOX --------
                    ColumnLayout {
                        Layout.preferredWidth: 326
                        Layout.fillHeight: true
                        spacing: 12

                        // Modern flat Media Card
                        Rectangle {
                            visible: notchWin.activePlayer !== null
                            Layout.fillWidth: true
                            implicitHeight: mediaCardCol.implicitHeight + 20
                            radius: 12
                            color: notchWin.artWashColor
                            Behavior on color { ColorAnimation { duration: 360 } }

                            ColumnLayout {
                                id: mediaCardCol
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    margins: 10
                                }
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    ClippingRectangle {
                                        Layout.preferredWidth: 46
                                        Layout.preferredHeight: 46
                                        radius: 10
                                        color: Theme.tileBg

                                        Image {
                                            anchors.fill: parent
                                            visible: notchWin.activePlayer && notchWin.activePlayer.trackArtUrl !== ""
                                            source: notchWin.activePlayer ? notchWin.activePlayer.trackArtUrl : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: !(notchWin.activePlayer && notchWin.activePlayer.trackArtUrl !== "")
                                            text: "󰎈"
                                            color: Theme.fgSecondary
                                            font.family: Theme.fontIcon
                                            font.pixelSize: 18
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: notchWin.activePlayer && notchWin.activePlayer.trackTitle
                                                ? notchWin.activePlayer.trackTitle
                                                : "Playing"
                                            color: Theme.fgPrimary
                                            font.family: Theme.fontUi
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: notchWin.activePlayer ? (notchWin.activePlayer.trackArtist || notchWin.activePlayer.identity || "") : ""
                                            color: Theme.fgSecondary
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }

                                    RowLayout {
                                        spacing: 4

                                        Rectangle {
                                            implicitWidth: 26; implicitHeight: 26; radius: 13
                                            color: mPrev.containsMouse ? Theme.hoverBg : "transparent"
                                            scale: mPrev.pressed ? 0.90 : 1.0
                                            opacity: notchWin.activePlayer && notchWin.activePlayer.canGoPrevious ? 0.95 : 0.3
                                            Behavior on scale { NumberAnimation { duration: 100 } }
                                            Text { anchors.centerIn: parent; text: "󰒮"; color: Theme.fgPrimary; font.family: Theme.fontIcon; font.pixelSize: 13 }
                                            MouseArea { id: mPrev; anchors.fill: parent; hoverEnabled: true; onClicked: if (notchWin.activePlayer && notchWin.activePlayer.canGoPrevious) notchWin.activePlayer.previous() }
                                        }

                                        Rectangle {
                                            implicitWidth: 30; implicitHeight: 30; radius: 15
                                            color: mPlay.containsMouse ? Theme.activeBg : Theme.hoverBg
                                            scale: mPlay.pressed ? 0.90 : 1.0
                                            Behavior on scale { NumberAnimation { duration: 100 } }
                                            Text { anchors.centerIn: parent; text: notchWin.mediaPlaying ? "󰏤" : "󰐊"; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 14 }
                                            MouseArea { id: mPlay; anchors.fill: parent; hoverEnabled: true; onClicked: if (notchWin.activePlayer && notchWin.activePlayer.canTogglePlaying) notchWin.activePlayer.togglePlaying() }
                                        }

                                        Rectangle {
                                            implicitWidth: 26; implicitHeight: 26; radius: 13
                                            color: mNext.containsMouse ? Theme.hoverBg : "transparent"
                                            scale: mNext.pressed ? 0.90 : 1.0
                                            opacity: notchWin.activePlayer && notchWin.activePlayer.canGoNext ? 0.95 : 0.3
                                            Behavior on scale { NumberAnimation { duration: 100 } }
                                            Text { anchors.centerIn: parent; text: "󰒭"; color: Theme.fgPrimary; font.family: Theme.fontIcon; font.pixelSize: 13 }
                                            MouseArea { id: mNext; anchors.fill: parent; hoverEnabled: true; onClicked: if (notchWin.activePlayer && notchWin.activePlayer.canGoNext) notchWin.activePlayer.next() }
                                        }
                                    }
                                }

                                // Scrubbable progress bar + timestamps
                                ColumnLayout {
                                    visible: notchWin.activePlayer && notchWin.activePlayer.lengthSupported && notchWin.activePlayer.length > 0
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Item {
                                        id: scrubItem
                                        Layout.fillWidth: true
                                        implicitHeight: 14

                                        readonly property real ratio: {
                                            if (notchWin.scrubbing) return notchWin.scrubRatio;
                                            if (!notchWin.activePlayer || !notchWin.activePlayer.length || notchWin.activePlayer.length <= 0) return 0;
                                            return Math.max(0, Math.min(1, notchWin.activePlayer.position / notchWin.activePlayer.length));
                                        }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width
                                            height: 4
                                            radius: 2
                                            color: Theme.hoverBg

                                            Rectangle {
                                                height: parent.height
                                                radius: 2
                                                color: Theme.accent
                                                width: parent.width * scrubItem.ratio
                                            }
                                        }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: Math.max(0, Math.min(parent.width - width, parent.width * scrubItem.ratio - width / 2))
                                            width: scrubMouse.containsMouse || notchWin.scrubbing ? 11 : 7
                                            height: width
                                            radius: width / 2
                                            color: Theme.fgPrimary
                                            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                        }

                                        MouseArea {
                                            id: scrubMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            function updateScrub(mx: real, commit: bool): void {
                                                if (!notchWin.activePlayer || !notchWin.activePlayer.length) return;
                                                const r = Math.max(0, Math.min(1, mx / width));
                                                notchWin.scrubRatio = r;
                                                if (commit && notchWin.activePlayer.canSeek) {
                                                    notchWin.activePlayer.position = r * notchWin.activePlayer.length;
                                                }
                                            }
                                            onPressed: mouse => { notchWin.scrubbing = true; updateScrub(mouse.x, false); }
                                            onPositionChanged: mouse => { if (pressed) updateScrub(mouse.x, false); }
                                            onReleased: mouse => { updateScrub(mouse.x, true); notchWin.scrubbing = false; }
                                            onCanceled: notchWin.scrubbing = false
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: notchWin.activePlayer ? notchWin.formatMMSS(notchWin.scrubbing ? notchWin.scrubRatio * notchWin.activePlayer.length : notchWin.activePlayer.position) : "00:00"
                                            color: Theme.fgSecondary
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: notchWin.activePlayer ? notchWin.formatMMSS(notchWin.activePlayer.length) : "00:00"
                                            color: Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                        }
                                    }
                                }
                            }
                        }

                        // Inbox Header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "INBOX"
                                color: Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.letterSpacing: 1.5
                            }

                            Text {
                                visible: notifService.count > 0
                                text: String(notifService.count)
                                color: Theme.accent
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                implicitWidth: 24; implicitHeight: 22; radius: 7
                                color: notifService.dnd ? Theme.accentSoft : (dndBtnM.containsMouse ? Theme.hoverBg : "transparent")
                                Text { anchors.centerIn: parent; text: notifService.dnd ? "󰂛" : "󰂚"; color: notifService.dnd ? Theme.accent : Theme.fgSecondary; font.family: Theme.fontIcon; font.pixelSize: 12 }
                                MouseArea { id: dndBtnM; anchors.fill: parent; hoverEnabled: true; onClicked: notifService.toggleDnd() }
                            }

                            Rectangle {
                                visible: notifService.count > 0
                                implicitWidth: clrTxt.implicitWidth + 10; implicitHeight: 22; radius: 7
                                color: clrMouse.containsMouse ? Theme.hoverBg : "transparent"
                                Text { id: clrTxt; anchors.centerIn: parent; text: "Clear"; color: Theme.fgSecondary; font.family: Theme.fontUi; font.pixelSize: 11 }
                                MouseArea { id: clrMouse; anchors.fill: parent; hoverEnabled: true; onClicked: notifService.clearAll() }
                            }
                        }

                        // Scrollable Inbox List + sleek 3px auto-fading scrollbar
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                spacing: 6
                                visible: notifService.count === 0

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: notifService.dnd ? "󰂛" : "󰂚"
                                    color: Theme.fgMuted
                                    font.family: Theme.fontIcon
                                    font.pixelSize: 22
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: notifService.dnd ? "Do Not Disturb" : "All caught up"
                                    color: Theme.fgSecondary
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                }
                            }

                            Flickable {
                                id: inboxFlick
                                anchors.fill: parent
                                visible: notifService.count > 0
                                clip: true
                                contentWidth: width - 8
                                contentHeight: inboxCol.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: inboxCol
                                    width: inboxFlick.width - 8
                                    spacing: 6

                                    Repeater {
                                        model: notifService.notifications

                                        delegate: Rectangle {
                                            id: hCard
                                            required property var modelData
                                            readonly property var notif: modelData

                                            Layout.fillWidth: true
                                            implicitHeight: hInner.implicitHeight + 16
                                            radius: 10
                                            color: hHover.hovered ? Theme.hoverBg : Theme.tileBg
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            HoverHandler { id: hHover }

                                            ColumnLayout {
                                                id: hInner
                                                anchors {
                                                    left: parent.left
                                                    right: parent.right
                                                    top: parent.top
                                                    margins: 8
                                                }
                                                spacing: 4

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    ClippingRectangle {
                                                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                                        Layout.alignment: Qt.AlignTop
                                                        radius: 7
                                                        color: Theme.hoverBg

                                                        Image {
                                                            anchors.fill: parent
                                                            visible: hCard.notif && hCard.notif.image !== ""
                                                            source: hCard.notif ? hCard.notif.image : ""
                                                            fillMode: Image.PreserveAspectCrop
                                                            asynchronous: true
                                                        }
                                                        IconImage {
                                                            anchors.centerIn: parent
                                                            implicitSize: 16
                                                            visible: !(hCard.notif && hCard.notif.image !== "") && source !== ""
                                                            source: notifService.resolveIcon(hCard.notif)
                                                            asynchronous: true
                                                        }
                                                        Text {
                                                            anchors.centerIn: parent
                                                            visible: !(hCard.notif && hCard.notif.image !== "") && notifService.resolveIcon(hCard.notif) === ""
                                                            text: "󰂚"
                                                            color: Theme.fgSecondary
                                                            font.family: Theme.fontIcon
                                                            font.pixelSize: 12
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1

                                                        RowLayout {
                                                            Layout.fillWidth: true
                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: hCard.notif && hCard.notif.appName ? hCard.notif.appName : "Notification"
                                                                color: Theme.fgSecondary
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: 9
                                                                elide: Text.ElideRight
                                                            }
                                                            Text {
                                                                text: hCard.notif ? notifService.formatRelativeTime(hCard.notif.id, notchWin.nowMs) : ""
                                                                color: Theme.fgMuted
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: 9
                                                            }
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            visible: text.length > 0
                                                            text: hCard.notif ? hCard.notif.summary : ""
                                                            color: Theme.fgPrimary
                                                            font.family: Theme.fontUi
                                                            font.pixelSize: 12
                                                            font.weight: Font.DemiBold
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            visible: text.length > 0
                                                            text: hCard.notif ? hCard.notif.body : ""
                                                            textFormat: Text.StyledText
                                                            color: Theme.fgSecondary
                                                            font.family: Theme.fontUi
                                                            font.pixelSize: 11
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                        }
                                                    }

                                                    Rectangle {
                                                        Layout.preferredWidth: 18; Layout.preferredHeight: 18
                                                        Layout.alignment: Qt.AlignTop
                                                        radius: 9
                                                        opacity: hHover.hovered || hCloseM.containsMouse ? 1.0 : 0.35
                                                        color: hCloseM.containsMouse ? Theme.activeBg : "transparent"
                                                        Text { anchors.centerIn: parent; text: "✕"; color: Theme.fgSecondary; font.pixelSize: 9 }
                                                        MouseArea { id: hCloseM; anchors.fill: parent; hoverEnabled: true; onClicked: notifService.dismissToastAndNotification(hCard.notif) }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Auto-fading 3px scrollbar for Inbox
                            Rectangle {
                                anchors.right: parent.right
                                width: 3
                                radius: 2
                                visible: inboxFlick.contentHeight > inboxFlick.height
                                y: inboxFlick.height * Math.max(0, Math.min(1, inboxFlick.contentY / Math.max(1, inboxFlick.contentHeight)))
                                height: Math.max(24, inboxFlick.height * (inboxFlick.height / Math.max(1, inboxFlick.contentHeight)))
                                color: Theme.accent
                                opacity: inboxFlick.moving ? 0.85 : 0.28
                                Behavior on opacity { NumberAnimation { duration: 200 } }
                            }
                        }
                    }

                    // -------- RIGHT COLUMN: SLIDING CALENDAR + EVENTS + FOCUS TIMER --------
                    ColumnLayout {
                        Layout.preferredWidth: 298
                        Layout.fillHeight: true
                        spacing: 10

                        // Month & action header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: notchWin.monthYearLabel(notchWin.viewYear, notchWin.viewMonth)
                                color: Theme.fgPrimary
                                font.family: Theme.fontUi
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                visible: !notchWin.viewingToday
                                implicitWidth: todayLbl.implicitWidth + 10; implicitHeight: 22; radius: 7
                                color: todayM.containsMouse ? Theme.hoverBg : "transparent"
                                Text { id: todayLbl; anchors.centerIn: parent; text: "Today"; color: Theme.accent; font.family: Theme.fontUi; font.pixelSize: 11; font.weight: Font.DemiBold }
                                MouseArea { id: todayM; anchors.fill: parent; hoverEnabled: true; onClicked: notchWin.jumpToToday() }
                            }

                            Rectangle {
                                implicitWidth: 22; implicitHeight: 22; radius: 7
                                color: prevMoM.containsMouse ? Theme.hoverBg : "transparent"
                                Text { anchors.centerIn: parent; text: "‹"; color: Theme.fgSecondary; font.pixelSize: 14 }
                                MouseArea { id: prevMoM; anchors.fill: parent; hoverEnabled: true; onClicked: notchWin.shiftMonth(-1) }
                            }
                            Rectangle {
                                implicitWidth: 22; implicitHeight: 22; radius: 7
                                color: nextMoM.containsMouse ? Theme.hoverBg : "transparent"
                                Text { anchors.centerIn: parent; text: "›"; color: Theme.fgSecondary; font.pixelSize: 14 }
                                MouseArea { id: nextMoM; anchors.fill: parent; hoverEnabled: true; onClicked: notchWin.shiftMonth(1) }
                            }
                            Rectangle {
                                implicitWidth: 22; implicitHeight: 22; radius: 7
                                opacity: notchWin.eventsLoading ? 0.4 : 0.9
                                color: syncM.containsMouse ? Theme.hoverBg : "transparent"
                                Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.fgSecondary; font.family: Theme.fontIcon; font.pixelSize: 12 }
                                MouseArea { id: syncM; anchors.fill: parent; hoverEnabled: true; onClicked: notchWin.fetchMonth(true) }
                            }
                            Rectangle {
                                implicitWidth: 22; implicitHeight: 22; radius: 7
                                color: openCalM.containsMouse ? Theme.hoverBg : "transparent"
                                Text { anchors.centerIn: parent; text: "󰃭"; color: Theme.fgSecondary; font.family: Theme.fontIcon; font.pixelSize: 13 }
                                MouseArea {
                                    id: openCalM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        shellState.notchOpen = false;
                                        Quickshell.execDetached(["gnome-calendar"]);
                                    }
                                }
                            }
                        }

                        // Sliding Calendar Grid
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: calGridCol.implicitHeight
                            clip: true

                            ColumnLayout {
                                id: calGridCol
                                width: parent.width
                                spacing: 4
                                x: notchWin.calSlideX
                                opacity: notchWin.calSlideOpacity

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
                                            color: Theme.fgMuted
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                        }
                                    }

                                    Repeater {
                                        model: notchWin.buildCalendarCells(notchWin.viewYear, notchWin.viewMonth)

                                        delegate: Item {
                                            id: dCell
                                            required property var modelData
                                            readonly property bool isToday: modelData.year === notchWin.todayYear && modelData.month === notchWin.todayMonth && modelData.day === notchWin.todayDay
                                            readonly property bool isSelected: modelData.year === notchWin.selectedYear && modelData.month === notchWin.selectedMonth && modelData.day === notchWin.selectedDay
                                            readonly property bool hasEvent: modelData.inMonth && notchWin.markedDays.indexOf(modelData.day) !== -1

                                            Layout.fillWidth: true
                                            implicitHeight: 26

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 24
                                                height: 24
                                                radius: 12
                                                scale: isSelected ? 1.08 : 1.0
                                                color: {
                                                    if (dCell.isToday) return Theme.accent;
                                                    if (dCell.isSelected) return Theme.activeBg;
                                                    if (dMouse.containsMouse) return Theme.hoverBg;
                                                    return "transparent";
                                                }

                                                Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                                                Behavior on color { ColorAnimation { duration: 140 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: String(dCell.modelData.day)
                                                    color: {
                                                        if (dCell.isToday) return Theme.accentInk;
                                                        if (!dCell.modelData.inMonth) return Theme.fgMuted;
                                                        return Theme.fgPrimary;
                                                    }
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 10
                                                    font.weight: dCell.isToday || dCell.isSelected ? Font.Bold : Font.Normal
                                                }

                                                Rectangle {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.bottom: parent.bottom
                                                    anchors.bottomMargin: 2
                                                    width: 3
                                                    height: 3
                                                    radius: 2
                                                    visible: dCell.hasEvent
                                                    color: dCell.isToday ? Theme.accentInk : Theme.accent
                                                }
                                            }

                                            MouseArea {
                                                id: dMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                onClicked: notchWin.selectCell(dCell.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Events Header
                        Text {
                            Layout.fillWidth: true
                            text: notchWin.showingUpcomingFallback
                                ? "UPCOMING"
                                : (notchWin.viewingToday ? "TODAY" : notchWin.selectedDateLabel().toUpperCase())
                            color: Theme.fgSecondary
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.letterSpacing: 1.4
                        }

                        // Scrollable Events List + sleek 3px auto-fading scrollbar
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 62

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: notchWin.displayedEvents.length === 0
                                text: notchWin.eventsLoading ? "Syncing..." : "No events"
                                color: Theme.fgMuted
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                            }

                            Flickable {
                                id: evFlick
                                anchors.fill: parent
                                visible: notchWin.displayedEvents.length > 0
                                clip: true
                                contentWidth: width - 8
                                contentHeight: evCol.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: evCol
                                    width: evFlick.width - 8
                                    spacing: 6

                                    Repeater {
                                        model: notchWin.displayedEvents

                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                Layout.preferredWidth: 3
                                                Layout.preferredHeight: 22
                                                radius: 2
                                                color: Theme.accent
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.summary || ""
                                                    color: Theme.fgPrimary
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: (modelData.dateLabel ? modelData.dateLabel + " · " : "") + modelData.time
                                                    color: Theme.fgSecondary
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: 9
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.right: parent.right
                                width: 3
                                radius: 2
                                visible: evFlick.contentHeight > evFlick.height
                                y: evFlick.height * Math.max(0, Math.min(1, evFlick.contentY / Math.max(1, evFlick.contentHeight)))
                                height: Math.max(20, evFlick.height * (evFlick.height / Math.max(1, evFlick.contentHeight)))
                                color: Theme.accent
                                opacity: evFlick.moving ? 0.85 : 0.28
                                Behavior on opacity { NumberAnimation { duration: 200 } }
                            }
                        }

                        // Compact Flat Focus / Pomodoro Card
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: focusCol.implicitHeight + 16
                            radius: 12
                            color: Theme.tileBg

                            ColumnLayout {
                                id: focusCol
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    margins: 8
                                }
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        color: focusTimer.running ? Theme.accent : Theme.fgMuted
                                    }

                                    Text {
                                        text: notchWin.formatMMSS(focusTimer.remainingSec)
                                        color: Theme.fgPrimary
                                        font.family: Theme.fontMono
                                        font.pixelSize: 16
                                        font.weight: Font.Bold
                                    }

                                    Item { Layout.fillWidth: true }

                                    // 25m / 5m mode switch
                                    Row {
                                        spacing: 2
                                        Rectangle {
                                            implicitWidth: 30; implicitHeight: 20; radius: 6
                                            color: focusTimer.mode === "focus" ? Theme.activeBg : "transparent"
                                            Text { anchors.centerIn: parent; text: "25m"; color: focusTimer.mode === "focus" ? Theme.fgPrimary : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 9 }
                                            MouseArea { anchors.fill: parent; onClicked: focusTimer.setMode("focus") }
                                        }
                                        Rectangle {
                                            implicitWidth: 26; implicitHeight: 20; radius: 6
                                            color: focusTimer.mode === "break" ? Theme.activeBg : "transparent"
                                            Text { anchors.centerIn: parent; text: "5m"; color: focusTimer.mode === "break" ? Theme.fgPrimary : Theme.fgMuted; font.family: Theme.fontMono; font.pixelSize: 9 }
                                            MouseArea { anchors.fill: parent; onClicked: focusTimer.setMode("break") }
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: 24; implicitHeight: 24; radius: 12
                                        color: focusTimer.running ? Theme.accentSoft : Theme.hoverBg
                                        Text { anchors.centerIn: parent; text: focusTimer.running ? "󰏤" : "󰐊"; color: focusTimer.running ? Theme.accent : Theme.fgPrimary; font.family: Theme.fontIcon; font.pixelSize: 12 }
                                        MouseArea { anchors.fill: parent; onClicked: focusTimer.toggle() }
                                    }

                                    Rectangle {
                                        implicitWidth: 24; implicitHeight: 24; radius: 12
                                        color: fResetM.containsMouse ? Theme.hoverBg : "transparent"
                                        Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.fgSecondary; font.family: Theme.fontIcon; font.pixelSize: 11 }
                                        MouseArea { id: fResetM; anchors.fill: parent; hoverEnabled: true; onClicked: focusTimer.reset() }
                                    }
                                }

                                // Progress line
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 2
                                    radius: 1
                                    color: Theme.hoverBg

                                    Rectangle {
                                        height: parent.height
                                        radius: 1
                                        color: Theme.accent
                                        width: parent.width * Math.max(0, Math.min(1, 1.0 - (focusTimer.remainingSec / Math.max(1, focusTimer.totalSec))))
                                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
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
