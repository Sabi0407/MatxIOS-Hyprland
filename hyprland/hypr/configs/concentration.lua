-- MODE CONCENTRATION (Super+Ctrl+F) : tout s'efface autour de la fenêtre active.
--   · Ne pas déranger (mode « Travail » de l'île : notifications coupées, filtre de nuit coupé),
--   · fenêtres sans focus nettement assombries (dim_strength 0.55) : seule la fenêtre active ressort.
-- Un second appui remet tout comme avant (le mode d'usage de l'île d'avant est rétabli, les réglages d'assombrissement
-- relus dans la configuration). Un rechargement de la configuration réinitialise l'assombrissement ; refaire deux
-- appuis rétablit alors l'état propre.

local OSD = "~/.config/Scripts/hypr/osd-aide.sh "
local FLAGS = (os.getenv("HOME") or "") .. "/.local/state/dynamique-island/flags.json"
local IPC = "qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island "

local actif = false
local avant = { mode = "normal", dim = nil, force = nil, dim_inactive = nil }

-- Mode d'usage actuel de l'île (« normal » quand rien n'est mémorisé).
local function mode_ile()
    local f = io.open(FLAGS, "r")
    if not f then return "normal" end
    local txt = f:read("a") or ""
    f:close()
    local m = txt:match('"activeMode"%s*:%s*"(%w*)"')
    return (m and m ~= "") and m or "normal"
end

local function basculer()
    if not actif then
        actif = true
        avant.mode = mode_ile()
        avant.dim = hl.get_config("decoration.dim_strength")
        avant.dim_inactive = hl.get_config("decoration.dim_inactive")
        hl.config({ decoration = { dim_inactive = true, dim_strength = 0.55 } })
        -- le mode « Travail » annonce lui-même son OSD ; le message de concentration vient juste après.
        hl.exec_cmd("sh -c '" .. IPC .. "mode travail; sleep 0.4; " .. OSD .. "\"Concentration  ·  notifications coupées, fenêtres autour assombries\" moon'")
    else
        actif = false
        hl.config({ decoration = {
            dim_inactive = avant.dim_inactive ~= false,
            dim_strength = type(avant.dim) == "number" and avant.dim or 0.06,
        } })
        hl.exec_cmd("sh -c '" .. IPC .. "mode " .. avant.mode .. "; sleep 0.4; " .. OSD .. "\"Concentration coupée\" moon'")
    end
end

-- Le raccourci (Super+Ctrl+F) est déclaré dans keybindings.lua.
return basculer
