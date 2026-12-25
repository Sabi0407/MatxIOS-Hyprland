-- GESTION DYNAMIQUE DES MONITEURS (écrit à la main ; les fichiers générés sont dans configs/runtime/)
-- Hotplug HDMI + toggle étendu ↔ externe seul

local EXTERNAL = "HDMI-A-1"
local LAPTOP   = "eDP-1"

-- L'écran externe est-il branché ? On interroge toujours l'état réel (liste COMPLÈTE, écrans éteints compris) : un écran
-- éteint par une bascule (portable seul) reste branché, et un état mémorisé dérivait dès qu'un autre chemin (île, Réglages,
-- capot) changeait le mode.
local function externe_branche()
    for _, m in ipairs(hl.get_monitors({ all = true })) do
        if m.name == EXTERNAL then return true end
    end
    return false
end

-- ─── Règles d'écran ──────────────────────────────────────────────────────────
-- NB: hyprctl keyword/dispatch sont cassés en config Lua (l'argument est
-- réévalué comme du Lua). On utilise l'API hl native (hl.monitor / hl.dispatch).
--
-- PIÈGE (Hyprland 0.57) : `mirror` et `disabled` sont COLLANTS d'un hl.monitor à l'autre sur la même sortie. Une règle qui
-- ne les mentionne pas ne rallume pas un écran éteint et ne lève pas un miroir : toute règle ci-dessous est COMPLÈTE.
-- Même format et mêmes fichiers que Scripts/hypr/capot-wallpaper-common.sh (hypr_monitor_apply), pour que les deux chemins
-- (raccourcis Lua d'ici, script du capot / île) restent cohérents.
local RUNTIME  = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local MARQUEUR = RUNTIME .. "/hypr-externe-seul"       -- « externe seul » actif (relu par hyprland.lua à chaque rechargement)
local ETAT     = RUNTIME .. "/hypr-monitors-state.lua" -- règles de la session, rejouées par hyprland.lua
local MODE     = RUNTIME .. "/hypr-mode-ecrans"        -- mode choisi (lu par gestion-hotplug-ecrans.sh)

-- Remplace la ligne de la sortie dans le fichier d'état (écriture atomique).
local function memoriser_regle(output, ligne)
    local gardees, motif = {}, 'output = "' .. output .. '"'
    local f = io.open(ETAT, "r")
    if f then
        for l in f:lines() do
            if not l:find(motif, 1, true) then gardees[#gardees + 1] = l end
        end
        f:close()
    end
    gardees[#gardees + 1] = ligne
    local tmp = ETAT .. ".lua"
    local w = io.open(tmp, "w")
    if not w then return end
    w:write(table.concat(gardees, "\n"), "\n")
    w:close()
    os.rename(tmp, ETAT)
end

-- Règle complète : écran allumé à `position`, sans miroir.
local function allumer(output, position)
    hl.monitor({ output = output, mode = "highres", position = position, scale = 1, mirror = "", disabled = false })
    memoriser_regle(output, string.format(
        'hl.monitor({ output = "%s", mode = "highres", position = "%s", scale = 1, mirror = "", disabled = false })',
        output, position))
end

-- Mode choisi, lié à l'identifiant Hyprland de l'écran (même format que hypr_mode_voulu_ecrire).
local function retenir_mode(mode)
    local id
    for _, m in ipairs(hl.get_monitors({ all = true })) do
        if m.name == EXTERNAL then id = m.id end
    end
    if id == nil then os.remove(MODE) return end
    local w = io.open(MODE, "w")
    if w then
        w:write(string.format("%s %s %s %d\n", mode, EXTERNAL, tostring(id), os.time()))
        w:close()
    end
end

-- ─── Fonctions de mode ───────────────────────────────────────────────────────

local function mode_etendu()
    os.remove(MARQUEUR)
    retenir_mode("etendu")
    -- L'externe d'abord (loin du portable), puis le portable : jamais de chevauchement, même depuis « externe seul ».
    allumer(EXTERNAL, "1920x140")
    allumer(LAPTOP,   "0x140")
    -- Réassigner workspaces : 1-5 → eDP-1, 6-10 → HDMI-A-1 (cf. workspaces.lua)
    for i = 1, 5  do hl.dispatch(hl.dsp.workspace.move({ workspace = i, monitor = LAPTOP }))   end
    for i = 6, 10 do hl.dispatch(hl.dsp.workspace.move({ workspace = i, monitor = EXTERNAL })) end
    hl.notification.create({ text = "Mode étendu", timeout = 2000, icon = 0 })
end

local function mode_externe_seul()
    local m = io.open(MARQUEUR, "w"); if m then m:close() end
    retenir_mode("externe-seul")
    -- L'externe est allumé et placé AVANT d'éteindre le portable. « Portable éteint » n'est jamais mémorisé dans l'état
    -- (un rechargement sans écran externe laisserait un écran noir) : le marqueur ci-dessus s'en charge, avec sa garde.
    allumer(EXTERNAL, "1920x140")
    hl.monitor({ output = LAPTOP, disabled = true })
    allumer(EXTERNAL, "0x0")
    for i = 1, 10 do hl.dispatch(hl.dsp.workspace.move({ workspace = i, monitor = EXTERNAL })) end
    hl.notification.create({ text = "Écran externe seul", timeout = 2000, icon = 0 })
end

-- ─── Hotplug automatique ─────────────────────────────────────────────────────
-- NB : les changements de mode sont gérés par gestion-hotplug-ecrans.sh (événements relayés par l'île).

-- ─── Actions exposées aux raccourcis (déclarés dans keybindings.lua, une seule table de raccourcis) ──────

local function sans_externe()
    hl.notification.create({ text = "Aucun écran externe connecté", timeout = 2000, icon = 1 })
end

local M = {}

-- Force le mode étendu (laptop à gauche, MSI à droite). Appel direct de l'API Lua : aucun process lancé,
-- contrairement au chemin gestion-capot-ecrans.sh. Ne touche donc pas à l'audio.
function M.etendu()
    if not externe_branche() then return sans_externe() end
    mode_etendu()
end

-- Bascule étendu ↔ externe seul, d'après l'état RÉEL du portable (et non une variable locale qui dérivait dès qu'un autre
-- chemin — l'île, les Réglages, le capot — changeait le mode).
function M.basculer()
    if not externe_branche() then return sans_externe() end
    local portable = hl.get_monitor(LAPTOP)
    if portable ~= nil and portable.enabled ~= false then mode_externe_seul() else mode_etendu() end
end

return M
