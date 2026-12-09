-- Arranque da sessão: aplicações de sistema
local apps_iniciadas = false

local function inicializar_apps_sistema()
    hl.on("hyprland.start", function()
        -- Guarda: evita duplicados em hyprctl reload
        if apps_iniciadas then return end
        apps_iniciadas = true

        -- 1. Notificações e indicadores (instantâneos)
        hl.exec_cmd("pgrep -x qs >/dev/null || QSG_RENDER_LOOP=threaded qs -c gnome-notch")
        hl.exec_cmd("nm-applet --indicator")
        hl.exec_cmd("blueman-applet")

        -- 2. Polkit: tem de estar de pé antes de qualquer app pedir privilégios
        hl.exec_cmd("systemctl --user start hyprpolkitagent")

        -- 3. Filtro de luz azul — Vila Nova de Famalicão (41.408N, 8.519W)
        --    pgrep: idempotente mesmo após hyprctl reload
        --    -e 3:-6 → começa na golden hour, termina após crepúsculo civil
        --    -d 2400 → transição de 40 min (imperceptível)
        --hl.exec_cmd("pgrep -x wlsunset >/dev/null || " ..
        --    "wlsunset -l 41.408 -L -8.519 -t 5000 -T 6500 -d 2400")

        -- 4. Docker Desktop: só daemon/engine, sem dashboard (~10-30s de VM)
        hl.exec_cmd("systemctl --user start docker-desktop")

        -- 5. RGB
        hl.exec_cmd("openrgb --startminimized -p WhiteProfile")

        -- 6. Global menu bridge (also lets Qt/Electron apps export menus)
        hl.exec_cmd("pgrep -f '[w]ayhud.py --daemon' >/dev/null || " ..
            "(sleep 2 && /home/gpc/.local/bin/wayhud --daemon >/tmp/wayhud-daemon.log 2>&1 &)")

        -- 7. Barra integrada no Quickshell (gnome-notch) — Waybar desativado

        -- 8. X11/XWayland: make the DP monitor the primary output.
        -- Steam/Proton fullscreen games use this X11 primary designation.
        hl.exec_cmd("xrandr --output DP-1 --primary")

        -- 9. Steam por último (I/O pesado)
        hl.exec_cmd("steam -silent")
    end)
end

inicializar_apps_sistema()
