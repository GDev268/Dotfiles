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
    property int selectedIndex: 0
    property var launchHistory: ({})

    readonly property bool isCommandMode: query.trim().startsWith(">")
    readonly property string commandText: isCommandMode ? query.trim().slice(1).trim() : ""

    // Safe inline calculator (only numbers, operators, parens, spaces)
    readonly property string calcResult: {
        const raw = query.trim();
        if (raw.length < 2 || isCommandMode) return "";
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
        let nIdx = 0;
        let score = 0;
        let consecutive = 0;
        let prevBoundary = true;

        for (let hIdx = 0; hIdx < haystack.length && nIdx < needle.length; hIdx++) {
            const ch = haystack[hIdx];
            const isBoundary = (hIdx === 0 || prevBoundary);
            prevBoundary = (ch === " " || ch === "-" || ch === "_" || ch === ".");

            if (ch === needle[nIdx]) {
                nIdx++;
                consecutive++;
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
        if (isCommandMode) return [];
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
            if (name === q) {
                score = 1000;
            } else if (name.startsWith(q)) {
                score = 820 - (name.length - q.length);
            } else if (acronymOf(name).startsWith(q) && q.length >= 2) {
                score = 740;
            } else if (name.indexOf(q) !== -1) {
                score = 620 - name.indexOf(q) * 2;
            } else if (tokens.length > 1 && tokens.every(t => combined.indexOf(t) !== -1)) {
                score = 520;
            } else {
                const fName = fuzzyScore(q, name);
                if (fName > 0) {
                    score = 360 + fName;
                } else if (generic.indexOf(q) !== -1 || id.indexOf(q) !== -1) {
                    score = 320;
                } else if (comment.indexOf(q) !== -1 || execStr.indexOf(q) !== -1) {
                    score = 220;
                } else {
                    const fComb = fuzzyScore(q, generic + " " + id);
                    if (fComb > 0) score = 150 + fComb;
                }
            }

            if (score > 0) {
                scored.push({ score: score + boost, app: app });
            }
        }

        scored.sort((a, b) => {
            if (b.score !== a.score) return b.score - a.score;
            return (a.app.name || "").localeCompare(b.app.name || "");
        });

        return scored.slice(0, 8).map(item => item.app);
    }

    onQueryChanged: selectedIndex = 0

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
                if (parsed && typeof parsed === "object") {
                    root.launchHistory = parsed;
                }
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

    implicitWidth: 568
    implicitHeight: spotCol.implicitHeight + 40

    function launchSelected(): void {
        if (isCommandMode) {
            if (commandText.length > 0) {
                Quickshell.execDetached(["bash", "-lc", commandText]);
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
            app.execute();
            shellState.spotlightOpen = false;
        }
    }

    Connections {
        target: shellState
        function onSpotlightOpenChanged(): void {
            if (shellState.spotlightOpen) {
                root.showing = true;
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
                if (!shellState.spotlightOpen) root.showing = false;
            }
        }
    }

    HyprlandFocusGrab {
        active: shellState.spotlightOpen
        windows: [root]
        onCleared: shellState.spotlightOpen = false
    }

    Rectangle {
        anchors.centerIn: parent
        width: 556
        height: spotCol.implicitHeight + 28
        radius: 22
        color: Theme.glassSurface
        opacity: root.animProgress
        scale: 0.95 + 0.05 * root.animProgress

        ColumnLayout {
            id: spotCol
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 14
            }
            spacing: 10

            // Search bar
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                spacing: 12

                Text {
                    text: root.isCommandMode ? "󰆍" : (root.calcResult.length > 0 ? "󰃬" : "󰍉")
                    color: Theme.fgSecondary
                    font.family: Theme.fontIcon
                    font.pixelSize: 18
                }

                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    color: Theme.fgPrimary
                    selectionColor: Theme.glassActive
                    selectedTextColor: Theme.fgPrimary
                    font.family: Theme.fontUi
                    font.pixelSize: 17
                    font.weight: Font.Normal
                    clip: true
                    onTextChanged: root.query = text

                    Keys.onEscapePressed: shellState.spotlightOpen = false
                    Keys.onReturnPressed: root.launchSelected()
                    Keys.onEnterPressed: root.launchSelected()
                    Keys.onDownPressed: {
                        if (root.results.length > 0) {
                            root.selectedIndex = (root.selectedIndex + 1) % root.results.length;
                        }
                    }
                    Keys.onUpPressed: {
                        if (root.results.length > 0) {
                            root.selectedIndex = (root.selectedIndex - 1 + root.results.length) % root.results.length;
                        }
                    }
                    Keys.onTabPressed: {
                        if (root.results.length > 0) {
                            root.selectedIndex = (root.selectedIndex + 1) % root.results.length;
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: searchInput.text.length === 0
                        text: "Search apps, math, or > command..."
                        color: Theme.fgMuted
                        font.family: Theme.fontUi
                        font.pixelSize: 16
                    }
                }
            }

            Rectangle {
                visible: root.results.length > 0 || root.isCommandMode || root.calcResult.length > 0
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.hairline
            }

            // Inline calculator result row
            Rectangle {
                visible: root.calcResult.length > 0
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 12
                color: Theme.glassActive

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    Text {
                        text: "="
                        color: Theme.fgSecondary
                        font.family: Theme.fontUi
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.calcResult
                        color: Theme.fgPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "Copy"
                        color: Theme.fgMuted
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                    }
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
                implicitHeight: 44
                radius: 12
                color: Theme.glassActive

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    Text {
                        text: "󰆍"
                        color: Theme.frost
                        font.family: Theme.fontIcon
                        font.pixelSize: 15
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.commandText.length > 0 ? "Run: " + root.commandText : "Type a shell command..."
                        color: Theme.fgPrimary
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.launchSelected()
                }
            }

            // Results list with smoothly lerped selection pill
            Item {
                visible: !root.isCommandMode && root.results.length > 0
                Layout.fillWidth: true
                implicitHeight: root.results.length * 44

                Rectangle {
                    width: parent.width
                    height: 40
                    radius: 12
                    color: Theme.glassActive
                    y: root.selectedIndex * 44 + 2

                    Behavior on y { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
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
                                anchors {
                                    fill: parent
                                    leftMargin: 10
                                    rightMargin: 10
                                }
                                spacing: 11

                                IconImage {
                                    implicitSize: 24
                                    source: modelData.icon ? Quickshell.iconPath(modelData.icon, "application-x-executable") : ""
                                    asynchronous: true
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
                                onClicked: {
                                    root.selectedIndex = index;
                                    root.launchSelected();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
