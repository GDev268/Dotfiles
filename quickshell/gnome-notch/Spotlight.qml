import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland

PanelWindow {
    id: root

    required property var shellState
    required property var targetScreen

    property bool showing: shellState.spotlightOpen
    property real animProgress: 0.0
    property string query: ""
    property string activeTab: "apps" // "apps" | "era" | "run"
    property int selectedIndex: 0
    property var launchHistory: ({})

    readonly property bool isCommandMode: activeTab === "run" || query.trim().startsWith(">")
    readonly property string commandText: query.trim().startsWith(">") ? query.trim().slice(1).trim() : query.trim()

    readonly property string calcResult: {
        if (activeTab !== "apps") return "";
        const raw = query.trim();
        if (raw.length < 2 || raw.startsWith(">")) return "";
        if (!/^[0-9+\-*/().%\s^]+$/.test(raw)) return "";
        if (!/[+\-*/%^]/.test(raw)) return "";
        try {
            const expr = raw.replace(/\^/g, "**");
            const val = Function("\"use strict\"; return (" + expr + ");")();
            if (typeof val === "number" && isFinite(val)) {
                return Number.isInteger(val) ? String(val) : String(Math.round(val * 1000000) / 1000000);
            }
        } catch (e) {}
        return "";
    }

    function fuzzyScore(needle: string, haystack: string): int {
        if (!needle || !haystack) return -1;
        let nIdx = 0, score = 0, consecutive = 0, prevBoundary = true;
        for (let hIdx = 0; hIdx < haystack.length && nIdx < needle.length; hIdx++) {
            const ch = haystack[hIdx];
            const isBoundary = (hIdx === 0 || prevBoundary);
            prevBoundary = (ch === " " || ch === "-" || ch === "_" || ch === ".");
            if (ch === needle[nIdx]) {
                nIdx++; consecutive++;
                score += 12 + (consecutive * 6) + (isBoundary ? 18 : 0);
            } else {
                consecutive = 0;
                score -= 1;
            }
        }
        return nIdx === needle.length ? Math.max(10, score) : -1;
    }

    function acronymOf(text: string): string {
        const words = text.split(/[\s\-_.]+/).filter(w => w.length > 0);
        let out = "";
        for (const w of words) out += w[0];
        return out;
    }

    function frecencyBoost(appId: string): real {
        const entry = launchHistory[appId];
        if (!entry) return 0;
        const count = entry.count || 0;
        const ageHrs = Math.max(0, (Date.now() - (entry.last || 0)) / 3600000);
        const recency = ageHrs < 24 ? 40 : (ageHrs < 168 ? 20 : 8);
        return Math.min(250, count * 22 + recency);
    }

    function recordLaunch(appId: string): void {
        if (!appId) return;
        const next = Object.assign({}, launchHistory);
        const prev = next[appId] || { count: 0, last: 0 };
        next[appId] = { count: prev.count + 1, last: Date.now() };
        launchHistory = next;
        historyFile.setText(JSON.stringify(next));
    }

    readonly property var results: {
        if (activeTab !== "apps" || query.trim().startsWith(">")) return [];
        const q = query.trim().toLowerCase();
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const apps = DesktopEntries.applications.values;
        if (!apps) return [];

        const scored = [];
        for (const app of apps) {
            if (!app || app.noDisplay) continue;
            const name = (app.name || "").toLowerCase();
            const generic = (app.genericName || "").toLowerCase();
            const comment = (app.comment || "").toLowerCase();
            const id = (app.id || "").toLowerCase();
            const execStr = (app.execString || "").toLowerCase();
            const combined = name + " " + generic + " " + id + " " + comment + " " + execStr;
            const boost = frecencyBoost(app.id || app.name || "");

            if (q.length === 0) {
                scored.push({ score: boost, app: app });
                continue;
            }

            let score = -1;
            if (name === q) score = 1000;
            else if (name.startsWith(q)) score = 820 - (name.length - q.length);
            else if (acronymOf(name).startsWith(q) && q.length >= 2) score = 740;
            else if (name.indexOf(q) !== -1) score = 620 - name.indexOf(q) * 2;
            else if (tokens.length > 1 && tokens.every(t => combined.indexOf(t) !== -1)) score = 520;
            else {
                const fName = fuzzyScore(q, name);
                if (fName > 0) score = 360 + fName;
                else if (generic.indexOf(q) !== -1 || id.indexOf(q) !== -1) score = 320;
                else if (comment.indexOf(q) !== -1 || execStr.indexOf(q) !== -1) score = 220;
                else {
                    const fComb = fuzzyScore(q, generic + " " + id);
                    if (fComb > 0) score = 150 + fComb;
                }
            }

            if (score > 0) scored.push({ score: score + boost, app: app });
        }

        scored.sort((a, b) => {
            if (b.score !== a.score) return b.score - a.score;
            return (a.app.name || "").localeCompare(b.app.name || "");
        });
        return scored.slice(0, 7).map(item => item.app);
    }

    readonly property var eraOptions: [
        { id: "auto", name: "Auto Workflow Warp", desc: "Adapts automatically to Coding, Browsing & Leisure" },
        { id: "past", name: "Past · Warm Analog", desc: "Deep warm charcoal (#0E0D0C) · Champagne sand" },
        { id: "present", name: "Present · Stardust Night", desc: "Frosted graphite (#0B0C0E) · Cool steel silver" },
        { id: "future", name: "Future · Good Future OLED", desc: "Pure carbon (#07080A) · Machined silver" }
    ]

    onQueryChanged: selectedIndex = 0
    onActiveTabChanged: selectedIndex = 0

    FileView {
        id: historyFile
        path: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/gnome-notch-spotlight-history.json"
        blockWrites: false
        atomicWrites: true
        printErrors: false
        preload: true
        onLoaded: {
            try {
                const parsed = JSON.parse(historyFile.text() || "{}");
                if (parsed && typeof parsed === "object") root.launchHistory = parsed;
            } catch (e) {}
        }
    }

    screen: targetScreen
    visible: showing || animProgress > 0.01
    color: "transparent"

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gnome-notch-spotlight"
    WlrLayershell.keyboardFocus: shellState.spotlightOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    implicitWidth: 604
    implicitHeight: spotCol.implicitHeight + 40

    function launchSelected(): void {
        if (activeTab === "era") {
            Theme.setEraMode(eraOptions[selectedIndex].id);
            shellState.spotlightOpen = false;
            return;
        }
        if (isCommandMode) {
            if (commandText.length > 0) {
                Quickshell.execDetached(["systemd-run", "--user", "--scope", "alacritty", "-e", "bash", "-ic", commandText + "; echo; read -n 1 -s -r -p 'Press any key to close...'"]);
                shellState.spotlightOpen = false;
            }
            return;
        }
        if (calcResult.length > 0 && results.length === 0) {
            Quickshell.clipboardText = calcResult;
            shellState.spotlightOpen = false;
            return;
        }
        if (results.length > 0 && selectedIndex >= 0 && selectedIndex < results.length) {
            const app = results[selectedIndex];
            recordLaunch(app.id || app.name || "");
            if (app.runInTerminal && app.command && app.command.length > 0) {
                Quickshell.execDetached(["systemd-run", "--user", "--scope", "alacritty", "-e"].concat(app.command));
            } else if (app.command && app.command.length > 0) {
                Quickshell.execDetached(["systemd-run", "--user", "--scope"].concat(app.command));
            } else {
                app.execute();
            }
            shellState.spotlightOpen = false;
        }
    }

    Connections {
        target: shellState
        function onSpotlightOpenChanged(): void {
            if (shellState.spotlightOpen) {
                root.showing = true;
                root.activeTab = "apps";
                root.query = "";
                root.selectedIndex = 0;
                searchInput.text = "";
                searchInput.forceActiveFocus();
                openAnim.restart();
            } else {
                closeAnim.restart();
            }
        }
    }

    NumberAnimation { id: openAnim; target: root; property: "animProgress"; to: 1.0; duration: Theme.animNormal; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: closeAnim
        NumberAnimation { target: root; property: "animProgress"; to: 0.0; duration: Theme.animClose; easing.type: Easing.InCubic }
        ScriptAction { script: { if (!shellState.spotlightOpen) root.showing = false; } }
    }

    HyprlandFocusGrab {
        active: shellState.spotlightOpen
        windows: [root]
        onCleared: shellState.spotlightOpen = false
    }

    Rectangle {
        anchors.centerIn: parent
        width: 592
        height: spotCol.implicitHeight + 32
        radius: 16
        color: Theme.surfaceBg
        opacity: root.animProgress
        scale: 0.96 + 0.04 * root.animProgress
        Behavior on color { ColorAnimation { duration: Theme.animEra } }

        ColumnLayout {
            id: spotCol
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 16
            }
            spacing: 12

            // Editorial header + mode tabs
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 6; height: 6; radius: 3
                    color: Theme.accent
                }

                Text {
                    text: "LITTLE PLANET // LAUNCHER"
                    color: Theme.fgSecondary
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    font.letterSpacing: 1.4
                }

                Item { Layout.fillWidth: true }

                Row {
                    spacing: 4
                    Repeater {
                        model: [
                            { id: "apps", label: "APPS" },
                            { id: "era", label: "ERA" },
                            { id: "run", label: "RUN" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isTab: root.activeTab === modelData.id
                            implicitWidth: tabTxt.implicitWidth + 14
                            implicitHeight: 22
                            radius: 7
                            color: isTab ? Theme.accent : (tabM.containsMouse ? Theme.hoverBg : Theme.tileBg)
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                            Text {
                                id: tabTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                color: isTab ? Theme.accentInk : Theme.fgSecondary
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                font.weight: isTab ? Font.Bold : Font.Normal
                            }
                            MouseArea {
                                id: tabM
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    root.activeTab = modelData.id;
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // Search input
            Rectangle {
                visible: root.activeTab !== "era"
                Layout.fillWidth: true
                implicitHeight: 42
                radius: 10
                color: Theme.tileBg

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    Text {
                        text: root.isCommandMode ? "󰆍" : (root.calcResult.length > 0 ? "󰃬" : "󰍉")
                        color: Theme.accent
                        font.family: Theme.fontIcon
                        font.pixelSize: 16
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        color: Theme.fgPrimary
                        selectionColor: Theme.activeBg
                        selectedTextColor: Theme.fgPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: 16
                        clip: true
                        onTextChanged: root.query = text

                        Keys.onEscapePressed: shellState.spotlightOpen = false
                        Keys.onReturnPressed: root.launchSelected()
                        Keys.onEnterPressed: root.launchSelected()
                        Keys.onDownPressed: {
                            const maxLen = root.activeTab === "era" ? root.eraOptions.length : root.results.length;
                            if (maxLen > 0) root.selectedIndex = (root.selectedIndex + 1) % maxLen;
                        }
                        Keys.onUpPressed: {
                            const maxLen = root.activeTab === "era" ? root.eraOptions.length : root.results.length;
                            if (maxLen > 0) root.selectedIndex = (root.selectedIndex - 1 + maxLen) % maxLen;
                        }
                        Keys.onTabPressed: {
                            const tabs = ["apps", "era", "run"];
                            root.activeTab = tabs[(tabs.indexOf(root.activeTab) + 1) % tabs.length];
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: root.activeTab === "run" ? "Run shell command..." : "Search apps, math, or > command..."
                            color: Theme.fgMuted
                            font.family: Theme.fontUi
                            font.pixelSize: 15
                        }
                    }
                }
            }

            // Inline calculator result
            Rectangle {
                visible: root.calcResult.length > 0
                Layout.fillWidth: true
                implicitHeight: 42
                radius: 10
                color: Theme.accentSoft

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 10
                    Text { text: "="; color: Theme.accent; font.family: Theme.fontMono; font.pixelSize: 15; font.weight: Font.Bold }
                    Text { Layout.fillWidth: true; text: root.calcResult; color: Theme.fgPrimary; font.family: Theme.fontMono; font.pixelSize: 15; font.weight: Font.Bold }
                    Text { text: "COPY [⏎]"; color: Theme.fgSecondary; font.family: Theme.fontMono; font.pixelSize: 9 }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        Quickshell.clipboardText = root.calcResult;
                        shellState.spotlightOpen = false;
                    }
                }
            }

            // Command mode row
            Rectangle {
                visible: root.isCommandMode
                Layout.fillWidth: true
                implicitHeight: 42
                radius: 10
                color: Theme.activeBg

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 10
                    Text { text: "󰆍"; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 14 }
                    Text {
                        Layout.fillWidth: true
                        text: root.commandText.length > 0 ? root.commandText : "Type a command and press Enter"
                        color: Theme.fgPrimary
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
                MouseArea { anchors.fill: parent; onClicked: root.launchSelected() }
            }

            // Apps Results List
            Item {
                visible: root.activeTab === "apps" && !root.isCommandMode && root.results.length > 0
                Layout.fillWidth: true
                implicitHeight: root.results.length * 44

                // Sliding selection background + 2px vertical accent edge
                Rectangle {
                    width: parent.width
                    height: 40
                    radius: 10
                    color: Theme.activeBg
                    y: root.selectedIndex * 44 + 2
                    Behavior on y { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 3 }
                        width: 2; height: 20; radius: 1
                        color: Theme.accent
                    }
                }

                Column {
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: root.results

                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: 40

                            RowLayout {
                                anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
                                spacing: 11

                                Item {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22

                                    Image {
                                        id: appImg
                                        anchors.fill: parent
                                        sourceSize: Qt.size(22, 22)
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        asynchronous: true
                                        source: modelData.icon ? Quickshell.iconPath(modelData.icon, "application-x-executable") : Quickshell.iconPath("application-x-executable")
                                        visible: status === Image.Ready
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 6
                                        color: Theme.tileBg
                                        visible: appImg.status !== Image.Ready || appImg.implicitWidth <= 0

                                        Text {
                                            anchors.centerIn: parent
                                            text: (modelData.name && modelData.name.length > 0) ? modelData.name.charAt(0).toUpperCase() : "·"
                                            color: Theme.accent
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            font.weight: Font.Bold
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name || ""
                                        color: Theme.fgPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: 13
                                        font.weight: index === root.selectedIndex ? Font.DemiBold : Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        text: modelData.genericName || modelData.comment || ""
                                        color: Theme.fgSecondary
                                        font.family: Theme.fontUi
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onEntered: root.selectedIndex = index
                                onClicked: { root.selectedIndex = index; root.launchSelected(); }
                            }
                        }
                    }
                }
            }

            // Era Picker List (when ERA tab active)
            Item {
                visible: root.activeTab === "era"
                Layout.fillWidth: true
                implicitHeight: root.eraOptions.length * 46

                Rectangle {
                    width: parent.width
                    height: 42
                    radius: 10
                    color: Theme.activeBg
                    y: root.selectedIndex * 46 + 2
                    Behavior on y { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 3 }
                        width: 2; height: 22; radius: 1
                        color: Theme.accent
                    }
                }

                Column {
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: root.eraOptions

                        delegate: Item {
                            required property var modelData
                            required property int index
                            readonly property bool isActiveEra: (modelData.id === "auto" && Theme.autoEra)
                                || (!Theme.autoEra && Theme.manualEra === modelData.id)

                            width: parent.width
                            height: 42

                            RowLayout {
                                anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                                spacing: 10

                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color: isActiveEra ? Theme.accent : Theme.fgMuted
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        text: modelData.name
                                        color: Theme.fgPrimary
                                        font.family: Theme.fontUi
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: modelData.desc
                                        color: Theme.fgSecondary
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                    }
                                }

                                Text {
                                    visible: isActiveEra
                                    text: "ACTIVE"
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onEntered: root.selectedIndex = index
                                onClicked: {
                                    root.selectedIndex = index;
                                    root.launchSelected();
                                }
                            }
                        }
                    }
                }
            }

            // Quiet keyboard footer
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "[TAB] MODE   [↑↓] SELECT   [⏎] LAUNCH   [ESC] CLOSE"
                    color: Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: 9
                    font.letterSpacing: 0.8
                }
            }
        }
    }
}
