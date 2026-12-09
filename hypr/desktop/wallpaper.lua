-- Wallpapers matched to each panel's native resolution.
-- QHD (DP-1) -> 2560x1440, FHD (HDMI-A-1) -> 1920x1080.
hl.on("hyprland.start", function()
    hl.exec_cmd("pgrep -x hyprpaper >/dev/null || hyprpaper")
    hl.exec_cmd("sleep 1 && hyprctl hyprpaper wallpaper \"DP-1,/home/gpc/Imagens/Wallpapers/Wall1.png\"")
    hl.exec_cmd("sleep 1 && hyprctl hyprpaper wallpaper \"HDMI-A-1,/home/gpc/Imagens/Wallpapers/Wall2.png\"")
end)
