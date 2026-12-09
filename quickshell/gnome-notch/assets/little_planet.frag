#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uResolution;
    vec2 uMouse;
    float uHoverEnergy;
    float uWipe;
    float uCurEra;
    float uPrevEra;
    float uWiping;
};

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float smoothPattern(vec2 p) {
    return 0.5
        + 0.24 * sin(p.x * 5.2 + p.y * 3.1)
        + 0.15 * cos(p.x * 9.4 - p.y * 7.8)
        + 0.08 * sin((p.x - p.y) * 14.0)
        + 0.05 * cos((p.x + p.y) * 21.0);
}

vec3 eraBgColor(float era) {
    if (era < 0.5) return vec3(30.0, 24.0, 18.0) / 255.0;      // past #1E1812
    if (era > 1.5) return vec3(20.0, 18.0, 36.0) / 255.0;      // future #141224
    return vec3(16.0, 25.0, 40.0) / 255.0;                     // present #101928
}

vec3 eraAccentColor(float era) {
    if (era < 0.5) return vec3(229.0, 169.0, 82.0) / 255.0;    // past #E5A952
    if (era > 1.5) return vec3(92.0, 225.0, 198.0) / 255.0;    // future #5CE1C6
    return vec3(59.0, 158.0, 255.0) / 255.0;                   // present #3B9EFF
}

