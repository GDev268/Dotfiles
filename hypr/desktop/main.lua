-- Desktop profile: minimalist tiling rice with native Hyprland layout.
local function carregar_configuracoes()
    require("desktop.config")
    require("desktop.input")
    require("desktop.monitors")
    require("desktop.rules")
    require("desktop.binds")
    require("desktop.startup")
    require("desktop.wallpaper")
    require("desktop.theme")
end

carregar_configuracoes()
