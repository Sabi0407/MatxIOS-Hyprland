-- GESTION DES FENÊTRES ET WORKSPACES
--
-- Convention : une règle = un appel hl.window_rule() regroupant toutes ses
-- propriétés. L'API accepte plusieurs propriétés par appel (cf. la config
-- d'exemple livrée avec Hyprland, /usr/share/hypr/hyprland.lua).

-- ────────────────────────────────────────────────────────────────
-- Classes réutilisées
-- ────────────────────────────────────────────────────────────────
local CLS = {
    filemanager  = "^(Thunar|thunar)$",
    zenity       = "^(Zenity|zenity|org.gnome.Zenity)$",
    kitty        = "^(kitty|Kitty)$",
    zathura      = "^(org.pwmt.zathura|zathura)$",
    signal       = "^(signal|Signal|org.signal.Signal)$",
    zapfast      = "^(zapfast|ZapFast)$",
    telegram     = "^(telegram-desktop|telegramdesktop|TelegramDesktop|org.telegram.desktop|Telegram)$",
    spotify      = "^(spotify|Spotify|com.spotify.Client)$",
    protonpass   = "^(Proton Pass|proton-pass|me.proton.Pass)$",
    protonvpn    = "^(protonvpn-app|proton.vpn.app.gtk)$",
    chat         = "^(discord)$",
    firefox      = "^(firefox)$",
    brave        = "^(brave-origin|brave-browser|Brave-browser|brave|Brave)$",
    codium       = "^(Codium|codium|VSCodium)$",
    portalgtk    = "^(xdg-desktop-portal-gtk|Xdg-desktop-portal-gtk)$",
    pavucontrol  = "^(pavucontrol|Pavucontrol|org.pulseaudio.pavucontrol)$",
    blueman      = "^(blueman-manager|Blueman-manager|org.blueman.Manager)$",
    qbittorrent  = "^(org.qbittorrent.qBittorrent|qBittorrent|qbittorrent)$",
    satty        = "^(com.gabm.satty|Satty|satty)$",
    -- StartupWMClass reel du .desktop (localsend.desktop) : org.localsend.localsend_app,
    -- pas juste "localsend" — c'est pour ca que le scratchpad ne matchait rien.
    localsend    = "^(localsend|LocalSend|org.localsend.localsend_app)$",
    veracrypt    = "^(veracrypt|VeraCrypt)$",
}

-- Opacités récurrentes : "actif inactif"
local DIM   = "1 1"   -- apps secondaires, floutées (12/12/2026 : 0,65 → 0,78 ; le texte est dilué avec le fond, 0,78 garde le texte secondaire à ≥ 3,6:1 même devant du blanc)
local SOLID = "1.0 1.0"     -- pas de transparence (saisie, captures, VM)
local TERM  = "1 1"
local WEB   = "1 1"
-- Navigateurs (Brave, Firefox) : translucides en style Glass (flou global derrière), mais assez opaques pour rester lisibles ; "1 1" en Material (ui-style.sh).
local BROWSER = "1 1"
-- Verre liquide : kitty et Thunar gèrent eux-mêmes leur transparence (texte net) : opacité Hyprland à 1.
-- Réécrites par glass-preset.sh (liquid : "1.0 1.0" ; sinon TERM / DIM).
local TERMOP = "1.0 1.0"
local THUNOP = "1.0 1.0"

-- Le motif « flottante + centrée » revient une vingtaine de fois.
-- match : une classe (string) ou un match complet (table).
-- props : n'importe quelle autre propriété (size, opacity, workspace…),
--         fusionnée dans le même appel.
local function floating(match, props)
    props = props or {}
    props.match  = (type(match) == "table") and match or { class = match }
    props.float  = true
    props.center = true
    hl.window_rule(props)
end

-- ────────────────────────────────────────────────────────────────
-- 1. Garde-fous globaux
-- ────────────────────────────────────────────────────────────────

-- Corrige le drag-and-drop XWayland : fenêtre fantôme sans classe ni titre
-- qui volerait le focus.
hl.window_rule({
    name     = "fix-xwayland-drags",
    match    = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})

