import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: wall

    required property var modelData

    property string eraA: Theme.activeEra
    property string eraB: Theme.activeEra
    property bool frontIsB: false
    property real wipeProgress: 1.0

    property real targetParallaxX: 0.0
    property real targetParallaxY: 0.0
    property real parallaxX: targetParallaxX
    property real parallaxY: targetParallaxY

    Behavior on parallaxX { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
    Behavior on parallaxY { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }

    function eraWallpaperColor(era: string): color {
        if (era === "past") return "#1E1812";
        if (era === "future") return "#141224";
        return "#101928";
    }

    Connections {
        target: Theme
        function onActiveEraChanged(): void {
            const currentFrontEra = wall.frontIsB ? wall.eraB : wall.eraA;
            if (Theme.activeEra === currentFrontEra) return;
            wipeAnim.stop();
            wall.frontIsB = !wall.frontIsB;
            if (wall.frontIsB) {
                wall.eraB = Theme.activeEra;
            } else {
                wall.eraA = Theme.activeEra;
            }
            wall.wipeProgress = 0.0;
            wipeAnim.start();
        }
    }

    NumberAnimation {
        id: wipeAnim
        target: wall
        property: "wipeProgress"
        from: 0.0
        to: 1.0
        duration: 620
        easing.type: Easing.InOutCubic
    }

    screen: modelData
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "gnome-notch-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    component PlanetLayer: Item {
        id: pLayer
        required property string era
        required property real offsetX
        required property real offsetY

        Rectangle {
            anchors.fill: parent
            color: wall.eraWallpaperColor(pLayer.era)
        }

        Canvas {
            id: planetCanvas
            width: parent.width + 28
            height: parent.height + 28
            x: -14 + pLayer.offsetX
            y: -14 + pLayer.offsetY
            antialiasing: true
            renderTarget: Canvas.Image

            readonly property string currentEra: pLayer.era
            onCurrentEraChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                ctx.clearRect(0, 0, w, h);
                if (w <= 0 || h <= 0) return;

                const era = pLayer.era;
                const cx = w * 0.5;
                const cy = h * 0.485;
                const R = Math.min(w, h) * 0.27;
                const step = Math.max(5, Math.round(R / 44));

                function hashNoise(x, y) {
                    const s = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
                    return s - Math.floor(s);
                }

                function smoothPattern(nx, ny) {
                    return 0.5
                        + 0.24 * Math.sin(nx * 5.2 + ny * 3.1)
                        + 0.15 * Math.cos(nx * 9.4 - ny * 7.8)
                        + 0.08 * Math.sin((nx - ny) * 14.0)
                        + 0.05 * Math.cos((nx + ny) * 21.0);
                }

                function drawDot(x, y, rad, fillStyle) {
                    if (rad < 0.65) return;
                    ctx.fillStyle = fillStyle;
                    ctx.beginPath();
                    ctx.arc(x, y, rad, 0, Math.PI * 2);
                    ctx.fill();
                }

                // 1. Clean Dot-Matrix Metallic Chain (starts outside planet rim, zero overlapping dots)
                const chainStartX = cx + R * 0.35;
                const chainStartY = cy + R * 0.95;
                const chainEndX = cx + R * 0.92;
                const chainEndY = h + 16;
                const dxC = chainEndX - chainStartX;
                const dyC = chainEndY - chainStartY;
                const chainLen = Math.hypot(dxC, dyC);
                const ux = dxC / chainLen;
                const uy = dyC / chainLen;
                const px = -uy;
                const py = ux;

                const chainBaseRGB = era === "past"
                    ? "190, 152, 98"
                    : (era === "future" ? "118, 168, 224" : "102, 154, 232");
                const chainHiRGB = era === "past"
                    ? "236, 206, 154"
                    : (era === "future" ? "204, 232, 255" : "188, 220, 255");

                const linkPitch = step * 3.0;
                const linkHalfW = step * 0.92;
                const linkHalfL = step * 1.28;
                const totalLinks = Math.ceil(chainLen / linkPitch);

                for (let li = 0; li < totalLinks; li++) {
                    const centerD = li * linkPitch;
                    const t = centerD / chainLen;
                    const fade = Math.max(0.20, 0.42 - t * 0.14);
                    const lx0 = chainStartX + ux * centerD;
                    const ly0 = chainStartY + uy * centerD;

                    if (li % 2 === 0) {
                        // Face-on oval chain link (8 spaced dots, never overlapping)
                        const ringPts = 8;
                        for (let k = 0; k < ringPts; k++) {
                            const a = (k / ringPts) * Math.PI * 2;
                            const localAlong = Math.cos(a) * linkHalfL;
                            const localAcross = Math.sin(a) * linkHalfW;
                            const gx = lx0 + ux * localAlong + px * localAcross;
                            const gy = ly0 + uy * localAlong + py * localAcross;
                            if (Math.hypot((gx - cx) / R, (gy - cy) / R) <= 1.01) continue;
                            const isLit = (localAcross < 0 || localAlong < 0);
                            const col = isLit ? chainHiRGB : chainBaseRGB;
                            const dotA = isLit ? fade : fade * 0.62;
                            drawDot(gx, gy, step * (isLit ? 0.25 : 0.21), "rgba(" + col + "," + dotA.toFixed(3) + ")");
                        }
                    } else {
                        // Edge-on interlocking bar (3 spaced dots cleanly between ovals)
                        for (let s = -1; s <= 1; s++) {
                            const dAlong = s * (step * 0.72);
                            const gx = lx0 + ux * dAlong;
                            const gy = ly0 + uy * dAlong;
                            if (Math.hypot((gx - cx) / R, (gy - cy) / R) <= 1.01) continue;
                            const isEnd = Math.abs(s) === 1;
                            drawDot(gx, gy, step * (isEnd ? 0.22 : 0.27), "rgba(" + chainHiRGB + "," + (fade * (isEnd ? 0.72 : 0.95)).toFixed(3) + ")");
                        }
                    }
                }

                // 2. Sculpted Dot-Matrix Clouds (Future = puffy clusters around planet; Past = soft drifting wisps)
                if (era === "future" || era === "past") {
                    const clouds = era === "future"
                        ? [
                            { x: -1.10, y: 0.04, rx: 0.26, ry: 0.34, puff: true },
                            { x: -0.78, y: -0.74, rx: 0.23, ry: 0.16, puff: true },
                            { x: 0.68, y: -0.82, rx: 0.28, ry: 0.14, puff: true },
                            { x: 1.18, y: -0.04, rx: 0.18, ry: 0.36, puff: true },
                            { x: 0.56, y: 0.44, rx: 0.32, ry: 0.16, puff: true },
                            { x: -0.34, y: 0.88, rx: 0.25, ry: 0.14, puff: true }
                        ]
                        : [
                            { x: -1.24, y: -0.22, rx: 0.38, ry: 0.11, puff: false },
                            { x: 1.20, y: -0.34, rx: 0.34, ry: 0.10, puff: false },
                            { x: -0.98, y: 0.52, rx: 0.32, ry: 0.10, puff: false },
                            { x: 1.06, y: 0.36, rx: 0.36, ry: 0.11, puff: false }
                        ];

                    const minX = Math.floor((cx - R * 1.65) / step) * step;
                    const maxX = Math.ceil((cx + R * 1.65) / step) * step;
                    const minY = Math.floor((cy - R * 1.20) / step) * step;
                    const maxY = Math.ceil((cy + R * 1.20) / step) * step;

                    for (let gy = minY; gy <= maxY; gy += step) {
                        for (let gx = minX; gx <= maxX; gx += step) {
                            const nx = (gx - cx) / R;
                            const ny = (gy - cy) / R;
                            const dist = Math.hypot(nx, ny);
                            if (dist < 0.94) continue;

                            let density = 0;
                            let cloudTopShade = 0;
                            for (let i = 0; i < clouds.length; i++) {
                                const c = clouds[i];
                                const dx = (nx - c.x) / c.rx;
                                const dy = (ny - c.y) / c.ry;
                                const wobble = c.puff ? 0.18 * Math.sin(nx * 11 + ny * 9) : 0.08 * Math.cos(nx * 7);
                                const cd = Math.hypot(dx, dy) + wobble;
                                if (cd < 1.0) {
                                    const dVal = 1.0 - cd;
                                    if (dVal > density) {
                                        density = dVal;
                                        cloudTopShade = Math.max(0, 0.5 - dy * 0.5);
                                    }
                                }
                            }
                            if (density > 0.12) {
                                const rad = step * (0.14 + density * 0.24);
                                const a = (era === "future" ? 0.08 : 0.05) + density * (era === "future" ? 0.16 : 0.10);
                                const col = era === "future"
                                    ? (cloudTopShade > 0.48 ? "226, 238, 255" : "152, 178, 218")
                                    : "224, 210, 186";
                                drawDot(gx, gy, rad, "rgba(" + col + "," + a.toFixed(3) + ")");
                            }
                        }
                    }
                }

                // 3. Main High-Detail Dot-Matrix Little Planet Sphere
                const startX = Math.floor((cx - R - step * 3) / step) * step;
                const endX = Math.ceil((cx + R + step * 3) / step) * step;
                const startY = Math.floor((cy - R - step * 3) / step) * step;
                const endY = Math.ceil((cy + R + step * 3) / step) * step;

                const lx = -0.52;
                const ly = -0.54;
                const lz = 0.662;

                for (let gy = startY; gy <= endY; gy += step) {
                    for (let gx = startX; gx <= endX; gx += step) {
                        const nx = (gx - cx) / R;
                        const ny = (gy - cy) / R;
                        const r2 = nx * nx + ny * ny;

                        // Subtle rim silhouettes (structures/trees protruding slightly past R=1.0)
                        if (r2 > 1.0) {
                            if (r2 < 1.14) {
                                const ang = Math.atan2(ny, nx);
                                if (era === "future" && ((ang > -2.0 && ang < -1.75) || (ang > -1.2 && ang < -1.05))) {
                                    drawDot(gx, gy, step * 0.26, "rgba(128, 168, 236, 0.26)");
                                } else if (era === "present" && ((ang > -1.9 && ang < -1.55) || (ang > 1.0 && ang < 1.25))) {
                                    drawDot(gx, gy, step * 0.24, "rgba(92, 206, 152, 0.24)");
                                }
                            }
                            continue;
                        }

                        const nz = Math.sqrt(Math.max(0, 1.0 - r2));
                        const diffuse = Math.max(0, nx * lx + ny * ly + nz * lz);
                        const spec = Math.pow(diffuse, 6.0);
                        const rim = Math.pow(1.0 - nz, 2.4);

                        // Gentle center fade behind HomeWidget clock for clean readability
                        const clockDist = Math.hypot(nx * 0.85, (ny + 0.02) * 1.45);
                        const clockFade = clockDist < 0.56 ? (0.58 + 0.42 * (clockDist / 0.56)) : 1.0;

                        let rgb = "140, 160, 200";
                        let weight = 0.25 + diffuse * 0.65;
                        let alpha = (0.12 + diffuse * 0.26 + rim * 0.08) * clockFade;

                        if (era === "future") {
                            // Image 1: Detailed Death-Egg metallic sphere, concentric eye, lower chain port, cube spire, plate seams
                            const eyeDist = Math.hypot(nx + 0.06, ny + 0.03);
                            const portDist = Math.hypot(nx - 0.34, ny - 0.72);
                            const cubeDist = Math.max(Math.abs(nx - 0.22), Math.abs(ny + 0.56));
                            const angle = Math.atan2(ny + 0.03, nx + 0.06);

                            const ringIdx = Math.floor(eyeDist * 7.5);
                            const spokeIdx = Math.floor((angle + Math.PI) / (Math.PI / 8));
                            const ringSeam = Math.abs((eyeDist * 7.5) % 1.0 - 0.5) > 0.43;
                            const spokeSeam = eyeDist > 0.32 && Math.abs(((angle + Math.PI) / (Math.PI / 8)) % 1.0 - 0.5) > 0.44;

                            if (eyeDist < 0.16) {
                                // Deep recessed central core
                                rgb = "62, 76, 132";
                                weight = 0.26 + diffuse * 0.30;
                                alpha = (0.12 + diffuse * 0.14) * clockFade;
                            } else if (eyeDist < 0.25) {
                                // Glowing cyan-mint inner ring
                                rgb = "92, 225, 198";
                                weight = 0.72 + diffuse * 0.25;
                                alpha = (0.28 + diffuse * 0.18) * clockFade;
                            } else if (eyeDist < 0.32) {
                                // Raised metallic bevel ring
                                rgb = "168, 204, 255";
                                weight = 0.62 + spec * 0.35;
                                alpha = (0.22 + diffuse * 0.20) * clockFade;
                            } else if (portDist < 0.22 && portDist > 0.09) {
                                // Lower-right chain anchor port
                                rgb = portDist < 0.15 ? "92, 225, 198" : "136, 174, 240";
                                weight = 0.64;
                                alpha = (0.24 + diffuse * 0.18) * clockFade;
                            } else if (cubeDist < 0.09) {
                                // Iconic protruding cube structure (upper-right of Image 1)
                                rgb = ny < -0.56 ? "214, 236, 255" : "116, 152, 226";
                                weight = 0.76;
                                alpha = (0.30 + diffuse * 0.16) * clockFade;
                            } else if (ringSeam || spokeSeam) {
                                // Deep dark hull seams
                                rgb = "42, 52, 92";
                                weight = 0.18;
                                alpha = 0.09 * clockFade;
                            } else {
                                // Layered cobalt-steel plates with bright upper-left specular sheen
                                const checker = ((ringIdx + spokeIdx) % 2 === 0);
                                if (spec > 0.28) {
                                    rgb = "218, 236, 255";
                                } else {
                                    rgb = checker ? "108, 146, 232" : "82, 114, 196";
                                }
                                weight = 0.34 + diffuse * 0.56 + spec * 0.24;
                                alpha = (0.14 + diffuse * 0.24 + spec * 0.14 + rim * 0.09) * clockFade;
                            }
                        } else if (era === "present") {
                            // Image 2 (uncluttered essence): Palmtree Panic crown, Quartz crystal, Collision Chaos tower, Stardust ribbon, Metallic lower base
                            const n = smoothPattern(nx, ny);
                            const crystalDist = Math.hypot((nx + 0.50) * 1.45, (ny - 0.02) * 1.15);
                            const chaosDist = Math.hypot((nx - 0.04) * 1.6, (ny + 0.16) * 1.5);
                            const speedwayBand = Math.abs((ny - 0.34) - (-nx * 0.28));

                            if (ny < -0.44 + 0.13 * Math.sin(nx * 3.8) + (n - 0.5) * 0.10) {
                                // Palmtree Panic lush emerald canopy + golden beach rim
                                const isCanopy = ny < -0.58 + 0.07 * Math.cos(nx * 6.0);
                                rgb = isCanopy ? "86, 204, 144" : "216, 180, 96";
                                weight = 0.48 + diffuse * 0.46;
                                alpha = (0.18 + diffuse * 0.24) * clockFade;
                            } else if (ny > 0.34 + 0.10 * Math.cos(nx * 4.2)) {
                                // Metallic Madness / Wacky Workbench lower citadel
                                const isGear = Math.hypot(nx - 0.46, ny - 0.52) < 0.20;
                                const techGrid = (Math.abs((nx * 9) % 1) < 0.20 || Math.abs((ny * 9) % 1) < 0.20);
                                if (isGear) {
                                    rgb = "136, 224, 134";
                                } else {
                                    rgb = techGrid ? "174, 152, 232" : "122, 114, 188";
                                }
                                weight = techGrid ? 0.62 : (0.38 + diffuse * 0.42);
                                alpha = (0.16 + diffuse * 0.22) * clockFade;
                            } else if (crystalDist < 0.25) {
                                // Quartz Quadrant crystal cluster
                                rgb = crystalDist < 0.12 ? "168, 244, 255" : "92, 212, 238";
                                weight = 0.66 + diffuse * 0.28;
                                alpha = (0.24 + diffuse * 0.20) * clockFade;
                            } else if (chaosDist < 0.22) {
                                // Collision Chaos center floating fortress
                                rgb = "194, 168, 236";
                                weight = 0.58 + diffuse * 0.26;
                                alpha = (0.20 + diffuse * 0.20) * clockFade;
                            } else if (nx < -0.10 && speedwayBand < 0.065) {
                                // Stardust Speedway curving golden track
                                rgb = "224, 188, 96";
                                weight = 0.60;
                                alpha = (0.22 + diffuse * 0.18) * clockFade;
                            } else if (nx > 0.44 && ny > -0.22 && ny < 0.36) {
                                // Tidal Tempest / lush east island
                                rgb = n > 0.54 ? "92, 198, 138" : "206, 118, 92";
                                weight = 0.48 + diffuse * 0.38;
                                alpha = (0.17 + diffuse * 0.20) * clockFade;
                            } else {
                                // Deep Sonic CD cobalt ocean with specular glint
                                rgb = spec > 0.35 ? "148, 206, 255" : "59, 158, 255";
                                weight = 0.30 + diffuse * 0.46 + spec * 0.18;
                                alpha = (0.13 + diffuse * 0.22 + rim * 0.08) * clockFade;
                            }
                        } else {
                            // Image 3 (Past): Ancient verdant planet with twin upper lakes, organic hills & crater terraces
                            const n = smoothPattern(nx * 1.25, ny * 1.25);
                            const lakeLeft = Math.hypot((nx + 0.26) * 1.35, (ny + 0.28) * 1.85);
                            const lakeRight = Math.hypot((nx - 0.25) * 1.35, (ny + 0.24) * 1.80);

                            if (lakeLeft < 0.23 || lakeRight < 0.21) {
                                // Twin ancient lakes with bright shoreline ring
                                const shore = (lakeLeft > 0.17 && lakeLeft < 0.23) || (lakeRight > 0.15 && lakeRight < 0.21);
                                rgb = shore ? "156, 208, 214" : "94, 166, 192";
                                weight = shore ? 0.56 : 0.40 + diffuse * 0.30;
                                alpha = (0.18 + diffuse * 0.18) * clockFade;
                            } else if (n > 0.64) {
                                // Sunlit golden-amber ancient cliffs/plateaus
                                rgb = "228, 174, 96";
                                weight = 0.50 + diffuse * 0.44;
                                alpha = (0.18 + diffuse * 0.22) * clockFade;
                            } else if (n < 0.34) {
                                // Deep forest valleys
                                rgb = "88, 138, 84";
                                weight = 0.32 + diffuse * 0.36;
                                alpha = (0.13 + diffuse * 0.18) * clockFade;
                            } else {
                                // Lush mossy sage-green ancient surface
                                const j = hashNoise(Math.round(nx * 24), Math.round(ny * 24));
                                rgb = j > 0.55 ? "142, 194, 118" : "112, 164, 98";
                                weight = 0.38 + diffuse * 0.48;
                                alpha = (0.15 + diffuse * 0.22 + rim * 0.08) * clockFade;
                            }
                        }

                        const dotRadius = step * (0.11 + Math.min(1.0, weight) * 0.26);
                        drawDot(gx, gy, dotRadius, "rgba(" + rgb + "," + Math.min(0.46, alpha).toFixed(3) + ")");
                    }
                }
            }
        }
    }

    Item {
        id: rootStage
        anchors.fill: parent

        HoverHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onPointChanged: {
                if (rootStage.width <= 0 || rootStage.height <= 0) return;
                const nx = (point.position.x / rootStage.width) - 0.5;
                const ny = (point.position.y / rootStage.height) - 0.5;
                wall.targetParallaxX = -nx * 18;
                wall.targetParallaxY = -ny * 12;
            }
        }

        // Layer A
        Item {
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
            }
            z: wall.frontIsB ? 0 : 1
            width: wall.frontIsB ? parent.width : Math.round(parent.width * wall.wipeProgress)
            clip: true

            PlanetLayer {
                width: rootStage.width
                height: rootStage.height
                era: wall.eraA
                offsetX: wall.parallaxX
                offsetY: wall.parallaxY
            }
        }

        // Layer B
        Item {
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
            }
            z: wall.frontIsB ? 1 : 0
            width: wall.frontIsB ? Math.round(parent.width * wall.wipeProgress) : parent.width
            clip: true

            PlanetLayer {
                width: rootStage.width
                height: rootStage.height
                era: wall.eraB
                offsetX: wall.parallaxX
                offsetY: wall.parallaxY
            }
        }
    }
}