// Sample planet sphere, rim silhouettes, and sculpted clouds at rest grid coordinate n
void evalPlanetDot(vec2 n, float era, out vec3 dotCol, out float dotAlpha) {
    dotCol = vec3(0.55, 0.63, 0.78);
    dotAlpha = 0.0;

    float r2 = dot(n, n);
    float dist = sqrt(r2);

    // 1. Main Planet Sphere + Subtle Rim Silhouettes
    if (r2 <= 1.13) {
        if (r2 > 1.0) {
            float ang = atan(n.y, n.x);
            if (era > 1.5 && ((ang > -2.0 && ang < -1.75) || (ang > -1.2 && ang < -1.05))) {
                dotCol = vec3(128.0, 168.0, 236.0) / 255.0;
                dotAlpha = 0.26;
            } else if (era > 0.5 && era < 1.5 && ((ang > -1.9 && ang < -1.55) || (ang > 1.0 && ang < 1.25))) {
                dotCol = vec3(92.0, 206.0, 152.0) / 255.0;
                dotAlpha = 0.24;
            }
            return;
        }

        float nz = sqrt(max(0.0, 1.0 - r2));
        vec3 lightDir = normalize(vec3(-0.52, -0.54, 0.662));
        float diffuse = max(0.0, dot(vec3(n, nz), lightDir));
        float spec = pow(diffuse, 6.0);
        float rim = pow(1.0 - nz, 2.4);

        // Gentle center fade behind HomeWidget clock for clean readability
        float clockDist = length(vec2(n.x * 0.85, (n.y + 0.02) * 1.45));
        float clockFade = clockDist < 0.56 ? (0.58 + 0.42 * (clockDist / 0.56)) : 1.0;

        if (era > 1.5) {
            // FUTURE: Metallic Death-Egg paneled sphere
            float eyeDist = length(n - vec2(-0.06, -0.03));
            float portDist = length(n - vec2(0.34, 0.72));
            float cubeDist = max(abs(n.x - 0.22), abs(n.y + 0.56));
            float angle = atan(n.y + 0.03, n.x + 0.06);

            float ringF = fract(eyeDist * 7.5);
            float spokeF = fract((angle + 3.1415926) / (3.1415926 / 8.0));
            bool ringSeam = abs(ringF - 0.5) > 0.43;
            bool spokeSeam = eyeDist > 0.32 && abs(spokeF - 0.5) > 0.44;

            if (eyeDist < 0.16) {
                dotCol = vec3(62.0, 76.0, 132.0) / 255.0;
                dotAlpha = (0.12 + diffuse * 0.14) * clockFade;
            } else if (eyeDist < 0.25) {
                dotCol = vec3(92.0, 225.0, 198.0) / 255.0;
                dotAlpha = (0.28 + diffuse * 0.18) * clockFade;
            } else if (eyeDist < 0.32) {
                dotCol = vec3(168.0, 204.0, 255.0) / 255.0;
                dotAlpha = (0.22 + diffuse * 0.20) * clockFade;
            } else if (portDist > 0.09 && portDist < 0.22) {
                dotCol = portDist < 0.15 ? vec3(92.0, 225.0, 198.0) / 255.0 : vec3(136.0, 174.0, 240.0) / 255.0;
                dotAlpha = (0.24 + diffuse * 0.18) * clockFade;
            } else if (cubeDist < 0.09) {
                dotCol = n.y < -0.56 ? vec3(214.0, 236.0, 255.0) / 255.0 : vec3(116.0, 152.0, 226.0) / 255.0;
                dotAlpha = (0.30 + diffuse * 0.16) * clockFade;
            } else if (ringSeam || spokeSeam) {
                dotCol = vec3(42.0, 52.0, 92.0) / 255.0;
                dotAlpha = 0.09 * clockFade;
            } else {
                float checker = mod(floor(eyeDist * 7.5) + floor((angle + 3.1415926) / (3.1415926 / 8.0)), 2.0);
                if (spec > 0.28) dotCol = vec3(218.0, 236.0, 255.0) / 255.0;
                else dotCol = checker < 0.5 ? vec3(108.0, 146.0, 232.0) / 255.0 : vec3(82.0, 114.0, 196.0) / 255.0;
                dotAlpha = (0.14 + diffuse * 0.24 + spec * 0.14 + rim * 0.09) * clockFade;
            }
        } else if (era > 0.5) {
            // PRESENT: Uncluttered classic Little Planet
            float pat = smoothPattern(n);
            float crystalDist = length(vec2((n.x + 0.50) * 1.45, (n.y - 0.02) * 1.15));
            float chaosDist = length(vec2((n.x - 0.04) * 1.6, (n.y + 0.16) * 1.5));
            float speedwayBand = abs((n.y - 0.34) - (-n.x * 0.28));

            if (n.y < -0.44 + 0.13 * sin(n.x * 3.8) + (pat - 0.5) * 0.10) {
                bool canopy = n.y < -0.58 + 0.07 * cos(n.x * 6.0);
                dotCol = canopy ? vec3(86.0, 204.0, 144.0) / 255.0 : vec3(216.0, 180.0, 96.0) / 255.0;
                dotAlpha = (0.18 + diffuse * 0.24) * clockFade;
            } else if (n.y > 0.34 + 0.10 * cos(n.x * 4.2)) {
                bool isGear = length(n - vec2(0.46, 0.52)) < 0.20;
                bool techGrid = fract(abs(n.x * 9.0)) < 0.20 || fract(abs(n.y * 9.0)) < 0.20;
                if (isGear) dotCol = vec3(136.0, 224.0, 134.0) / 255.0;
                else dotCol = techGrid ? vec3(174.0, 152.0, 232.0) / 255.0 : vec3(122.0, 114.0, 188.0) / 255.0;
                dotAlpha = (0.16 + diffuse * 0.22) * clockFade;
            } else if (crystalDist < 0.25) {
                dotCol = crystalDist < 0.12 ? vec3(168.0, 244.0, 255.0) / 255.0 : vec3(92.0, 212.0, 238.0) / 255.0;
                dotAlpha = (0.24 + diffuse * 0.20) * clockFade;
            } else if (chaosDist < 0.22) {
                dotCol = vec3(194.0, 168.0, 236.0) / 255.0;
                dotAlpha = (0.20 + diffuse * 0.20) * clockFade;
            } else if (n.x < -0.10 && speedwayBand < 0.065) {
                dotCol = vec3(224.0, 188.0, 96.0) / 255.0;
                dotAlpha = (0.22 + diffuse * 0.18) * clockFade;
            } else if (n.x > 0.44 && n.y > -0.22 && n.y < 0.36) {
                dotCol = pat > 0.54 ? vec3(92.0, 198.0, 138.0) / 255.0 : vec3(206.0, 118.0, 92.0) / 255.0;
                dotAlpha = (0.17 + diffuse * 0.20) * clockFade;
            } else {
                dotCol = spec > 0.35 ? vec3(148.0, 206.0, 255.0) / 255.0 : vec3(59.0, 158.0, 255.0) / 255.0;
                dotAlpha = (0.13 + diffuse * 0.22 + rim * 0.08) * clockFade;
            }
        } else {
            // PAST: Ancient lush mossy sphere with twin upper lakes
            float pat = smoothPattern(n * 1.25);
            float lakeL = length(vec2((n.x + 0.26) * 1.35, (n.y + 0.28) * 1.85));
            float lakeR = length(vec2((n.x - 0.25) * 1.35, (n.y + 0.24) * 1.80));

            if (lakeL < 0.23 || lakeR < 0.21) {
                bool shore = (lakeL > 0.17 && lakeL < 0.23) || (lakeR > 0.15 && lakeR < 0.21);
                dotCol = shore ? vec3(156.0, 208.0, 214.0) / 255.0 : vec3(94.0, 166.0, 192.0) / 255.0;
                dotAlpha = (0.18 + diffuse * 0.18) * clockFade;
            } else if (pat > 0.64) {
                dotCol = vec3(228.0, 174.0, 96.0) / 255.0;
                dotAlpha = (0.18 + diffuse * 0.22) * clockFade;
            } else if (pat < 0.34) {
                dotCol = vec3(88.0, 138.0, 84.0) / 255.0;
                dotAlpha = (0.13 + diffuse * 0.18) * clockFade;
            } else {
                float j = hash21(floor(n * 24.0));
                dotCol = j > 0.55 ? vec3(142.0, 194.0, 118.0) / 255.0 : vec3(112.0, 164.0, 98.0) / 255.0;
                dotAlpha = (0.15 + diffuse * 0.22 + rim * 0.08) * clockFade;
            }
        }
        return;
    }

    // 2. Sculpted Dot-Matrix Clouds (Future & Past, outside planet rim)
    if (dist > 0.96 && dist < 1.75 && (era > 1.5 || era < 0.5)) {
        float density = 0.0;
        float topShade = 0.0;
        if (era > 1.5) {
            float wob = 0.16 * sin(n.x * 11.0 + n.y * 9.0);
            vec2 d; float cd; float dv;
            d = (n - vec2(-1.10,  0.04)) / vec2(0.26, 0.34); cd = length(d) + wob; if (cd < 1.0) { dv = 1.0 - cd; if (dv > density) { density = dv; topShade = clamp(0.5 - d.y * 0.5, 0.0, 1.0); } }
            d = (n - vec2(-0.78, -0.74)) / vec2(0.23, 0.16); cd = length(d) + wob; if (cd < 1.0) { dv = 1.0 - cd; if (dv > density) { density = dv; topShade = clamp(0.5 - d.y * 0.5, 0.0, 1.0); } }
            d = (n - vec2( 0.68, -0.82)) / vec2(0.28, 0.14); cd = length(d) + wob; if (cd < 1.0) { dv = 1.0 - cd; if (dv > density) { density = dv; topShade = clamp(0.5 - d.y * 0.5, 0.0, 1.0); } }
            d = (n - vec2( 1.18, -0.04)) / vec2(0.18, 0.36); cd = length(d) + wob; if (cd < 1.0) { dv = 1.0 - cd; if (dv > density) { density = dv; topShade = clamp(0.5 - d.y * 0.5, 0.0, 1.0); } }
            d = (n - vec2( 0.56,  0.44)) / vec2(0.32, 0.16); cd = length(d) + wob; if (cd < 1.0) { dv = 1.0 - cd; if (dv > density) { density = dv; topShade = clamp(0.5 - d.y * 0.5, 0.0, 1.0); } }
            d = (n - vec2(-0.34,  0.88)) / vec2(0.25, 0.14); cd = length(d) + wob; if (cd < 1.0) { dv = 1.0 - cd; if (dv > density) { density = dv; topShade = clamp(0.5 - d.y * 0.5, 0.0, 1.0); } }
        } else {
            float wob = 0.08 * cos(n.x * 7.0);
            float cd;
            cd = length((n - vec2(-1.24, -0.22)) / vec2(0.38, 0.11)) + wob; if (cd < 1.0) density = max(density, 1.0 - cd);
            cd = length((n - vec2( 1.20, -0.34)) / vec2(0.34, 0.10)) + wob; if (cd < 1.0) density = max(density, 1.0 - cd);
            cd = length((n - vec2(-0.98,  0.52)) / vec2(0.32, 0.10)) + wob; if (cd < 1.0) density = max(density, 1.0 - cd);
            cd = length((n - vec2( 1.06,  0.36)) / vec2(0.36, 0.11)) + wob; if (cd < 1.0) density = max(density, 1.0 - cd);
        }

        if (density > 0.12) {
            dotAlpha = (era > 1.5 ? 0.07 : 0.05) + density * (era > 1.5 ? 0.15 : 0.09);
            dotCol = era > 1.5
                ? (topShade > 0.48 ? vec3(226.0, 238.0, 255.0) / 255.0 : vec3(152.0, 178.0, 218.0) / 255.0)
                : vec3(224.0, 210.0, 186.0) / 255.0;
        }
    }
}

