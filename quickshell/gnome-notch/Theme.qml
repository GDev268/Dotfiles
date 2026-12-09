pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    property bool autoEra: true
    property string manualEra: "present"
    property string workflowEra: "present"
    property bool prefsLoaded: false

    property string _lastEra: ""
    property string prevEra: "present"
    property real wipeProgress: 1.0
    property bool wiping: false

    readonly property string activeEra: autoEra ? workflowEra : manualEra
    readonly property string eraLabel: activeEra === "past" ? "PAST" : (activeEra === "future" ? "FUTURE" : "PRESENT")
    readonly property string eraInitial: eraLabel.charAt(0)
    readonly property string eraRest: eraLabel.slice(1)

    signal eraWarped(string newEra)

    property NumberAnimation _wipeAnim: NumberAnimation {
        target: theme
        property: "wipeProgress"
        from: 0.0
        to: 1.0
        duration: 760
        easing.type: Easing.InOutCubic
        onFinished: {
            theme.wiping = false;
            theme.prevEra = theme.activeEra;
        }
    }

    onActiveEraChanged: {
        if (!prefsLoaded) {
            _lastEra = activeEra;
            prevEra = activeEra;
            return;
        }
        if (activeEra === _lastEra) return;
        _wipeAnim.stop();
        prevEra = _lastEra || activeEra;
        _lastEra = activeEra;
        wipeProgress = 0.0;
        wiping = true;
        _wipeAnim.start();
        eraWarped(activeEra);
    }

    function savePrefs(): void {
        prefsFile.setText(JSON.stringify({
            autoEra: autoEra,
            manualEra: manualEra
        }));
    }

    function setEraMode(era: string): void {
        if (era === "auto") {
            autoEra = true;
        } else if (era === "past" || era === "present" || era === "future") {
            autoEra = false;
            manualEra = era;
        }
        savePrefs();
    }

    function cycleEra(): void {
        if (autoEra) {
            autoEra = false;
            manualEra = activeEra === "present" ? "future" : (activeEra === "future" ? "past" : "present");
        } else if (manualEra === "past") {
            manualEra = "present";
        } else if (manualEra === "present") {
            manualEra = "future";
        } else {
            autoEra = true;
        }
        savePrefs();
    }

    property FileView prefsFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/gnome-notch-prefs.json"
        blockWrites: false
        atomicWrites: true
        printErrors: false
        preload: true
        onLoaded: {
            try {
                const parsed = JSON.parse(prefsFile.text() || "{}");
                if (typeof parsed.autoEra === "boolean") theme.autoEra = parsed.autoEra;
                if (parsed.manualEra === "past" || parsed.manualEra === "present" || parsed.manualEra === "future") {
                    theme.manualEra = parsed.manualEra;
                }
            } catch (e) {}
            theme.prefsLoaded = true;
        }
        onLoadFailed: {
            theme.prefsLoaded = true;
        }
    }

    // Sonic CD inspired dark studio palettes (zero borders, zero gradients)
    readonly property color wallpaperBg: activeEra === "past"
        ? "#1E1812"
        : (activeEra === "future" ? "#141224" : "#101928")

    function eraSurfaceColor(era: string): color {
        if (era === "past") return Qt.rgba(24 / 255, 19 / 255, 14 / 255, 0.94);
        if (era === "future") return Qt.rgba(17 / 255, 15 / 255, 29 / 255, 0.95);
        return Qt.rgba(13 / 255, 20 / 255, 31 / 255, 0.92);
    }

    function eraDeepColor(era: string): color {
        if (era === "past") return Qt.rgba(15 / 255, 11 / 255, 8 / 255, 0.96);
        if (era === "future") return Qt.rgba(10 / 255, 9 / 255, 19 / 255, 0.97);
        return Qt.rgba(8 / 255, 12 / 255, 20 / 255, 0.95);
    }

    readonly property color surfaceBg: eraSurfaceColor(activeEra)
    readonly property color prevSurfaceBg: eraSurfaceColor(prevEra)

    readonly property color deepBg: eraDeepColor(activeEra)
    readonly property color prevDeepBg: eraDeepColor(prevEra)

    readonly property color tileBg: Qt.rgba(1, 1, 1, 0.045)
    readonly property color hoverBg: Qt.rgba(1, 1, 1, 0.09)
    readonly property color activeBg: Qt.rgba(1, 1, 1, 0.14)

    readonly property color accent: activeEra === "past"
        ? "#E5A952"
        : (activeEra === "future" ? "#5CE1C6" : "#3B9EFF")

    readonly property color accentInk: "#0A0B0E"
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.16)

    readonly property color fgPrimary: activeEra === "past"
        ? "#EFECE6"
        : (activeEra === "future" ? "#F4F6FA" : "#ECEEF2")

    readonly property color fgSecondary: activeEra === "past"
        ? "#948D82"
        : (activeEra === "future" ? "#7E8594" : "#8A8F98")

    readonly property color fgMuted: activeEra === "past"
        ? "#544F47"
        : (activeEra === "future" ? "#454B56" : "#4E535C")

    readonly property color dangerMuted: "#C97B7B"

    // Typography
    readonly property string fontUi: "Space Grotesk"
    readonly property string fontMono: "Space Mono"
    readonly property string fontIcon: "JetBrainsMono Nerd Font"

    // Animation timings
    readonly property int animFast: 140
    readonly property int animNormal: 240
    readonly property int animClose: 160
    readonly property int animEra: 260
}
