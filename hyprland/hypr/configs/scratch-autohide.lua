-- MASQUAGE AUTOMATIQUE DES SCRATCHPADS (Lua natif, 24/12/2026)
-- Un scratchpad affiché (Signal, Telegram, Spotify, terminal, Proton Pass, LocalSend, qBittorrent) se masque dès que le focus
-- le quitte : clic sur une autre fenêtre, changement de bureau ou d'écran. Exceptions : le focus reste dans le même scratchpad
-- (boîte de dialogue de l'appli), et la seconde qui suit son affichage (le temps que le focus s'y pose). Jellysync
-- (special:jellyfin), ZapFast et VeraCrypt ne sont pas concernés.
-- Avant : l'île lançait `python3 window-events-helper.py autohide` 250 ms après CHAQUE changement de focus (avec le focus qui
-- suit la souris, à chaque passage sur une fenêtre). Même logique que check() de scratchpad-autohide.py, sans aucun processus.
-- La fermeture des scratchpads oubliés (Réglages › Scratchpad) reste dans window-events-helper.py (une fois par minute).

local GERES = { signal = true, telegram = true, spotify = true, terminal = true,
                protonpass = true, localsend = true, qbittorrent = true }
local ATTENTE_MS, REPIT_MS = 250, 1000   -- le focus se pose ; répit après l'affichage d'un scratchpad

local etat, generation = {}, {}   -- nom → "recent" (répit en cours) | "pose" ; numéro d'affichage, pour les minuteries
local jeton = 0

local function verifier()
    local vus = {}
    for _, m in ipairs(hl.get_monitors()) do
        local sp = m.active_special_workspace
        local nom = sp and sp.name and sp.name:match("^special:(.+)$")
        if nom and GERES[nom] then vus[nom] = true end
    end
    for nom in pairs(etat) do
        if not vus[nom] then etat[nom] = nil end
    end
    if next(vus) == nil then return end

    local w = hl.get_active_window()
    local ws_actif = (w and w.workspace and w.workspace.name) or ""
    for nom in pairs(vus) do
        if etat[nom] == nil then
            -- Vient d'apparaître : répit d'une seconde avant de pouvoir le masquer.
            generation[nom] = (generation[nom] or 0) + 1
            local g = generation[nom]
            etat[nom] = "recent"
            hl.timer(function()
                if generation[nom] == g and etat[nom] == "recent" then etat[nom] = "pose" end
            end, { timeout = REPIT_MS, type = "oneshot" })
        end
        if etat[nom] == "pose" and ws_actif ~= "special:" .. nom then
            hl.dispatch(hl.dsp.workspace.toggle_special(nom))
        end
    end
end

-- Les rafales d'événements (focus, bureau, écran) sont regroupées : une seule vérification, 250 ms après le dernier.
local function planifier()
    jeton = jeton + 1
    local mien = jeton
    hl.timer(function()
        if mien == jeton then pcall(verifier) end
    end, { timeout = ATTENTE_MS, type = "oneshot" })
end

for _, ev in ipairs({ "window.active", "monitor.focused", "workspace.active", "workspace.special_active" }) do
    hl.on(ev, planifier)
end
