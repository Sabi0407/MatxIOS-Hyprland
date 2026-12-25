-- PERMISSIONS HYPRLAND (24/12/2026, ecosystem.enforce_permissions)
-- Capture d'écran directe (sans passer par le portail) : seulement grim, Quickshell (l'île, la capture, le verrou), hyprpicker,
-- hyprlock, gpu-screen-recorder et le portail lui-même ; tout autre programme doit être accepté à l'écran (sinon écran noir
-- « permission refusée »). Position du curseur : Quickshell autorisé, les autres demandent. Capture de toutes les entrées
-- (clavier, souris) : demandée à chaque fois. Plugins Hyprland : refusés (aucun n'est utilisé ; `hyprctl plugin load` bloqué).
-- Nouveau clavier : ceux du portable, de la souris et du clavier Trust (25/12/2026 : il était redemandé à chaque branchement), la YubiKey et les boutons média Bluetooth passent ; tout AUTRE
-- clavier (clé USB qui se fait passer pour un clavier, type « Rubber Ducky ») doit être accepté à l'écran avant de pouvoir taper.
--
-- PIÈGE : Hyprland ne lit les règles hl.permission qu'au DÉMARRAGE (sécurité ; ignorées sans erreur aux rechargements), mais
-- relit l'interrupteur enforce_permissions à chaque rechargement. Allumé sans ses règles, il ferait demander l'autorisation à
-- toute capture, l'île comprise. Il ne s'allume donc que dans une session dont le démarrage a lu ce fichier : au démarrage,
-- l'événement hyprland.start pose un marqueur dans le dossier de l'instance et l'allume ; les rechargements suivants voient le
-- marqueur. Une session démarrée avant ce fichier reste sans contrôle jusqu'à la prochaine ouverture de session.
-- Vérifier : hyprctl getoption ecosystem:enforce_permissions → 1. Les motifs doivent couvrir TOUT le chemin ou le nom.
-- Chargé avant autostart.lua : son hyprland.start passe avant le lancement des applis.

local REGLES = {
    -- capture d'écran
    { "/usr/bin/grim",                        "screencopy", "allow" },
    { "/usr/bin/quickshell",                  "screencopy", "allow" },
    { "/usr/bin/hyprpicker",                  "screencopy", "allow" },
    { "/usr/bin/hyprlock",                    "screencopy", "allow" },
    { "/usr/bin/gpu-screen-recorder",         "screencopy", "allow" },
    { "/usr/lib/xdg-desktop-portal-hyprland", "screencopy", "allow" },
    -- position du curseur
    { "/usr/bin/quickshell",                  "cursorpos",  "allow" },
    -- plugins
    { ".*",                                   "plugin",     "deny"  },
    -- claviers (nom du périphérique, voir hyprctl devices ; le dernier motif attrape tous les autres)
    { "at-translated-set-2-keyboard",         "keyboard",   "allow" },
    { "asus-wmi-hotkeys",                     "keyboard",   "allow" },
    { "video-bus",                            "keyboard",   "allow" },
    { "power-button.*",                       "keyboard",   "allow" },
    { "trust-mouse.*",                        "keyboard",   "allow" },
    { "sigmachip-trust-keyboard.*",           "keyboard",   "allow" },
    { ".*yubi.*",                             "keyboard",   "allow" },
    { ".*avrcp.*",                            "keyboard",   "allow" },
    { ".*",                                   "keyboard",   "ask"   },
}
for _, r in ipairs(REGLES) do
    hl.permission({ binary = r[1], type = r[2], mode = r[3] })
end

local signature = os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
local MARQUEUR = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr/" .. signature .. "/permissions-chargees"

local function marqueur_present()
    local f = io.open(MARQUEUR, "r")
    if f then f:close() return true end
    return false
end

if signature ~= "" and marqueur_present() then
    hl.config({ ecosystem = { enforce_permissions = true } })
end

hl.on("hyprland.start", function()
    if signature == "" then return end
    local f = io.open(MARQUEUR, "w")
    if f then
        f:write(os.date("%Y-%m-%d %H:%M:%S"), "\n")
        f:close()
    end
    hl.config({ ecosystem = { enforce_permissions = true } })
end)
