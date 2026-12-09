-- Rice visual core: borderless rounded tiling, dark translucent surfaces.
hl.config({
    general = {
        layout = "dwindle",
        gaps_in = 6,
        gaps_out = { top = 6, right = 10, bottom = 10, left = 10 },
        border_size = 0,
        snap = { enabled = false },
    },
    dwindle = {
        preserve_split = true,
        smart_resizing = true,
        use_active_for_splits = true,
        default_split_ratio = 1.0,
        force_split = 0,
    },
    decoration = {
        rounding = 14,
        rounding_power = 2.0,
        active_opacity = 0.96,
        inactive_opacity = 0.90,
        fullscreen_opacity = 1.0,
        dim_inactive = true,
        dim_strength = 0.06,
        shadow = {
            enabled = true,
            range = 40,
            render_power = 3,
            offset = { 0, 10 },
            color = "rgba(00000066)",
        },
        blur = {
            enabled = true,
            size = 10,
            passes = 3,
            brightness = 0.95,
            contrast = 1.02,
            vibrancy = 0.08,
            vibrancy_darkness = 0.10,
            noise = 0.0,
            ignore_opacity = true,
            new_optimizations = true,
            popups = true,
            popups_ignorealpha = 0.2,
            xray = false,
        },
    },
    animations = { enabled = true },
    misc = {
        vrr = 1,
        animate_manual_resizes = true,
        animate_mouse_windowdragging = false,
    },
})

hl.curve("macDecel", { type = "bezier", points = {{0.16, 1.0}, {0.30, 1.0}} })
hl.curve("macSmooth", { type = "bezier", points = {{0.22, 1.0}, {0.36, 1.0}} })

for _, animation in ipairs({
    { "windowsIn", 2.6, "popin 94%", "macDecel" },
    { "windowsOut", 2.0, "popin 96%", "macSmooth" },
    { "windowsMove", 2.6, nil, "macDecel" },
    { "workspaces", 3.0, "slidefade 15%", "macDecel" },
    { "fade", 2.0, nil, "macSmooth" },
    { "fadeOut", 1.8, nil, "macSmooth" },
    { "layers", 1.8, "fade", "macSmooth" },
    { "layersIn", 1.8, "fade", "macSmooth" },
    { "layersOut", 1.5, "fade", "macSmooth" },
}) do
    hl.animation({
        leaf = animation[1],
        enabled = true,
        speed = animation[2],
        bezier = animation[4],
        style = animation[3],
    })
end
