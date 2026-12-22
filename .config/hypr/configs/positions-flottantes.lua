-- MÉMOIRE DE POSITION ET DE TAILLE DES PETITES FENÊTRES FLOTTANTES
-- À la fermeture d'un utilitaire flottant (volume, Bluetooth, éditeur réseau…), sa place et sa taille sont mémorisées ;
-- à la réouverture il revient exactement là (par-dessus la taille et le centrage des règles de windowrules.lua).
-- Thunar, les applis des scratchpads et les cartes de l'île n'en font pas partie : des scripts (thunar-ici.sh,
-- scratchpad-comms.sh) les placent déjà. Une position hors de tout écran (écran débranché depuis) est ignorée.
-- Fichier : ~/.local/state/hypr-positions-flottantes.tsv (classe, x, y, largeur, hauteur).

local FICHIER = (os.getenv("HOME") or "") .. "/.local/state/hypr-positions-flottantes.tsv"
local CLASSES = {
    ["pavucontrol"] = true, ["org.pulseaudio.pavucontrol"] = true,
    ["blueman-manager"] = true, ["org.blueman.manager"] = true,
    ["nm-connection-editor"] = true, ["kvantummanager"] = true,
    ["protonvpn-app"] = true, ["proton.vpn.app.gtk"] = true,
    ["xarchiver"] = true,
}

local function cle(w) return ((w and w.class) or ""):lower() end

local function lire()
    local t = {}
    local f = io.open(FICHIER, "r")
    if not f then return t end
    for ligne in f:lines() do
        local c, x, y, l, h = ligne:match("^(.-)\t(-?%d+)\t(-?%d+)\t(%d+)\t(%d+)$")
        if c then t[c] = { tonumber(x), tonumber(y), tonumber(l), tonumber(h) } end
    end
    f:close()
    return t
end

local function ecrire(t)
    local tmp = FICHIER .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return end
    for c, v in pairs(t) do f:write(string.format("%s\t%d\t%d\t%d\t%d\n", c, v[1], v[2], v[3], v[4])) end
    f:close()
    os.rename(tmp, FICHIER)
end

hl.on("window.close", function(w)
    local c = cle(w)
    if not CLASSES[c] or not w.floating or not w.at or not w.size then return end
    local t = lire()
    t[c] = { math.floor(w.at.x), math.floor(w.at.y), math.floor(w.size.x), math.floor(w.size.y) }
    ecrire(t)
end)

hl.on("window.open", function(w)
    local c = cle(w)
    if not CLASSES[c] then return end
    local adresse = w.address
    hl.timer(function()
        local v = lire()[c]
        if not v then return end
        -- le centre de la fenêtre doit tomber sur un écran existant
        if not hl.get_monitor_at(v[1] + math.floor(v[3] / 2), v[2] + math.floor(v[4] / 2)) then return end
        local sel = "address:" .. adresse
        hl.dispatch(hl.dsp.window.resize({ x = v[3], y = v[4], exact = true, window = sel }))
        hl.dispatch(hl.dsp.window.move({ x = v[1], y = v[2], window = sel }))
    end, { timeout = 150, type = "oneshot" })
end)
