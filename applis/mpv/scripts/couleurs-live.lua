-- Recolore mpv en direct quand la palette de l'île change (fond d'écran).
-- generate-mpv-colors.sh réécrit script-opts/uosc.conf (ligne color=) et
-- mpv-pywal.conf (OSD, sous-titres) à chaque changement de fond, mais un mpv
-- déjà ouvert ne relit jamais ces fichiers. On les surveille donc (une lecture
-- toutes les 2 s) et on pousse les nouvelles valeurs :
--   - uosc : option « color » via la propriété script-opts (uosc la recalcule) ;
--   - OSD / sous-titres : propriétés mpv directes.
-- Au démarrage mpv vient de lire ces fichiers : on mémorise seulement l'état.

local uosc_conf = mp.command_native({ "expand-path", "~~/script-opts/uosc.conf" })
local pywal_conf = mp.command_native({ "expand-path", "~~/mpv-pywal.conf" })

local function read(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local t = f:read("*a")
    f:close()
    return t
end

local last_uosc, last_pywal

local function apply_uosc(text)
    local color = text and text:match("\ncolor=([^\n]*)")
    if not color or color == "" then return end
    if last_uosc == nil then last_uosc = color; return end
    if color == last_uosc then return end
    last_uosc = color
    local so = mp.get_property_native("script-opts") or {}
    so["uosc-color"] = color
    mp.set_property_native("script-opts", so)
end

local function apply_pywal(text)
    if not text or text == "" then return end
    if last_pywal == nil then last_pywal = text; return end
    if text == last_pywal then return end
    last_pywal = text
    for key, value in text:gmatch("\n([%w%-]+)='([^'\n]*)'") do
        mp.set_property(key, value)
    end
end

local function tick()
    apply_uosc(read(uosc_conf))
    apply_pywal(read(pywal_conf))
end

tick()
mp.add_periodic_timer(2, tick)
