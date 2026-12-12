-- fond-flou.lua — « Fond flou » (Alt+B, ou menu uosc) : les bandes noires autour de la vidéo sont remplies par une version
-- floue et assombrie de l'image elle-même (vidéo verticale, 4:3, fenêtre étroite…). Aucun effet, et aucun coût, quand il
-- n'y a pas de bandes (image et fenêtre de même proportion à 3 % près) : le filtre n'est alors pas inséré.
-- COÛT : le filtre travaille en logiciel : à l'activation le décodeur matériel passe en mode « copie » (hwdec=auto-copy-safe,
-- les images reviennent en mémoire ; l'ancien réglage est rétabli à la désactivation) et la mise à l'échelle est faite par
-- swscale à la taille de la fenêtre, à la place de celle, de haute qualité, de mpv : à réserver aux cas où les bandes dérangent. Désactivé au
-- démarrage ; la bascule vaut pour la session. Agit sur les VIDÉOS (pas sur l'audio ni sur les images fixes).
package.path = mp.command_native({"expand-path", "~~/script-modules/?.lua;"}) .. package.path
local mp = require "mp"
local ile = require "ile"
local options = require "mp.options"

-- script-opts : fond-flou-max_width=1920 (largeur maximale de l'image composée ; 1280 coûte environ deux fois moins de CPU,
-- au prix d'une image un peu moins nette : mpv la ré-agrandit ensuite à la fenêtre).
local opts = { max_width = 1920 }
options.read_options(opts, "fond-flou")

local LABEL = "@fondflou"
local wanted, inserted = false, false
local saved_hwdec            -- réglage hwdec d'origine, rétabli à la désactivation
local last_w, last_h = 0, 0
local timer

local function even(n) return math.max(2, math.floor(n / 2 + 0.5) * 2) end
local function is_video()
    local t = mp.get_property_native("current-tracks/video")
    return t ~= nil and not t.albumart and not t.image
end

local function remove()
    if inserted then mp.commandv("vf", "remove", LABEL); inserted = false end
end

local function graph(cw, ch)
    local sw, sh = even(cw / 12), even(ch / 12)
    -- Fond : on recadre D'ABORD à la proportion de la fenêtre (sur l'image d'origine), puis on réduit, floute et assombrit à
    -- petite taille, et on ne remonte à la taille de la fenêtre qu'à la fin (agrandir d'abord coûtait 10 fois plus).
    return string.format(
        "split=2[a][b];" ..
        "[a]crop=w='min(iw,ih*%d/%d)':h='min(ih,iw*%d/%d)',scale=%d:%d:flags=fast_bilinear,boxblur=2:2,eq=brightness=-0.16:saturation=1.15,scale=%d:%d:flags=bilinear[bg];" ..
        "[b]scale=%d:%d:force_original_aspect_ratio=decrease:force_divisible_by=2:flags=bicubic[fg];" ..
        "[bg][fg]overlay=(W-w)/2:(H-h)/2,format=yuv420p",
        cw, ch, ch, cw, sw, sh, cw, ch, cw, ch)
end

-- Décodage matériel « direct » (vaapi…) : ses images ne peuvent pas entrer dans un filtre logiciel.
local function needs_copy()
    local cur = mp.get_property("hwdec-current", "")
    return cur ~= "" and cur ~= "no" and not cur:find("%-copy$")
end

local function restore_hwdec()
    if saved_hwdec then mp.set_property("hwdec", saved_hwdec); saved_hwdec = nil end
end

local function refresh()
    if not wanted or not is_video() then remove(); return end
    if needs_copy() then
        if not saved_hwdec then saved_hwdec = mp.get_property("hwdec") end
        mp.set_property("hwdec", "auto-copy-safe")   -- le filtre sera posé quand hwdec-current aura changé (voir plus bas)
        return
    end
    local W, H = mp.get_osd_size()
    local vw, vh = mp.get_property_number("video-params/dw"), mp.get_property_number("video-params/dh")
    if not W or W <= 0 or not vw or not vh or vh <= 0 then return end
    -- Pas de bandes (proportions égales à 3 % près) : inutile de filtrer.
    if math.abs((vw / vh) / (W / H) - 1) < 0.03 then remove(); return end
    -- Déjà posé pour cette taille de fenêtre (à 5 % près) : on ne reconstruit pas.
    if inserted and math.abs(W - last_w) < 0.05 * last_w and math.abs(H - last_h) < 0.05 * last_h then return end
    local cw = even(math.min(W, opts.max_width))
    local ch = even(H * cw / W)
    remove()
    mp.commandv("vf", "append", LABEL .. ":lavfi=[" .. graph(cw, ch) .. "]")
    inserted, last_w, last_h = true, W, H
end

local function schedule()
    if timer then timer:kill() end
    timer = mp.add_timeout(0.5, refresh)   -- attend la fin d'un redimensionnement
end

local function toggle()
    wanted = not wanted
    if wanted then refresh() else remove(); restore_hwdec() end
    ile.say(wanted and "Fond flou : activé" or "Fond flou : désactivé", "video")
end

mp.add_key_binding(nil, "fond-flou-toggle", toggle)
mp.observe_property("osd-dimensions", "native", function() if wanted then schedule() end end)
mp.observe_property("hwdec-current", "string", function() if wanted then schedule() end end)
mp.register_event("file-loaded", function() if wanted then schedule() end end)
mp.register_event("shutdown", function() if timer then timer:kill() end end)