-- ────────────────────────────────────────────────────────────────
-- 2. Routage workspaces
-- ────────────────────────────────────────────────────────────────
-- Déplacé dans comportement.lua (généré), modifiable depuis Réglages ›
-- Fenêtres › Bureaux : Discord/Vesktop → 3, et par TITRE
-- « Outlook » / « NetYpareo » → 8 (attention, un onglet Firefox avec ce
-- titre y part aussi ; règles évaluées à l'ouverture uniquement).

-- ────────────────────────────────────────────────────────────────
-- 3. Profils visuels (fenêtres tuilées)
-- ────────────────────────────────────────────────────────────────
hl.window_rule({ match = { class = CLS.kitty },      opacity = TERMOP })
-- kitty s'auto-maximise à l'ouverture (comme VSCodium/Teams plus
-- bas) : chaque nouveau terminal s'ouvrait en plein écran au lieu de se tuiler
-- normalement, le précédent revenant à sa taille dès qu'il perdait le focus.
hl.window_rule({ match = { class = CLS.kitty }, suppress_event = "maximize" })
hl.window_rule({ match = { class = CLS.firefox },    opacity = BROWSER, no_shadow = true })
hl.window_rule({ match = { class = CLS.brave },      opacity = BROWSER, no_shadow = true })
hl.window_rule({ match = { class = CLS.zathura },    opacity = WEB, no_shadow = true })
hl.window_rule({ match = { class = CLS.chat },       opacity = DIM })
hl.window_rule({ match = { class = "^(vesktop)$" },  opacity = DIM })
-- Obsidian : même traitement que Thunar (opacité DIM + blur global).
-- La classe réelle d'Obsidian (Wayland) est « md.obsidian.Obsidian » : l'ancienne règle « ^(obsidian)$ » ne la touchait pas.
hl.window_rule({ match = { class = "^(obsidian|md\\.obsidian\\.Obsidian)$" }, opacity = DIM })

-- VSCodium : suppress_event n'accepte qu'une valeur par appel.
hl.window_rule({ match = { class = CLS.codium }, opacity = DIM })
hl.window_rule({ match = { class = CLS.codium }, suppress_event = "maximize" })
hl.window_rule({ match = { class = CLS.codium }, suppress_event = "fullscreen" })

-- Gestionnaire de fichiers et dialogues Zenity : flottants, centrés.
-- Thunar utilise volontairement la même opacité que VSCodium (DIM) et aucune
-- règle no_blur : il hérite donc du blur global, comme VSCodium. C'est cette
-- combinaison opacité + blur global qui donne l'effet verre dépoli.
floating(CLS.filemanager, { size = "900 600", opacity = THUNOP })
-- Applis de l'île : même verre dépoli que Thunar (opacité DIM + blur global).
-- Fusion vidéo (Mod+Alt+F), Archiver (Mod+Alt+A), Git (Mod+Alt+G),
-- Réglages (Super+Alt+S).
floating({ title = "^Fusion vidéo$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Archiver$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Renommer$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Extraction$" }, { size = "400 180", opacity = SOLID })
floating({ title = "^Git$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Mise à jour homelab$" }, { size = "720 660", opacity = SOLID })
floating({ title = "^Mises à jour en direct$" }, { size = "680 600", opacity = SOLID })
-- Réglages : taille gérée par l'île (dernière taille mémorisée, minimum 760×520), pas par une règle.
floating({ title = "^Réglages$" }, { opacity = SOLID })
floating(CLS.zenity,      { size = "520 360", opacity = DIM })

-- ────────────────────────────────────────────────────────────────
-- 4. Scratchpads (workspaces spéciaux)
--    Les toggles vivent dans Scripts/hypr/scratchpad-comms.sh
-- ────────────────────────────────────────────────────────────────
floating("^kitty-scratch$", { workspace = "special:terminal silent",   size = "1100 650", opacity = TERMOP })
floating(CLS.signal,        { workspace = "special:signal silent",     size = "900 600",  opacity = DIM })
floating(CLS.telegram,      { workspace = "special:telegram silent",   size = "900 600",  opacity = DIM })
floating(CLS.zapfast,       { workspace = "special:zapfast silent",    size = "900 600",  opacity = DIM })
floating(CLS.protonpass,    { workspace = "special:protonpass silent", size = "900 600",  opacity = DIM })
floating(CLS.spotify,       { workspace = "special:spotify silent",    size = "900 600",  opacity = DIM })
-- LocalSend : autostart --hidden l'envoie ici direct ; Mod+Alt+6 le montre.
floating(CLS.localsend,    { workspace = "special:localsend silent", size = "900 600", opacity = DIM })
floating(CLS.qbittorrent,  { workspace = "special:qbittorrent silent", size = "900 600", opacity = DIM })
-- VeraCrypt : PAS de workspace ni de taille ici. Ses dialogues (mot de passe
-- au « Mount », messages) ont la même classe que la fenêtre principale :
-- avec une règle workspace, ils partaient cachés dans le scratchpad au lieu
-- de s'ouvrir là où l'on est (fenêtre sortie par Super+M notamment).
-- La fenêtre principale est placée dans special:veracrypt (900×600) par
-- scratchpad-comms.sh (settle_into_scratchpad) au lancement via Super+Alt+V.
floating(CLS.veracrypt,    { opacity = DIM })

-- Thunar ouvert pendant qu'un scratchpad est affiché (Telegram…) : l'appli sort du scratchpad et les deux se posent
-- côte à côte (scratchpad-comms.sh cote). Sans ça Thunar partait dessous. Aucun process lancé hors de ce cas.
hl.on("window.open", function(w)
    if not w or not (w.class or ""):match("^[Tt]hunar$") then return end
    if not hl.get_active_special_workspace() then return end
    hl.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh cote " .. w.address)
end)

-- ────────────────────────────────────────────────────────────────
-- 5. Contraintes (plein écran)
-- ────────────────────────────────────────────────────────────────
-- Jellyfin Desktop se maximise tout seul à l'ouverture : Hyprland compte une
-- fenêtre maximisée comme « plein écran » du bureau, et l'île se cachait.
-- Le vrai plein écran (lecture d'une vidéo) reste permis : on ne bloque que
-- la maximisation.
hl.window_rule({ match = { class = "^(org.jellyfin.JellyfinDesktop|jellyfin-desktop)$" }, suppress_event = "maximize" })

-- mpv : content_type forcé. « none » désactive la détection de contenu vidéo,
-- donc les optimisations VRR / direct scanout associées.
-- Valeurs possibles : none | photo | video | game.
-- tile = true : certains fichiers font émettre à mpv des size hints (min==max)
-- que Hyprland interprète comme "fenêtre non redimensionnable" et flotte donc
-- d'office en plein sur la taille native de la vidéo, recouvrant toute autre
-- fenêtre tuilée à côté. Forcer le tuilage l'empêche de flotter par-dessus.
hl.window_rule({ match = { class = "^(mpv)$" }, content = "none", tile = true })

-- Plein écran : aucune décoration, tout le GPU pour le contenu.
hl.window_rule({ match = { fullscreen = true }, no_blur = true, no_shadow = true, border_size = 0 })

-- ────────────────────────────────────────────────────────────────
-- 6. Dialogues et portails
-- ────────────────────────────────────────────────────────────────

-- ATTENTION : match sur le titre seul, très large. Toute fenêtre dont le titre
-- contient « open », « save », « select »… devient flottante — un onglet
-- nommé « Open Source », un fichier « select.sql »…
hl.window_rule({
    match  = { title = "(?i).*(Open|Save|Enregistrer|Ouvrir|Choose|Select|Exporter|Importer).*" },
    float  = true,
    center = true,
})
-- NB : cette règle-ci est volontairement SENSIBLE à la casse (pas de (?i)),
-- contrairement à celle du dessus. Elle touche donc moins de fenêtres.
hl.window_rule({
    match   = { title = ".*(Open|Save|Enregistrer|Ouvrir|Choose|Select|Exporter|Importer).*" },
    opacity = DIM,
})

-- xdg-desktop-portal-gtk. L'ancienne version portait un « no_blur = false »
-- sans effet (supprimé), et ne flottait que la variante minuscule : unifié.
floating(CLS.portalgtk, { opacity = DIM, border_size = 0 })

-- Imports Firefox : opaques pour rester lisibles.
floating({ class = CLS.firefox, title = "(?i).*(import|importer).*" }, { opacity = SOLID })

-- ────────────────────────────────────────────────────────────────
-- 7. Fenêtres flottantes (utilitaires)
-- ────────────────────────────────────────────────────────────────

-- Son
floating(CLS.pavucontrol, { size = "900 600", opacity = DIM })
floating({ title = "^(.*[Vv]olume.*)$" }, { size = "500 400" })

-- Réseau et périphériques
floating(CLS.blueman, { size = "900 600", opacity = DIM })
-- nm-connection-editor et xarchiver : flottantes mais NON centrées.
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, float = true, opacity = SOLID })
hl.window_rule({ match = { class = "^(xarchiver)$" },            float = true, opacity = DIM })

