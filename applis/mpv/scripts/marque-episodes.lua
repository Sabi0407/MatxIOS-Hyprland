-- marque-episodes.lua — repère où on en est dans ses séries.
--
-- À la fermeture d'une vidéo (Mod+X, q, fin du fichier) :
--   • fichier marqué dans Thunar (emblème gvfs) :
--       ✓ emblem-checked  vu (≥ 90 % ou lu jusqu'au bout)
--       ⏸ emblem-pause    en cours (la position est gardée par mpv :
--                          save-position-on-quit, la vidéo reprend là où on
--                          s'est arrêté à la prochaine ouverture)
--   • dernière vidéo regardée publiée dans ~/.local/state/mpv-reprise.json,
--     pour la commande `reprendre` (relance l'épisode en cours, ou le
--     suivant du dossier s'il était fini).
-- Ignoré : fichiers distants, fonds d'écran (~/Images), vidéos < 5 min.
--
-- Les marques passent par ~/.config/Scripts/system/outils/video-marks.py, qui les
-- garde aussi dans une base liée au CONTENU du fichier : elles survivent à un
-- renommage ou un déplacement (rangement auto, synchro, copie sur un disque),
-- et un épisode déjà vu reste vu si on le relance sans aller au bout.
--
-- La reprise de position (save-position-on-quit, mpv.conf) n'est gardée que
-- quand elle a du sens : vidéo longue PAS encore vue. Clip court ou épisode
-- vu (≥ 90 %, ex. fermé pendant le générique) → pas de reprise, et l'ancienne
-- position est effacée : la prochaine ouverture repart du début.

local utils = require "mp.utils"

local HOME = os.getenv("HOME") or ""
local STATE = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/mpv-reprise.json"
local MIN_DURATION = 300
local WATCHED = 90

local cur = nil      -- { path, title, duration }
local last_pct, last_pos = 0, 0

local function eligible(path, duration)
    if not path or path:match("^%a+://") then return false end
    if path:find(HOME .. "/Images/", 1, true) then return false end
    return (duration or 0) >= MIN_DURATION
end

-- Synchrone : à la fermeture (Mod+X), une commande lancée en tâche de fond
-- pourrait être coupée avant d'avoir marqué le fichier (quelques ms).
local MARKS = HOME .. "/.config/Scripts/system/outils/video-marks.py"
local function emblem(path, watched)
    local r = mp.command_native({
        name = "subprocess", playback_only = false, capture_stdout = true, capture_stderr = true,
        args = { "python3", MARKS, "mark", path, watched and "vu" or "encours" },
    })
    if not r or r.status ~= 0 then
        -- Secours : marque gvfs simple (sans la base).
        mp.command_native({
            name = "subprocess", playback_only = false, capture_stdout = true,
            args = { "gio", "set", "-t", "stringv", path, "metadata::emblems",
                     watched and "emblem-checked" or "emblem-pause" },
        })
    end
end

local function publish(watched)
    local f = io.open(STATE, "w")
    if not f then return end
    f:write(utils.format_json({
        path = cur.path, title = cur.title, dir = utils.split_path(cur.path),
        pos = math.floor(last_pos), duration = math.floor(cur.duration),
        percent = math.floor(last_pct), watched = watched, ts = os.time(),
    }))
    f:close()
end

-- Marque choisie à la main (menu uosc) : la marque automatique de fin de
-- lecture ne doit pas l'écraser pour ce fichier.
local manual = false

local function finish(eof)
    if not cur or manual then cur = nil; manual = false; return end
    local watched = eof or last_pct >= WATCHED
    if watched then mp.commandv("delete-watch-later-config", cur.path) end
    if watched or last_pos >= 30 then
        emblem(cur.path, watched)
        publish(watched)
    end
    cur = nil
end

mp.register_event("file-loaded", function()
    local path = mp.get_property("path")
    local wd = mp.get_property("working-directory")
    if path and not path:match("^/") and not path:match("^%a+://") then
        path = utils.join_path(wd, path)
    end
    local duration = mp.get_property_number("duration", 0)
    last_pct, last_pos = 0, 0
    if eligible(path, duration) then
        cur = { path = path, title = mp.get_property("media-title", ""), duration = duration }
        mp.set_property("save-position-on-quit", "yes")
    else
        cur = nil
        mp.set_property("save-position-on-quit", "no")
    end
end)

mp.observe_property("percent-pos", "number", function(_, v)
    if not v then return end
    last_pct = v
    -- Épisode quasiment fini : fermer maintenant ne doit pas « reprendre »
    -- au générique la prochaine fois.
    if cur and v >= WATCHED then mp.set_property("save-position-on-quit", "no") end
end)
mp.observe_property("time-pos", "number", function(_, v) if v then last_pos = v end end)

mp.register_event("end-file", function(ev)
    finish(ev.reason == "eof")
end)

-- Menu uosc (clic droit → Marque vidéo) : script-message marque vu|encours|aucune
local LABEL = { vu = "✓ Marquée comme vue", encours = "⏸ Marquée en cours", aucune = "Marque retirée" }
mp.register_script_message("marque", function(status)
    local path = mp.get_property("path")
    if not path or path:match("^%a+://") or not LABEL[status] then return end
    if not path:match("^/") then path = utils.join_path(mp.get_property("working-directory"), path) end
    local r = mp.command_native({
        name = "subprocess", playback_only = false, capture_stdout = true, capture_stderr = true,
        args = { "python3", MARKS, "mark", path, status, "--force" },
    })
    if r and r.status == 0 then
        manual = true
        if status == "vu" then mp.commandv("delete-watch-later-config", path) end
        mp.osd_message(LABEL[status], 1.6)
    else
        mp.osd_message("Marque impossible", 2)
    end
end)
