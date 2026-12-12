-- casque.lua — son « spatial » au casque : filtre bs2b (crossfeed façon
-- enceintes) appliqué automatiquement quand le casque filaire est branché
-- (état écrit par casque-watch.py). Alt+H : activer / couper à la main.
local utils = require "mp.utils"
local STATE = (os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")) .. "/dynamique-island/casque.json"
local LABEL = "@casque"
local manual = nil   -- nil = automatique, true/false = forcé par Alt+H
local active = nil   -- état appliqué (évite de recréer le filtre : coupure)

local function plugged()
    local f = io.open(STATE, "r")
    if not f then return false end
    local s = f:read("*a"); f:close()
    local o = utils.parse_json(s or "")
    return o and o.plugged == true
end

local function apply()
    local want = manual
    if want == nil then want = plugged() end
    if want ~= active then
        if active then mp.commandv("af", "remove", LABEL) end
        if want then
            mp.commandv("af", "add", LABEL .. ":lavfi=[bs2b=profile=cmoy]")
        end
        active = want
    end
    return want
end

mp.register_event("file-loaded", function() active = nil; apply() end)
mp.add_periodic_timer(5, function() if manual == nil then apply() end end)
mp.add_key_binding("Alt+h", "casque-toggle", function()
    local cur = manual; if cur == nil then cur = plugged() end
    manual = not cur
    mp.osd_message(apply() and "Son spatial casque : activé" or "Son spatial casque : coupé")
end)
