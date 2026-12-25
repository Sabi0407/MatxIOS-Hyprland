-- MODES À TOUCHES (submaps) : redimensionner, volume et luminosité, marques de fenêtres, lanceur d'applis par lettre.
-- Chaque mode s'ouvre avec un raccourci, affiche son aide dans l'île, et se referme tout seul après quelques
-- secondes sans touche (ou avec Échap). Les touches non liées passent à l'appli comme d'habitude.

-- Aide affichée dans l'île (OSD) par osd-aide.sh ; île arrêtée : notification classique.
local function dire(texte)
    hl.exec_cmd("~/.config/Scripts/hypr/osd-aide.sh '" .. texte:gsub("'", "'\\''") .. "'")
end

local function sortir()
    hl.dispatch(hl.dsp.submap("reset"))
end

-- Sortie automatique après `ms` sans touche : chaque action rappelle armer(), seule la dernière minuterie agit.
local jetons = {}
local function armer(nom, ms)
    jetons[nom] = (jetons[nom] or 0) + 1
    local mien = jetons[nom]
    hl.timer(function()
        if jetons[nom] == mien and hl.get_current_submap() == nom then sortir() end
    end, { timeout = ms, type = "oneshot" })
end

-- Entrée dans un mode : aide + sortie automatique après 5 s d'attente.
local function entrer(nom, aide)
    hl.dispatch(hl.dsp.submap(nom))
    dire(aide)
    armer(nom, 5000)
end

-- ─── 1. Redimensionner au clavier (Super+R) ──────────────────────────────────────────────────────
-- Les flèches redimensionnent la fenêtre active (répétition possible), Maj+flèches = pas fin, Échap ou Entrée terminent.
-- Se referme seul après 6 s sans touche. Pas d'aide affichée dans l'île (retirée à la demande le 22/12/2026).
local function ouvrir_redimension()
    hl.dispatch(hl.dsp.submap("redimension"))
    armer("redimension", 6000)
end
hl.define_submap("redimension", function()
    local pas, fin = 40, 10
    -- 4e valeur : description, affichée par la carte des raccourcis (index-raccourcis.lua).
    for _, d in ipairs({
        { "left",  -1, 0, "Plus étroite" }, { "right", 1, 0, "Plus large" },
        { "up", 0, -1, "Moins haute" },     { "down", 0, 1, "Plus haute" },
    }) do
        hl.bind(d[1], function()
            hl.dispatch(hl.dsp.window.resize({ x = d[2] * pas, y = d[3] * pas, relative = true }))
            armer("redimension", 6000)
        end, { repeating = true, description = d[4] })
        hl.bind("SHIFT + " .. d[1], function()
            hl.dispatch(hl.dsp.window.resize({ x = d[2] * fin, y = d[3] * fin, relative = true }))
            armer("redimension", 6000)
        end, { repeating = true, description = d[4] .. " (pas fin)" })
    end
    hl.bind("Escape", sortir, { description = "Terminer" })
    hl.bind("Return", sortir, { description = "Terminer" })
end)

