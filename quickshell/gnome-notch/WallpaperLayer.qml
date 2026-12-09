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
                const R = Math.min(w, h) * 0.265;
                const step = Math.max(7, Math.round(R / 34));

                function hashNoise(x, y) {
                    const s = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
                    return s - Math.floor(s);
                }

                function smoothPattern(nx, ny) {
                    return 0.5
                        + 0.26 * Math.sin(nx * 5.2 + ny * 3.1)
                        + 0.16 * Math.cos(nx * 9.4 - ny * 7.8)
                        + 0.08 * Math.sin((nx - ny) * 14.0);
                }

                function drawDot(x, y, rad, fillStyle) {
                    if (rad < 0.7) return;
                    ctx.fillStyle = fillStyle;
                    ctx.beginPath();
                    ctx.arc(x, y, rad, 0, Math.PI * 2);
                    ctx.fill();
                }

                // 1. Subtle dot-matrix chain from lower-right rim to bottom edge (all 3 eras)
                const chainStartX = cx + R * 0.30;
                const chainStartY = cy + R * 0.90;
                const chainEndX = cx + R * 0.88;
                const chainEndY = h + 12;
                const dxC = chainEndX - chainStartX;
                const dyC = chainEndY - chainStartY;
                const chainLen = Math.hypot(dxC, dyC);
                const ux = dxC / chainLen;
                const uy = dyC / chainLen;
                const px = -uy;
                const py = ux;

                const chainRGB = era === "past"
                    ? "196, 162, 112"
                    : (era === "future" ? "116, 178, 198" : "104, 152, 224");

                const linkSpacing = step * 1.45;
                let linkIdx = 0;
                for (let d = 0; d < chainLen; d += linkSpacing) {
                    const bx = chainStartX + ux * d;
                    const by = chainStartY + uy * d;
                    const t = d / chainLen;
                    const alpha = (0.28 - t * 0.08);
                    const isWide = (linkIdx % 2 === 0);

                    if (isWide) {
                        const spread = step * 0.52;
                        drawDot(bx + px * spread, by + py * spread, step * 0.24, "rgba(" + chainRGB + "," + alpha.toFixed(3) + ")");
                        drawDot(bx - px * spread, by - py * spread, step * 0.24, "rgba(" + chainRGB + "," + (alpha * 0.78).toFixed(3) + ")");
                        drawDot(bx, by, step * 0.14, "rgba(" + chainRGB + "," + (alpha * 0.42).toFixed(3) + ")");
                    } else {
                        drawDot(bx, by, step * 0.27, "rgba(" + chainRGB + "," + (alpha * 0.92).toFixed(3) + ")");
                    }
                    linkIdx++;
                }

                // 2. Future era subtle floating dot-clouds around planet (from Image 1)
                if (era === "future") {
                    const clouds = [
                        { x: -1.12, y: 0.06, rx: 0.26, ry: 0.34 },
                        { x: -0.78, y: -0.74, rx: 0.22, ry: 0.16 },
                        { x: 0.66, y: -0.84, rx: 0.28, ry: 0.14 },
                        { x: 1.18, y: -0.05, rx: 0.18, ry: 0.36 },
                        { x: 0.52, y: 0.46, rx: 0.32, ry: 0.16 },
                        { x: -0.34, y: 0.88, rx: 0.26, ry: 0.14 }
                    ];
                    const minX = Math.floor((cx - R * 1.45) / step) * step;
                    const maxX = Math.ceil((cx + R * 1.45) / step) * step;
                    const minY = Math.floor((cy - R * 1.15) / step) * step;
                    const maxY = Math.ceil((cy + R * 1.15) / step) * step;

                    for (let gy = minY; gy <= maxY; gy += step) {
                        for (let gx = minX; gx <= maxX; gx += step) {
                            const nx = (gx - cx) / R;
                            const ny = (gy - cy) / R;
                            const dist = Math.hypot(nx, ny);
                            if (dist < 0.96) continue;
                            let density = 0;
                            for (let i = 0; i < clouds.length; i++) {
                                const c = clouds[i];
                                const cd = Math.hypot((nx - c.x) / c.rx, (ny - c.y) / c.ry);
                                if (cd < 1.0) {
                                    density = Math.max(density, 1.0 - cd);
                                }
                            }
                            if (density > 0.12) {
                                const rad = step * (0.14 + density * 0.20);
                                const a = 0.06 + density * 0.13;
                                drawDot(gx, gy, rad, "rgba(196, 214, 238," + a.toFixed(3) + ")");
                            }
                        }
                    }
                }

                // 3. Main Dot-Matrix Little Planet Sphere
                const startX = Math.floor((cx - R - step) / step) * step;
                const endX = Math.ceil((cx + R + step) / step) * step;
                const startY = Math.floor((cy - R - step) / step) * step;
                const endY = Math.ceil((cy + R + step) / step) * step;

                // Light vector (upper-left studio key light)
                const lx = -0.48;
                const ly = -0.52;
                const lz = 0.706;

                for (let gy = startY; gy <= endY; gy += step) {
                    for (let gx = startX; gx <= endX; gx += step) {
                        const nx = (gx - cx) / R;
                        const ny = (gy - cy) / R;
                        const r2 = nx * nx + ny * ny;
                        if (r2 > 1.0) continue;

                        const nz = Math.sqrt(Math.max(0, 1.0 - r2));
                        const diffuse = Math.max(0, nx * lx + ny * ly + nz * lz);
                        const rim = Math.pow(1.0 - nz, 2.2);

                        // Subtle center attenuation right behind the HomeWidget clock for clean readability
                        const clockDist = Math.hypot(nx * 0.85, (ny + 0.03) * 1.45);
                        const clockFade = clockDist < 0.55 ? (0.64 + 0.36 * (clockDist / 0.55)) : 1.0;

                        let rgb = "140, 160, 200";
                        let weight = 0.25 + diffuse * 0.65;
                        let alpha = (0.12 + diffuse * 0.24 + rim * 0.08) * clockFade;

                        if (era === "future") {
                            // Image 1: Metallic Death-Egg paneled sphere with concentric central eye + lower port
                            const eyeDist = Math.hypot(nx + 0.06, ny + 0.04);
                            const portDist = Math.hypot(nx - 0.34, ny - 0.72);
                            const angle = Math.atan2(ny + 0.04, nx + 0.06);

                            const ringSeam = Math.abs((eyeDist * 6.5) % 1.0 - 0.5) > 0.44;
                            const spokeSeam = eyeDist > 0.34 && Math.abs(((angle + Math.PI) / (Math.PI / 6)) % 1.0 - 0.5) > 0.45;

                            if (eyeDist < 0.18) {
                                // Recessed dark core
                                rgb = "74, 88, 138";
                                weight = 0.28 + diffuse * 0.32;
                                alpha = (0.12 + diffuse * 0.14) * clockFade;
                            } else if (eyeDist < 0.29) {
                                // Glowing mechanical central ring
                                rgb = "92, 225, 198";
                                weight = 0.68 + diffuse * 0.28;
                                alpha = (0.24 + diffuse * 0.20) * clockFade;
                            } else if (portDist < 0.20 && portDist > 0.10) {
                                // Lower-right chain port ring
                                rgb = "110, 210, 218";
                                weight = 0.62;
                                alpha = (0.22 + diffuse * 0.16) * clockFade;
                            } else if (ringSeam || spokeSeam) {
                                // Panel groove lines
                                rgb = "58, 66, 108";
                                weight = 0.22;
                                alpha = 0.10 * clockFade;
                            } else {
                                // Cool cobalt-steel metallic plating
                                const panelTint = ((Math.floor(eyeDist * 6.5) + Math.floor((angle + Math.PI) / (Math.PI / 6))) % 2 === 0);
                                rgb = panelTint ? "102, 136, 214" : "86, 114, 188";
                                weight = 0.36 + diffuse * 0.54;
                                alpha = (0.14 + diffuse * 0.24 + rim * 0.09) * clockFade;
                            }
                        } else if (era === "present") {
                            // Image 2 (simplified, clean): Upper lush green/gold crescent, cobalt sea, crystal glint, lower tech base
                            const n = smoothPattern(nx, ny);
                            const crystalDist = Math.hypot((nx + 0.54) * 1.4, (ny - 0.02) * 1.1);

                            if (ny < -0.44 + 0.14 * Math.sin(nx * 3.8) + (n - 0.5) * 0.12) {
                                // Upper Palmtree Panic lush green & warm sand rim
                                const isRim = ny < -0.62 + 0.08 * Math.cos(nx * 5.0);
                                rgb = isRim ? "84, 198, 146" : "208, 174, 96";
                                weight = 0.48 + diffuse * 0.44;
                                alpha = (0.18 + diffuse * 0.22) * clockFade;
                            } else if (ny > 0.32 + 0.12 * Math.cos(nx * 4.0)) {
                                // Lower Metallic Madness / Wacky Workbench clean tech plateau
                                const techGrid = (Math.abs(nx * 8 % 1) < 0.18 || Math.abs(ny * 8 % 1) < 0.18);
                                rgb = techGrid ? "158, 140, 218" : "116, 108, 178";
                                weight = techGrid ? 0.58 : (0.36 + diffuse * 0.40);
                                alpha = (0.16 + diffuse * 0.20) * clockFade;
                            } else if (crystalDist < 0.26) {
                                // Quartz Quadrant crystal highlight
                                rgb = "102, 224, 240";
                                weight = 0.64 + diffuse * 0.26;
                                alpha = (0.22 + diffuse * 0.20) * clockFade;
                            } else if (nx > 0.46 && ny > -0.22 && ny < 0.38) {
                                // Right lush island coast
                                rgb = "88, 192, 138";
                                weight = 0.46 + diffuse * 0.36;
                                alpha = (0.16 + diffuse * 0.20) * clockFade;
                            } else {
                                // Deep Sonic CD cobalt ocean
                                rgb = "59, 158, 255";
                                weight = 0.30 + diffuse * 0.44;
                                alpha = (0.13 + diffuse * 0.20 + rim * 0.08) * clockFade;
                            }
                        } else {
                            // Image 3 (Past): Ancient lush green/amber sphere with twin curved upper lakes & organic terraces
                            const n = smoothPattern(nx * 1.15, ny * 1.15);
                            const lakeLeft = Math.hypot((nx + 0.26) * 1.35, (ny + 0.28) * 1.9);
                            const lakeRight = Math.hypot((nx - 0.25) * 1.35, (ny + 0.25) * 1.85);

                            if (lakeLeft < 0.24 || lakeRight < 0.22) {
                                // Twin ancient lakes from Image 3
                                rgb = "106, 176, 196";
                                weight = 0.44 + diffuse * 0.32;
                                alpha = (0.18 + diffuse * 0.18) * clockFade;
                            } else if (n > 0.62) {
                                // Warm amber-gold sunlit ancient highlands
                                rgb = "224, 172, 94";
                                weight = 0.48 + diffuse * 0.42;
                                alpha = (0.16 + diffuse * 0.22) * clockFade;
                            } else {
                                // Lush mossy sage-green ancient surface
                                const j = hashNoise(Math.round(nx * 18), Math.round(ny * 18));
                                rgb = j > 0.55 ? "132, 184, 114" : "104, 152, 92";
                                weight = 0.36 + diffuse * 0.48;
                                alpha = (0.14 + diffuse * 0.22 + rim * 0.07) * clockFade;
                            }
                        }

                        const dotRadius = step * (0.11 + Math.min(1.0, weight) * 0.24);
                        drawDot(gx, gy, dotRadius, "rgba(" + rgb + "," + Math.min(0.42, alpha).toFixed(3) + ")");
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
