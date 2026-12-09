-- Floating utilities only; browsers and files use the native tiling layout.
hl.window_rule({
    name = "rice-terminal-float",
    match = { class = "^(Alacritty|alacritty)$" },
    float = true,
    center = true,
    -- Responsive size: comfortable on both 1920x1080 and 2560x1440.
    size = { "monitor_w * 0.60", "monitor_h * 0.62" },
})
hl.window_rule({
    name = "rice-pulsemixer",
    match = { title = "^tui_menu$" },
    float = true,
    size = { 600, 450 },
    move = { "monitor_w - 620", "45" },
})
hl.window_rule({
    name = "rice-audio",
    match = { class = "^(pavucontrol|org.pulseaudio.pavucontrol)$" },
    float = true,
    size = { 440, 560 },
    move = { "monitor_w - 460", "45" },
})
hl.window_rule({
    name = "rice-network",
    match = { class = "^nm-connection-editor$" },
    float = true,
    size = { 500, 600 },
    move = { "monitor_w - 520", "45" },
})
hl.window_rule({
    name = "rice-bluetooth",
    match = {
        class = "^(org.gnome.ControlCenter|gnome-control-center)$",
        title = "^Bluetooth$",
    },
    float = true,
    size = { 720, 640 },
    move = { "monitor_w - 740", "45" },
})
hl.window_rule({
    name = "rice-calendar",
    match = { class = "^(org.gnome.Calendar)$" },
    float = true,
    size = { 800, 600 },
    move = { "monitor_w - 820", "45" },
})
hl.window_rule({
    name = "rice-clock-popup",
    match = { class = "^(com%.gpc%.ClockPopup|clock%-popup|ClockPopup)$" },
    float = true,
    size = { 360, 400 },
    move = { "monitor_w - 380", "45" },
})
hl.window_rule({
    name = "rice-clock-popup-title",
    match = { title = "^Clock$" },
    float = true,
    size = { 360, 400 },
    move = { "monitor_w - 380", "45" },
})
hl.window_rule({
    name = "rice-modal",
    match = { modal = true },
    float = true,
    center = true,
})

-- Rofi and Quickshell notch surfaces; give them the same glass treatment as windows.
hl.layer_rule({
    name = "rice-rofi-blur",
    match = { namespace = "^rofi$" },
    blur = true,
    ignore_alpha = 0.1,
})
hl.layer_rule({
    name = "rice-gnome-notch-blur",
    match = { namespace = "^gnome-notch-(bar|popover|toast|cc|spotlight|power|osd)$" },
    blur = true,
    ignore_alpha = 0.1,
})

-- Steam/Proton games inherit Steam's launch workspace through
-- misc:initial_workspace_tracking. If Steam is on the FHD monitor, the game
-- follows it there. Keep Steam games on the QHD primary instead.
hl.window_rule({
    name = "steam-games-on-qhd",
    match = { class = "^steam_app_[0-9]+$" },
    monitor = "DP-1",
    workspace = "unset",
})