-- ─── 2. Volume et luminosité au clavier (Super+Ctrl+V) ───────────────────────────────────────────
-- Haut / bas : volume ; gauche / droite : luminosité ; M : muet. Échap ou Entrée terminent ; fermeture seule après 4 s.
-- Mêmes commandes que les touches multimédia (l'île affiche son OSD habituel de volume ou de luminosité).
local function ouvrir_reglages_son()
    hl.dispatch(hl.dsp.submap("reglages-son"))
    dire("Volume ↑ ↓  ·  luminosité ← →  ·  M = muet  ·  Échap = terminer")
    armer("reglages-son", 4000)
end
hl.define_submap("reglages-son", function()
    local function agir(cmd)
        return function()
            hl.exec_cmd(cmd)
            armer("reglages-son", 4000)
        end
    end
    local LUM = "~/.config/Scripts/system/alimentation/luminosite-ecran.sh "
    hl.bind("up",    agir("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { repeating = true, description = "Volume +" })
    hl.bind("down",  agir("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),         { repeating = true, description = "Volume −" })
    hl.bind("right", agir(LUM .. "up"),   { repeating = true, description = "Luminosité +" })
    hl.bind("left",  agir(LUM .. "down"), { repeating = true, description = "Luminosité −" })
    hl.bind("m",     agir("~/.config/Scripts/system/appareils/toggle_output_mute.sh"), { description = "Couper ou remettre le son" })
    hl.bind("Escape", sortir, { description = "Terminer" })
    hl.bind("Return", sortir, { description = "Terminer" })
end)

-- ─── 3. Marques de fenêtres (comme les marks de vim) ─────────────────────────────────────────────
-- Super+Maj+A puis une lettre : mémorise la fenêtre active sous cette lettre.
-- Super+A     puis une lettre : revient à cette fenêtre (son bureau et son écran compris).
local marques = {}
local lettres = {}
for c = string.byte("a"), string.byte("z") do lettres[#lettres + 1] = string.char(c) end

local function fenetre_de(adresse)
    for _, w in ipairs(hl.get_windows({ mapped = true })) do
        if w.address == adresse then return w end
    end
    return nil
end

local function ouvrir_marque_poser()
    if not hl.get_active_window() then return dire("Aucune fenêtre active à mémoriser") end
    entrer("marque-poser", "Marque  ·  tape une lettre pour mémoriser cette fenêtre")
end
local function ouvrir_marque_aller()
    entrer("marque-aller", "Aller à la marque  ·  tape sa lettre")
end

hl.define_submap("marque-poser", function()
    for _, l in ipairs(lettres) do
        hl.bind(l, function()
            local w = hl.get_active_window()
            sortir()
            if not w then return end
            marques[l] = w.address
            dire(string.format("Marque « %s »  ·  %s", l, (w.class ~= "" and w.class or w.title)))
        end, { description = "Mémoriser la fenêtre sous cette lettre" })
    end
    hl.bind("Escape", sortir, { description = "Terminer" })
end)

hl.define_submap("marque-aller", function()
    for _, l in ipairs(lettres) do
        hl.bind(l, function()
            sortir()
            local adresse = marques[l]
            if not adresse then return dire("Marque « " .. l .. " »  ·  vide") end
            if not fenetre_de(adresse) then
                marques[l] = nil
                return dire("Marque « " .. l .. " »  ·  la fenêtre n'existe plus")
            end
            hl.dispatch(hl.dsp.focus({ window = "address:" .. adresse }))
        end, { description = "Aller à la fenêtre de cette lettre" })
    end
    hl.bind("Escape", sortir, { description = "Terminer" })
end)

-- ─── 4. Lanceur par lettre (Super+Maj+Entrée) ────────────────────────────────────────────────────
-- Une lettre lance l'appli, ou ramène sa fenêtre si elle est déjà ouverte (lancer-ou-focus.sh).
local LOF = "~/.config/Scripts/hypr/lancer-ou-focus.sh "
local applis = {
    { "f", "Firefox",     LOF .. "'^firefox$' firefox" },
    { "b", "Brave",       LOF .. "'^(brave-origin|brave-browser|brave)$' brave-origin" },
    { "t", "Thunar",      "~/.config/Scripts/hypr/thunar-ici.sh" },
    { "c", "VSCodium",    LOF .. "'^(codium|vscodium)$' codium" },
    { "k", "Terminal",    "kitty" },
    { "o", "Obsidian",    LOF .. "'^(obsidian|md\\.obsidian\\.Obsidian)$' obsidian" },
    { "d", "Vesktop",     LOF .. "'^vesktop$' vesktop" },
    { "z", "Zathura",     "zathura" },
    { "s", "Spotify",     "~/.config/Scripts/hypr/scratchpad-comms.sh toggle spotify" },
    { "g", "Signal",      "~/.config/Scripts/hypr/scratchpad-comms.sh toggle signal" },
}
local aide_lanceur = {}
for _, a in ipairs(applis) do aide_lanceur[#aide_lanceur + 1] = a[1]:upper() .. " " .. a[2] end

local function ouvrir_lanceur()
    entrer("lanceur", table.concat(aide_lanceur, "  ·  "))
end
hl.define_submap("lanceur", function()
    for _, a in ipairs(applis) do
        hl.bind(a[1], function()
            sortir()
            hl.exec_cmd(a[3])
        end, { description = a[2] })
    end
    hl.bind("Escape", sortir, { description = "Terminer" })
end)

-- Les raccourcis qui ouvrent ces modes sont déclarés dans keybindings.lua (la carte des raccourcis de l'île lit ce fichier).
return {
    redimension  = ouvrir_redimension,
    reglages_son = ouvrir_reglages_son,
    marque_poser = ouvrir_marque_poser,
    marque_aller = ouvrir_marque_aller,
    lanceur      = ouvrir_lanceur,
}
