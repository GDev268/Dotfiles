-- Solid era-shifting canvas is driven by Quickshell (WallpaperLayer.qml).
-- Original Wall1.png / Wall2.png remain untouched on disk.
hl.on("hyprland.start", function()
    hl.exec_cmd("pkill -x hyprpaper || true")
end)
