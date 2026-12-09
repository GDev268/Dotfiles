--- monitors.lua — Hyprland
--- Configura a disposição física e os parâmetros de cada monitor ligado.
---
--- Topologia (eixo X do mundo lógico):
---
---   [-1920 .. 0)          [0 .. 2560)
---   HDMI-A-1 secundário   DP-1 QHD (PRINCIPAL, 0x0)
---
--- DP-1     -> 2560x1440@144, 10-bit + HDR (VRR on)
--- HDMI-A-1 -> 1920x1080@75, 8-bit SDR (VRR off)

local QHD = "DP-1"       -- monitor principal: QHD @ 144 Hz com HDR
local FHD = "HDMI-A-1"   -- monitor secundário: FHD @ 75 Hz sem HDR

--- Configura a disposição física e parâmetros de cada monitor ligado.
local function configurar_monitores()

    -- 1) DP-1 — QHD, tudo no máximo que o painel/link permitem.
    hl.monitor({
        output            = QHD,
        mode              = "2560x1440@144",  -- QHD @ 144 Hz (nativo)
        -- mode           = "2560x1440@120",   -- fallback se o ecrã ficar preto
        position          = "0x0",            -- origem do mundo = monitor principal
        scale             = 1,                -- 27" QHD ~109 PPI -> escala 1:1
        cm                = "hdr",            -- HDR forçado com mapeamento SDR afinado
        bitdepth          = 10,               -- 10-bit
        sdrbrightness     = 1.3,              -- SDR mais vivo dentro do HDR
        sdrsaturation     = 1.08,             -- ligeiro boost de saturação
        sdr_min_luminance = 0.0,              -- pretos sem levantamento
        sdr_max_luminance = 300,              -- mais headroom para brancos SDR
        vrr               = 1,                -- VRR on (só ativa se o OSD permitir)
    })

    -- 2) HDMI-A-1 — FHD @ 75 Hz, SDR, à esquerda do QHD.
    hl.monitor({
        output   = FHD,
        mode     = "1920x1080@75",
        position = "-1920x0",   -- largura real do FHD: 1920 px
        scale    = 1,
        cm       = "srgb",      -- sem HDR
        bitdepth = 8,
        vrr      = 0,
    })

    -- 3) Se um dia houver um 3.º monitor, acrescenta aqui o bloco dele.
end

--- Mapeia sequências de áreas de trabalho a monitores específicos.
local function atribuir_workspaces()
    -- 1..10 no QHD (monitor principal, workspaces "de trabalho")
    for i = 1, 10 do
        hl.workspace_rule({
            workspace = tostring(i),
            monitor   = QHD,
            default   = (i == 1),   -- a 1 é a default do monitor
        })
    end

    -- 11..20 no FHD secundário
    for i = 11, 20 do
        hl.workspace_rule({
            workspace = tostring(i),
            monitor   = FHD,
            default   = (i == 11),
        })
    end
end

configurar_monitores()
atribuir_workspaces()