vec3 renderEra(vec2 fragPx, float era, vec2 center, float R, float stepPx, vec2 mousePx) {
    vec3 bg = eraBgColor(era);
    vec3 col = bg;

    vec2 rel = fragPx - center;
    vec2 baseCell = floor(rel / stepPx + 0.5);
    float baseDotRad = stepPx * 0.30;

    float fragMouseDist = length(fragPx - mousePx);

    if (uHoverEnergy <= 0.001 || fragMouseDist > 210.0) {
        // Fast 1-cell path (~95% of pixels at rest / outside hover radius)
        vec2 restPos = center + baseCell * stepPx;
        vec3 dotCol;
        float dotAlpha;
        evalPlanetDot((restPos - center) / R, era, dotCol, dotAlpha);
        if (dotAlpha > 0.005) {
            float aa = 1.0 - smoothstep(baseDotRad - 0.85, baseDotRad + 0.85, length(fragPx - restPos));
            col = mix(col, dotCol, min(0.50, dotAlpha) * aa);
        }
    } else {
        // Hover zone: 3x3 neighbor check so expanded circular region + pushed neighbors never clip
        for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
                vec2 cellId = baseCell + vec2(float(dx), float(dy));
                vec2 restPos = center + cellId * stepPx;

                vec3 dotCol;
                float dotAlpha;
                evalPlanetDot((restPos - center) / R, era, dotCol, dotAlpha);
                if (dotAlpha <= 0.005) continue;

                vec2 toDot = restPos - mousePx;
                float dMouse = length(toDot);

                // Circular hover region expands dots (1.0x -> 1.38x)
                float expandMask = smoothstep(95.0, 0.0, dMouse);
                // Surrounding ring gets pushed radially outward, then springs back cleanly
                float pushMask = smoothstep(195.0, 45.0, dMouse) * smoothstep(0.0, 32.0, dMouse);

                vec2 pushDir = (dMouse > 0.001) ? (toDot / dMouse) : vec2(0.0);
                vec2 dispPos = restPos + pushDir * (pushMask * stepPx * 0.82 * uHoverEnergy);

                float dotRad = baseDotRad * (1.0 + 0.38 * expandMask * uHoverEnergy);
                float aa = 1.0 - smoothstep(dotRad - 0.85, dotRad + 0.85, length(fragPx - dispPos));
                if (aa > 0.005) {
                    float finalA = min(0.54, dotAlpha * (1.0 + 0.22 * expandMask * uHoverEnergy)) * aa;
                    col = mix(col, dotCol, finalA);
                }
            }
        }
    }

    // 3. Clean Non-Overlapping Dot-Matrix Metallic Chain (starts outside planet rim dist > 1.015)
    float dist = length((center + baseCell * stepPx - center) / R);
    if (dist > 1.015 && fragPx.y > center.y + R * 0.85) {
        vec2 cStart = center + vec2(R * 0.35, R * 0.95);
        vec2 cEnd = vec2(center.x + R * 0.94, uResolution.y + 20.0);
        vec2 cDir = cEnd - cStart;
        float cLen = length(cDir);
        vec2 u = cDir / cLen;
        vec2 p = vec2(-u.y, u.x);

        vec2 relC = fragPx - cStart;
        float along = dot(relC, u);
        float across = dot(relC, p);

        if (along >= 0.0 && abs(across) < stepPx * 2.2) {
            float pitch = stepPx * 3.0;
            float linkIdx = floor(along / pitch + 0.5);
            float localAlong = along - linkIdx * pitch;
            float fade = max(0.20, 0.42 - (along / cLen) * 0.14);

            vec3 cBase = era < 0.5 ? vec3(190.0, 152.0, 98.0) / 255.0
                       : (era > 1.5 ? vec3(118.0, 168.0, 224.0) / 255.0 : vec3(102.0, 154.0, 232.0) / 255.0);
            vec3 cHi = era < 0.5 ? vec3(236.0, 206.0, 154.0) / 255.0
                     : (era > 1.5 ? vec3(204.0, 232.0, 255.0) / 255.0 : vec3(188.0, 220.0, 255.0) / 255.0);

            float minDist = 1e5;
            bool isLit = false;

            if (mod(linkIdx, 2.0) < 0.5) {
                for (int k = 0; k < 8; k++) {
                    float a = float(k) * (6.2831853 / 8.0);
                    vec2 pt = vec2(cos(a) * stepPx * 1.26, sin(a) * stepPx * 0.90);
                    float d = length(vec2(localAlong, across) - pt);
                    if (d < minDist) {
                        minDist = d;
                        isLit = (pt.y < 0.0 || pt.x < 0.0);
                    }
                }
            } else {
                for (int s = -1; s <= 1; s++) {
                    vec2 pt = vec2(float(s) * stepPx * 0.72, 0.0);
                    float d = length(vec2(localAlong, across) - pt);
                    if (d < minDist) {
                        minDist = d;
                        isLit = true;
                    }
                }
            }

            float aa = 1.0 - smoothstep(baseDotRad - 0.85, baseDotRad + 0.85, minDist);
            if (aa > 0.01) {
                col = mix(col, isLit ? cHi : cBase, (isLit ? fade : fade * 0.65) * aa);
            }
        }
    }

    return col;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 fragPx = uv * uResolution;
    vec2 mousePx = uMouse * uResolution;

    // Discrete subtle parallax shift with cursor
    vec2 parallax = (uMouse - vec2(0.5)) * vec2(-18.0, -12.0);
    vec2 center = vec2(uResolution.x * 0.5, uResolution.y * 0.485) + parallax;
    float R = min(uResolution.x, uResolution.y) * 0.275;
    float stepPx = max(6.0, floor(R / 42.0 + 0.5));

    // Phase-locked left-to-right slider wipe
    float era = (uv.x <= uWipe) ? uCurEra : uPrevEra;
    vec3 col = renderEra(fragPx, era, center, R, stepPx, mousePx);

    // Discrete 2px accent hairline along the wipe frontier
    if (uWiping > 0.5) {
        float edgeDist = abs(fragPx.x - uWipe * uResolution.x);
        float edgeMask = 1.0 - smoothstep(0.5, 2.0, edgeDist);
        col = mix(col, eraAccentColor(uCurEra), edgeMask * 0.26);
    }

    fragColor = vec4(col, 1.0) * qt_Opacity;
}
