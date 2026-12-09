-- Rice workflow: native tiling navigation, Spotlight, and hardware keys.

-- Spotlight / applications
hl.bind("SUPER + SPACE", hl.dsp.exec_cmd("qs -c gnome-notch ipc call notch toggleSpotlight"),
    { description = "Spotlight: application launcher" })
hl.bind("SUPER + TAB", hl.dsp.exec_cmd("qs -c gnome-notch ipc call notch toggleSpotlight"))
hl.bind("SUPER + ALT + SPACE", hl.dsp.exec_cmd("/home/gpc/.local/bin/wayhud"),
    { description = "Global menu for the focused app" })
hl.bind("SUPER + Z", hl.dsp.exec_cmd("alacritty"))
hl.bind("SUPER + E", hl.dsp.exec_cmd("nautilus"))

-- Windows
hl.bind("SUPER + V", hl.dsp.window.float({ action = "toggle" }),
    { description = "Toggle floating" })
hl.bind("SUPER + P", hl.dsp.window.pseudo({ action = "toggle" }),
    { description = "Toggle pseudo-tiling" })
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind("SUPER + M", hl.dsp.exit())
hl.bind("SUPER + SHIFT + M", hl.dsp.exit())
hl.bind("SUPER + X", hl.dsp.exec_cmd("qs -c gnome-notch ipc call notch togglePower"))
hl.bind("SUPER + N", hl.dsp.exec_cmd("qs -c gnome-notch ipc call notch toggle"))
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd("qs -c gnome-notch ipc call notch cycleEra"),
    { description = "Time Warp: cycle Past / Present / Future era" })
hl.bind("SUPER + PRINT", hl.dsp.exec_cmd('grim -g "$(slurp)" - | wl-copy'))

-- Workspaces
hl.bind("SUPER + RIGHT", hl.dsp.focus({ workspace = "r+1" }))
hl.bind("SUPER + LEFT", hl.dsp.focus({ workspace = "r-1" }))
hl.bind("SUPER + ALT + RIGHT", hl.dsp.window.move({ workspace = "r+1" }))
hl.bind("SUPER + ALT + LEFT", hl.dsp.window.move({ workspace = "r-1" }))

for i = 1, 9 do
    hl.bind("SUPER + " .. i, hl.dsp.focus({ workspace = tostring(i) }))
    hl.bind("SUPER + SHIFT + " .. i, hl.dsp.window.move({ workspace = tostring(i) }))
end

-- Native tiling focus and reordering
for key, direction in pairs({ H = "left", J = "down", K = "up", L = "right" }) do
    hl.bind("SUPER + " .. key, hl.dsp.focus({ direction = direction }))
    hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.swap({ direction = direction }))
end

-- Resize the active split with the native dwindle layout
hl.bind("SUPER + CTRL + LEFT", hl.dsp.layout("splitratio -0.1"), { repeating = true })
hl.bind("SUPER + CTRL + RIGHT", hl.dsp.layout("splitratio +0.1"), { repeating = true })
hl.bind("SUPER + CTRL + R", hl.dsp.layout("splitratio 1.0"))

-- Maximize without leaving the tiling layout
hl.bind("SUPER + CTRL + UP", hl.dsp.window.fullscreen({ action = "toggle", mode = "maximized" }))
hl.bind("SUPER + CTRL + DOWN", hl.dsp.window.fullscreen({ action = "unset", mode = "maximized" }))

-- Mouse: SUPER + left drag moves, SUPER + right drag resizes natively.
hl.bind("SUPER + mouse:272", hl.dsp.window.drag())
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Hardware keys
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("bash -c 'brightnessctl set 5%+ && pct=$(brightnessctl -m | cut -d, -f4 | tr -d %); qs -c gnome-notch ipc call notch showBrightnessOsd \"$pct\"'"))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("bash -c 'brightnessctl set 5%- && pct=$(brightnessctl -m | cut -d, -f4 | tr -d %); qs -c gnome-notch ipc call notch showBrightnessOsd \"$pct\"'"))
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"))
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%-"))
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"))
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"))
