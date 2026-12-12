-- ile.lua — pont entre mpv et l'île (module partagé : require "ile").
--   ile.say(texte, icône)  affiche un message dans l'OSD de l'île (ipc osdMsg) ; si l'île ne répond pas, OSD de mpv.
--                          `--script-opts=ile-mon=NOM` force l'écran (sinon : celui qui a le focus).
--   ile.palette()          palette matugen de l'île (~/.cache/dynamique-island/colors.json) ; table vide si illisible.
--   ile.ass(hex, défaut)   « #rrggbb » → « BBGGRR » pour les balises ASS.
local mp = require "mp"
local utils = require "mp.utils"

local M = {}
local HOME = os.getenv("HOME") or ""
local ISLAND = HOME .. "/.config/quickshell/dynamique-island"

function M.say(text, icon)
    mp.command_native_async({
        name = "subprocess", playback_only = false, capture_stdout = true, capture_stderr = true,
        args = { "qs", "-p", ISLAND, "ipc", "call", "dynamique-island", "osdMsg",
                 mp.get_opt("ile-mon") or "", icon or "", text },
    }, function(ok, res)
        if not ok or not res or res.status ~= 0 then mp.osd_message(text, 1.6) end
    end)
end

local function read(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local d = f:read("*a")
    f:close()
    return d
end

function M.palette()
    local d = read(HOME .. "/.cache/dynamique-island/colors.json")
    return (d and utils.parse_json(d)) or {}
end

function M.ass(hex, default)
    local r, g, b = (hex or ""):match("^#(%x%x)(%x%x)(%x%x)$")
    if not r then return default or "FFFFFF" end
    return (b .. g .. r):upper()
end

return M