-- Outils système
floating("^(kvantummanager)$", { size = "600 500", opacity = DIM })
floating(CLS.protonvpn,   { size = "500 600",  opacity = DIM })
-- Satty (annotation de captures) : opaque, l'image doit être fidèle.
floating(CLS.satty,       { size = "1100 760", opacity = SOLID })
-- Visionneuse d'images (imv-dir) : flottante et centrée, opaque (image fidèle) ; les flèches parcourent le dossier.
floating("^imv$",         { size = "1100 760", opacity = SOLID })

-- Verre liquide : l'île (calque dynamique-island) et sa barre sont floutées comme la fenêtre Réglages.
-- xray = true (12/12/2026, lisibilité) : le flou ne voit que le fond d'écran, jamais les fenêtres dessous — une page blanche derrière une
-- carte la rendait illisible. Le voile adaptatif de Ui.qml (luminosité du fond d'écran) n'est correct que dans ce cas.
-- Sans effet en Material (surfaces opaques : rien à flouter).
hl.layer_rule({ match = { namespace = "^dynamique-island$" }, blur = true, ignore_alpha = 0.3, xray = true })
hl.layer_rule({ match = { namespace = "^quickshell$" },       blur = true, ignore_alpha = 0.3, xray = true })
-- Sélecteur de capture (HyprQuickShot) : même flou que ci-dessus ; l'animation de calque est coupée plus bas.
hl.layer_rule({ match = { namespace = "^hyprquickshot$" }, blur = true, ignore_alpha = 0.3 })
-- Widget Homepage du bureau : même verre flouté que l'île.
hl.layer_rule({ match = { namespace = "^dynamique-island-homepage$" }, blur = true, ignore_alpha = 0.3, xray = true })
-- Dock du bas, coin son, coin capture : même flou que l'île (avant le 12/12/2026 ces calques n'étaient pas floutés : leur « verre »
-- n'était qu'un fond sombre translucide, d'où leur opacité de 82 %). Ne pas y ajouter le fond d'écran ni screenzoom.
hl.layer_rule({ match = { namespace = "^dynamique-island-(bottomdock|soundcorner|capturecorner|leftcorner)$" }, blur = true, ignore_alpha = 0.3, xray = true })

-- Pas d'animation de calque Hyprland (layersIn/layersOut, réglage « Couches » de Réglages › Fenêtres) sur
-- les surfaces de l'île : elles s'animent elles-mêmes (morphing, ressorts, fondus du fond d'écran). Sans cette
-- règle, le glissement/fondu d'Hyprland se joue EN PLUS à chaque apparition (dock, coins, fond).
for _, ns in ipairs({ "dynamique-island", "dynamique-island-bottomdock", "dynamique-island-capturecorner",
                      "dynamique-island-leftcorner", "dynamique-island-wallpaper", "dynamique-island-homepage",
                      "dynamique-island-screenzoom", "hyprquickshot" }) do
    hl.layer_rule({ match = { namespace = "^" .. ns .. "$" }, no_anim = true })
end
