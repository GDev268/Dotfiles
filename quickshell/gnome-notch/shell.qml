//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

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

    QtObject {
        id: stateObj
        property alias notchOpen: notifSvc.popoverOpen
        property bool controlCenterOpen: false
        property bool spotlightOpen: false
        property bool powerOpen: false

        function closeAllExcept(keep: string): void {
            if (keep !== "notch") notchOpen = false;
            if (keep !== "cc") controlCenterOpen = false;
            if (keep !== "spotlight") spotlightOpen = false;
            if (keep !== "power") powerOpen = false;
        }

        function toggleNotch(): void {
            if (!notchOpen && (Date.now() - popover.lastFocusClearMs) < 250) return;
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
    }

    NotificationService {
        id: notifSvc
    }

    // Per-monitor macOS TopBar
    Variants {
        model: Quickshell.screens

        TopBar {
            notifService: notifSvc
            shellState: stateObj
        }
    }

    ToastOverlay {
        service: notifSvc
        targetScreen: root.activeScreen
    }

    NotchPopover {
        id: popover
        service: notifSvc
        targetScreen: root.activeScreen
    }

    ControlCenter {
        id: controlCenter
        notifService: notifSvc
        shellState: stateObj
        targetScreen: root.activeScreen
    }

    Spotlight {
        id: spotlight
        shellState: stateObj
        targetScreen: root.activeScreen
    }

    PowerOverlay {
        id: powerOverlay
        shellState: stateObj
        targetScreen: root.activeScreen
    }

    OsdOverlay {
        id: osd
        targetScreen: root.activeScreen
    }

    IpcHandler {
        target: "notch"

        function toggle(): void {
            stateObj.toggleNotch();
        }

        function open(): void {
            stateObj.closeAllExcept("notch");
            stateObj.notchOpen = true;
        }

        function close(): void {
            stateObj.closeAllExcept("");
        }

        function toggleControlCenter(): void {
            stateObj.toggleControlCenter();
        }

        function toggleSpotlight(): void {
            stateObj.toggleSpotlight();
        }

        function togglePower(): void {
            stateObj.togglePower();
        }

        function showBrightnessOsd(percent: int): void {
            osd.show("󰃠", Math.max(0, Math.min(100, percent)) / 100.0, false);
        }

        function toggleDnd(): void {
            notifSvc.toggleDnd();
        }

        function clearAll(): void {
            notifSvc.clearAll();
        }

        function status(): string {
            return JSON.stringify({
                count: notifSvc.count,
                dnd: notifSvc.dnd,
                popoverOpen: stateObj.notchOpen,
                controlCenterOpen: stateObj.controlCenterOpen,
                spotlightOpen: stateObj.spotlightOpen,
                powerOpen: stateObj.powerOpen
            });
        }
    }
}
