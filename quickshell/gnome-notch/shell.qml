//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire

ShellRoot {
    id: root

    property var activeScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) return null;
        const focused = Hyprland.focusedMonitor;
        if (focused) {
            for (const s of screens) {
                const mon = Hyprland.monitorFor(s);
                if (mon && mon.name === focused.name) return s;
            }
        }
        return screens[0];
    }

    // Shared Pomodoro / Focus Timer
    QtObject {
        id: pomoTimer
        property string mode: "focus" // "focus" | "break"
        property int totalSec: 25 * 60
        property int remainingSec: 25 * 60
        property bool running: false

        function setMode(m: string): void {
            mode = m;
            running = false;
            totalSec = (m === "focus") ? 25 * 60 : 5 * 60;
            remainingSec = totalSec;
        }

        function toggle(): void {
            if (remainingSec <= 0) remainingSec = totalSec;
            running = !running;
        }

        function reset(): void {
            running = false;
            remainingSec = totalSec;
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: pomoTimer.running
        onTriggered: {
            if (pomoTimer.remainingSec > 1) {
                pomoTimer.remainingSec -= 1;
            } else {
                pomoTimer.remainingSec = 0;
                pomoTimer.running = false;
                const msg = pomoTimer.mode === "focus" ? "Focus session complete — take 5." : "Break complete — back in.";
                Quickshell.execDetached(["notify-send", "-a", "Little Planet Focus", "Timer Complete", msg]);
            }
        }
    }

    QtObject {
        id: stateObj
        property alias notchOpen: notifSvc.popoverOpen
        property bool controlCenterOpen: false
        property bool spotlightOpen: false
        property bool powerOpen: false

        // In-Notch OSD & Time Warp whisper state
        property bool osdActive: false
        property string osdIcon: "󰕾"
        property real osdValue: 0.0
        property bool osdMuted: false
        property bool warpActive: false

        function closeAllExcept(keep: string): void {
            if (keep !== "notch") notchOpen = false;
            if (keep !== "cc") controlCenterOpen = false;
            if (keep !== "spotlight") spotlightOpen = false;
            if (keep !== "power") powerOpen = false;
        }

        function toggleNotch(): void {
            if (!notchOpen && notchRep.count > 0) {
                for (let i = 0; i < notchRep.count; i++) {
                    const item = notchRep.itemAt(i);
                    if (item && (Date.now() - item.lastFocusClearMs) < 250) return;
                }
            }
            const next = !notchOpen;
            if (next) closeAllExcept("notch");
            notchOpen = next;
        }

        function toggleControlCenter(): void {
            if (!controlCenterOpen && (Date.now() - controlCenter.lastFocusClearMs) < 250) return;
            const next = !controlCenterOpen;
            if (next) closeAllExcept("cc");
            controlCenterOpen = next;
        }

        function toggleSpotlight(): void {
            const next = !spotlightOpen;
            if (next) closeAllExcept("spotlight");
            spotlightOpen = next;
        }

        function togglePower(): void {
            const next = !powerOpen;
            if (next) closeAllExcept("power");
            powerOpen = next;
        }

        function showOsd(icon: string, value: real, muted: bool): void {
            osdIcon = icon;
            osdValue = Math.max(0.0, Math.min(1.0, value));
            osdMuted = muted;
            osdActive = true;
            osdHideTimer.restart();
        }
    }

    Timer {
        id: osdHideTimer
        interval: 1600
        repeat: false
        onTriggered: stateObj.osdActive = false
    }

    Timer {
        id: warpHideTimer
        interval: 800
        repeat: false
        onTriggered: stateObj.warpActive = false
    }

    Connections {
        target: Theme
        function onEraWarped(): void {
            stateObj.warpActive = true;
            warpHideTimer.restart();
        }
    }

    // PipeWire Volume OSD watcher (skipped during initial 1.2s startup)
    property bool pwInitialized: false
    readonly property var pwSink: Pipewire.defaultAudioSink
    readonly property real pwVol: pwSink && pwSink.audio ? pwSink.audio.volume : 0
    readonly property bool pwMuted: pwSink && pwSink.audio ? pwSink.audio.muted : false

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    Timer {
        interval: 1200
        running: true
        repeat: false
        onTriggered: root.pwInitialized = true
    }

    function triggerVolumeOsd(): void {
        if (!pwInitialized) return;
        const icon = pwMuted ? "󰖁" : (pwVol < 0.45 ? "󰖀" : "󰕾");
        stateObj.showOsd(icon, Math.min(1.0, pwVol), pwMuted);
    }

    onPwVolChanged: triggerVolumeOsd()
    onPwMutedChanged: triggerVolumeOsd()

    // ==================== WORKFLOW TIME WARP DETECTOR ====================
    property string activeWindowClass: ""
    property string activeWindowTitle: ""
    property int activeWorkspaceId: 1
    property int ambientDriftStep: 0

    Timer {
        id: ambientDriftTimer
        interval: 300000 // Gentle 5-minute ambient time-drift
        repeat: true
        running: true
        onTriggered: {
            root.ambientDriftStep = (root.ambientDriftStep + 1) % 3;
            eraDebounce.restart();
        }
    }

    function computeDesiredEra(): string {
        if (pomoTimer.running) {
            return pomoTimer.mode === "break" ? "past" : "future";
        }
        let cls = activeWindowClass;
        if (!cls) {
            const top = Hyprland.activeToplevel;
            if (top && top.lastIpcObject && top.lastIpcObject.class) {
                cls = String(top.lastIpcObject.class).toLowerCase();
            } else if (top && top.wayland && top.wayland.appId) {
                cls = String(top.wayland.appId).toLowerCase();
            }
        }
        if (cls.match(/code|vscodium|antigravity|alacritty|kitty|wezterm|goland|pycharm|intellij|rustrover|zed|neovim|nvim/)) {
            return "future";
        }
        if (cls.match(/steam|gamescope|wine|lutris|heroic|retroarch|es-de|pcsx2|rpcs3|ryujinx|cemu|duckstation|azahar|shadps4|vita3k|xenia|discord|vesktop|spotify|mpv|vlc|obsidian|zathura|okular|evince/)) {
            return "past";
        }
        // Neutral apps / browsers / empty desktop: shift by workspace + ambient drift
        const eras = ["present", "future", "past"];
        const wsIdx = Math.max(0, activeWorkspaceId - 1);
        return eras[(wsIdx + ambientDriftStep) % 3];
    }

    Timer {
        id: eraDebounce
        interval: 280
        repeat: false
        onTriggered: {
            Theme.workflowEra = root.computeDesiredEra();
        }
    }

    Component.onCompleted: {
        Hyprland.refreshToplevels();
        if (Hyprland.focusedWorkspace) {
            root.activeWorkspaceId = Hyprland.focusedWorkspace.id;
        }
        eraDebounce.restart();
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged(): void { eraDebounce.restart(); }
        function onFocusedWorkspaceChanged(): void {
            if (Hyprland.focusedWorkspace) {
                root.activeWorkspaceId = Hyprland.focusedWorkspace.id;
            }
            eraDebounce.restart();
        }
        function onRawEvent(event): void {
            if (event.name === "activewindow") {
                const raw = String(event.data || "");
                const idx = raw.indexOf(",");
                root.activeWindowClass = (idx >= 0 ? raw.slice(0, idx) : raw).trim().toLowerCase();
                root.activeWindowTitle = (idx >= 0 ? raw.slice(idx + 1) : "").trim().toLowerCase();
                eraDebounce.restart();
            } else if (event.name === "workspacev2") {
                const raw = String(event.data || "");
                const wsId = parseInt(raw.split(",")[0], 10);
                if (!isNaN(wsId) && wsId > 0) {
                    root.activeWorkspaceId = wsId;
                    eraDebounce.restart();
                }
            }
        }
    }
    Connections {
        target: pomoTimer
        function onRunningChanged(): void { eraDebounce.restart(); }
        function onModeChanged(): void { eraDebounce.restart(); }
    }

    NotificationService {
        id: notifSvc
    }

    // Solid Era-Shifting Wallpaper per monitor
    Variants {
        model: Quickshell.screens
        WallpaperLayer { }
    }

    // Empty-Desktop Sonic CD Home Widget per monitor
    Variants {
        model: Quickshell.screens
        HomeWidget { }
    }

    // Per-monitor TopBar
    Variants {
        model: Quickshell.screens
        TopBar {
            shellState: stateObj
        }
    }

    // Per-monitor Unified Morphing DynamicNotch
    Variants {
        id: notchRep
        model: Quickshell.screens
        DynamicNotch {
            notifService: notifSvc
            shellState: stateObj
            focusTimer: pomoTimer
            targetScreen: root.activeScreen
        }
    }

    ControlCenter {
        id: controlCenter
        notifService: notifSvc
        shellState: stateObj
        targetScreen: root.activeScreen
    }

    Spotlight {
        shellState: stateObj
        targetScreen: root.activeScreen
    }

    PowerOverlay {
        shellState: stateObj
        targetScreen: root.activeScreen
    }

    IpcHandler {
        target: "notch"

        function toggle(): void { stateObj.toggleNotch(); }
        function open(): void {
            stateObj.closeAllExcept("notch");
            stateObj.notchOpen = true;
        }
        function close(): void { stateObj.closeAllExcept(""); }
        function toggleControlCenter(): void { stateObj.toggleControlCenter(); }
        function toggleSpotlight(): void { stateObj.toggleSpotlight(); }
        function togglePower(): void { stateObj.togglePower(); }
        function toggleFocus(): void { pomoTimer.toggle(); }
        function cycleEra(): void { Theme.cycleEra(); }
        function setEra(era: string): void { Theme.setEraMode(era); }
        function showBrightnessOsd(percent: int): void {
            stateObj.showOsd("󰃠", Math.max(0, Math.min(100, percent)) / 100.0, false);
        }
        function toggleDnd(): void { notifSvc.toggleDnd(); }
        function clearAll(): void { notifSvc.clearAll(); }
        function status(): string {
            return JSON.stringify({
                era: Theme.activeEra,
                autoEra: Theme.autoEra,
                count: notifSvc.count,
                dnd: notifSvc.dnd,
                popoverOpen: stateObj.notchOpen,
                controlCenterOpen: stateObj.controlCenterOpen,
                spotlightOpen: stateObj.spotlightOpen,
                powerOpen: stateObj.powerOpen,
                focusRunning: pomoTimer.running,
                focusRemaining: pomoTimer.remainingSec
            });
        }
    }
}
