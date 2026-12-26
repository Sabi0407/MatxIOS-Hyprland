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
    firefox      = "^(firefox)$",
    brave        = "^(brave-origin|brave-browser|Brave-browser|brave|Brave)$",
    codium       = "^(Codium|codium|VSCodium)$",
    portalgtk    = "^(xdg-desktop-portal-gtk|Xdg-desktop-portal-gtk)$",
    blueman      = "^(blueman-manager|Blueman-manager|org.blueman.Manager)$",
    qbittorrent  = "^(org.qbittorrent.qBittorrent|qBittorrent|qbittorrent)$",
    satty        = "^(com.gabm.satty|Satty|satty)$",
    -- StartupWMClass reel du .desktop (localsend.desktop) : org.localsend.localsend_app,
    -- pas juste "localsend" — c'est pour ca que le scratchpad ne matchait rien.
    localsend    = "^(localsend|LocalSend|org.localsend.localsend_app)$",
    veracrypt    = "^(veracrypt|VeraCrypt)$",
}

-- Opacités récurrentes : "actif inactif"
local DIM   = "0.78 0.78"   -- apps secondaires : opaques en Material, 0,78 en verre liquide (réécrit par ui-style.sh ; réglable dans Réglages › Fenêtres). 0,78 garde le texte secondaire à ≥ 3,6:1 même devant du blanc
-- Seuil d'alpha au-dessus duquel un pixel de l'île est flouté. Material : 0.99 (surfaces opaques) ; sinon le flou du fond d'écran
-- s'étalait sur les pixels antialiasés du bord et dessinait un liseré orange tout autour de l'île. Verre liquide : 0.3. Réécrit par ui-style.sh.
local ILE_ALPHA = 0.3
local SOLID = "1.0 1.0"     -- pas de transparence (saisie, captures, VM)
local TERM  = "0.95 0.95"
local WEB   = "0.95 0.95"
-- VSCodium, Firefox, Brave, Thunar et Obsidian : la même transparence (16/12/2026 ; Obsidian depuis le 26/12/2026). Ces applis peignent un fond opaque,
-- Hyprland dilue toute la fenêtre. Opaque en Material et en plein écran (3e valeur). Réécrit par ui-style.sh.
local CODEREAD = "0.80 0.80 1.0"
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

-- Cartes flottantes (Réglages, dialogues, scratchpads) : un peu plus arrondies que les fenêtres tuilées, pour les
-- distinguer d'un coup d'œil. Déclarée avant toutes les règles « floating(...) » ; le plein écran repasse à 0 plus bas.
-- 28 px en Material (« extra-large » de Material 3, comme les dialogues Android), 20 en verre liquide : réécrit par ui-style.sh.
hl.window_rule({ name = "float-arrondi", match = { float = true }, rounding = 24 })

-- ────────────────────────────────────────────────────────────────
-- 2. Routage workspaces
-- ────────────────────────────────────────────────────────────────
-- Déplacé dans comportement.lua (généré), modifiable depuis Réglages ›
-- Fenêtres › Bureaux : Discord/Vesktop → 3. Une règle par TITRE y est
-- possible (attention, un onglet de navigateur avec ce titre part aussi ;
-- règles évaluées à l'ouverture uniquement).

-- ────────────────────────────────────────────────────────────────
-- 3. Profils visuels (fenêtres tuilées)
-- ────────────────────────────────────────────────────────────────
hl.window_rule({ match = { class = CLS.kitty },      opacity = TERMOP })
-- kitty s'auto-maximise à l'ouverture (comme VSCodium/Teams plus
-- bas) : chaque nouveau terminal s'ouvrait en plein écran au lieu de se tuiler
-- normalement, le précédent revenant à sa taille dès qu'il perdait le focus.
hl.window_rule({ match = { class = CLS.kitty }, suppress_event = "maximize" })
hl.window_rule({ match = { class = CLS.firefox },    opacity = CODEREAD })
hl.window_rule({ match = { class = CLS.brave },      opacity = CODEREAD })
-- Vidéo incrustée (image dans l'image) : opaque.
hl.window_rule({ match = { title = "^(Picture-in-Picture|Picture in picture|Incrustation vidéo)$" }, opacity = "1.0 1.0 1.0" })
-- Vidéo incrustée rangée (22/12/2026) : épinglée sur tous les bureaux, en haut à droite sous la barre de l'île (le coin son
-- occupe le bas à droite, le coin capture le bas à gauche), toujours en 16:9.
hl.window_rule({ match = { title = "^(Picture-in-Picture|Picture in picture|Incrustation vidéo)$" },
    float = true, pin = true, keep_aspect_ratio = true, size = "480 270", move = "monitor_w-window_w-20 67",
    no_wobble = true, no_glow = true })

-- Repères de couleur (22/12/2026) : navigation privée Firefox = tertiaire M3, terminal en root, sudo ou SSH vers le homelab
-- = erreur M3 (titre posé par le shell, distant compris). Couleurs de la palette (HYPR_COULEURS, écrit par
-- generate-hyprland-colors.sh, chargé par look.lua) ; repli violet / orange sans palette. Brave n'écrit rien dans le titre de
-- ses fenêtres privées ou Tor : pas de repère possible pour lui. Deux couleurs : fenêtre active, puis inactive (plus pâle).
local function repere(cle, repli)
    local hex = (type(HYPR_COULEURS) == "table" and HYPR_COULEURS[cle]) or repli
    if not tostring(hex):match("^%x%x%x%x%x%x$") then hex = repli end
    return "rgba(" .. hex .. "ff) rgba(" .. hex .. "88)"
end
hl.window_rule({ name = "repere-prive", match = { class = CLS.firefox, title = ".*(Navigation privée|Private Browsing).*" },
    border_color = repere("tertiaire", "b54dff"), border_size = 2 })
hl.window_rule({ name = "repere-root",
    match = { class = "^(kitty|Kitty|kitty-scratch)$",
              title = "^(root@|ssh |sudo |su |su$|doas |kitten ssh )|@(minilab|homevpn|smbserver|jellyfin|uptimekuma|gotify|caddyproxy|freshrss|arr|syncthing|anchor|vault|outils|readeck|spotify|pve|proxmox)[: ]" },
    border_color = repere("erreur", "ff8a1f"), border_size = 2 })
-- zathura peint son propre fond translucide (generate-material-apps.sh) : comme Thunar, les pages restent nettes.
hl.window_rule({ match = { class = CLS.zathura },    opacity = THUNOP })
hl.window_rule({ match = { class = "^(vesktop)$" },  opacity = CODEREAD })  -- même transparence que VSCodium
-- Obsidian : même transparence que Thunar (CODEREAD : flouté en verre liquide, opaque en Material et en plein écran).
-- Classe réelle d'Obsidian (Wayland) : « md.obsidian.Obsidian » (« ^(obsidian)$ » seul ne la touche pas).
hl.window_rule({ match = { class = "^(obsidian|md\\.obsidian\\.Obsidian)$" }, opacity = CODEREAD })

-- VSCodium : suppress_event n'accepte qu'une valeur par appel.
hl.window_rule({ match = { class = CLS.codium }, opacity = CODEREAD })
hl.window_rule({ match = { class = CLS.codium }, suppress_event = "maximize" })
hl.window_rule({ match = { class = CLS.codium }, suppress_event = "fullscreen" })

-- Gestionnaire de fichiers et dialogues Zenity : flottants, centrés.
-- Thunar utilise volontairement la même opacité que VSCodium (CODEREAD : opaque
-- en Material, translucide en verre liquide) et aucune règle no_blur : il hérite
-- donc du blur global, d'où l'effet verre dépoli en verre liquide.
floating(CLS.filemanager, { size = "900 600", opacity = CODEREAD })
-- Aperçu rapide de Thunar (Espace) : thunar-apercu.sh.
floating("^apercu$", { size = "1200 800", opacity = SOLID })
hl.window_rule({ match = { class = "^apercu$" }, suppress_event = "maximize" })
-- Applis de l'île : opaques (SOLID), flottantes et centrées.
-- Fusion vidéo (Mod+Alt+F), Archiver (Mod+Alt+A), Git (Mod+Alt+G), Calculatrice (lanceur),
-- Réglages (Super+Alt+S).
floating({ title = "^Fusion vidéo$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Archiver$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Renommer$" }, { size = "560 620", opacity = SOLID })
floating({ title = "^Calculatrice$" }, { size = "360 660", opacity = SOLID })  -- 660 : historique, scientifique et conversions (22/12/2026)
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

-- Telegram (25/12/2026) : une fois son code d'accès tapé, il réapplique la position enregistrée de sa fenêtre
-- (SavedWindows → applySavedPosition), donc « maximisée » si elle l'a été un jour : le scratchpad 900×600 passait
-- en grand écran à chaque lancement. Ses demandes de maximisation sont ignorées ; le plein écran de la visionneuse
-- de médias reste permis, et les raccourcis Hyprland (plein écran, maximiser) marchent toujours.
hl.window_rule({ match = { class = CLS.telegram }, suppress_event = "maximize" })

-- Partage d'écran (24/12/2026) : messageries, Proton Pass, VeraCrypt et demandes de mot de passe deviennent un rectangle
-- noir dans les partages d'écran (Teams, Discord, navigateur…), menus compris. En principe aussi sur les captures d'écran
-- (grim et l'outil de capture de l'île passent par la même copie de l'écran).
for _, cls in ipairs({ CLS.signal, CLS.telegram, CLS.zapfast, CLS.protonpass, CLS.veracrypt,
                       "^(gcr-prompter|pinentry.*|org\\.gnome\\.keyring.*)$" }) do
    hl.window_rule({ match = { class = cls }, no_screen_share = true })
end

-- Thunar ouvert pendant qu'un scratchpad est affiché (Telegram…) : l'appli sort du scratchpad et les deux se posent
-- côte à côte (scratchpad-comms.sh cote). Sans ça Thunar partait dessous. Aucun process lancé hors de ce cas.
hl.on("window.open", function(w)
    if not w or not (w.class or ""):match("^[Tt]hunar$") then return end
    if not hl.get_active_special_workspace() then return end
    hl.exec_cmd("~/.config/Scripts/hypr/scratchpad-comms.sh cote " .. w.address)
end)

-- Appli ouverte sur un bureau masqué par Super+D (900+) : le bureau revient, avec elle.
hl.on("window.open", function(w)
    local ws = w and w.workspace
    if ws and not ws.special and ws.id and ws.id > 900 then
        hl.exec_cmd("~/.config/Scripts/hypr/toggle_show_desktop.sh ouverte")
    end
end)

-- ────────────────────────────────────────────────────────────────
-- 5. Contraintes (plein écran)
-- ────────────────────────────────────────────────────────────────
-- Jellyfin Desktop se maximise tout seul à l'ouverture : Hyprland compte une
-- fenêtre maximisée comme « plein écran » du bureau, et l'île se cachait.
-- Le vrai plein écran (lecture d'une vidéo) reste permis : on ne bloque que
-- la maximisation.
hl.window_rule({ match = { class = "^(org.jellyfin.JellyfinDesktop|jellyfin-desktop)$" }, suppress_event = "maximize" })
-- Vidéo : pas d'élasticité quand on la déplace (règle no_wobble, Hyprland 0.57 ; 22/12/2026).
hl.window_rule({ match = { class = "^(org.jellyfin.JellyfinDesktop|jellyfin-desktop)$" }, no_wobble = true })

-- mpv : content_type forcé. « none » désactive la détection de contenu vidéo,
-- donc les optimisations VRR / direct scanout associées.
-- Valeurs possibles : none | photo | video | game.
-- tile = true : certains fichiers font émettre à mpv des size hints (min==max)
-- que Hyprland interprète comme "fenêtre non redimensionnable" et flotte donc
-- d'office en plein sur la taille native de la vidéo, recouvrant toute autre
-- fenêtre tuilée à côté. Forcer le tuilage l'empêche de flotter par-dessus.
hl.window_rule({ match = { class = "^(mpv)$" }, content = "none", tile = true, no_wobble = true })

-- Plein écran : aucune décoration, tout le GPU pour le contenu.
hl.window_rule({ match = { fullscreen = true }, no_blur = true, no_shadow = true, border_size = 0, rounding = 0, no_glow = true })  -- rounding 0 : plus de coins noirs en plein écran ; no_glow : pas de lueur sur les bords de l'image

-- Fenêtre tuilée seule sur son bureau : pas de bordure, elle ne la distingue d'aucune autre (22/12/2026). Elle revient dès
-- qu'une deuxième fenêtre tuilée arrive. Complète la règle w[tv1] de workspaces.lua (marges réduites).
hl.window_rule({ name = "seule-sans-bordure", match = { workspace = "w[tv1]", float = false }, border_size = 0 })

-- ────────────────────────────────────────────────────────────────
-- 6. Dialogues et portails
-- ────────────────────────────────────────────────────────────────

-- Dialogues flottants et centrés.
-- 1) Fenêtres modales (« Êtes-vous sûr ? », choix de fichier d'une appli…) : critère « modal » de Hyprland (24/12/2026).
hl.window_rule({ name = "dialogues-modaux", match = { modal = true }, float = true, center = true })
-- 2) Titres de dialogue : le titre doit COMMENCER par le mot (« Open File », « Enregistrer sous », « Select Folder »…).
-- Avant le 24/12/2026 le mot pouvait être n'importe où : une nouvelle fenêtre Brave sur « OpenClassrooms », un fichier
-- « select.sql »… s'ouvraient flottants. Règles évaluées à l'ouverture uniquement.
hl.window_rule({
    match  = { title = "(?i)^(open|save|enregistrer|ouvrir|choose|select|exporter|importer)( |$)" },
    float  = true,
    center = true,
})
-- NB : cette règle-ci est volontairement SENSIBLE à la casse (pas de (?i)),
-- contrairement à celle du dessus. Elle touche donc moins de fenêtres.
hl.window_rule({
    match   = { title = "^(Open|Save|Enregistrer|Ouvrir|Choose|Select|Exporter|Importer)( |$)" },
    opacity = DIM,
})

-- xdg-desktop-portal-gtk. L'ancienne version portait un « no_blur = false »
-- sans effet (supprimé), et ne flottait que la variante minuscule : unifié.
-- Même traitement que Thunar : en verre liquide c'est la boîte qui est translucide (texte net), opacité Hyprland à 1.
floating(CLS.portalgtk, { opacity = THUNOP, border_size = 0 })

-- Dialogues (mot de passe, choix de fichier) : tout le reste de l'écran s'assombrit (force : decoration.dim_around).
hl.window_rule({ match = { class = CLS.portalgtk }, dim_around = true })
hl.window_rule({ match = { class = CLS.zenity },    dim_around = true })
hl.window_rule({ match = { class = "^(gcr-prompter|pinentry.*|org\\.gnome\\.keyring.*)$" }, dim_around = true })
hl.window_rule({ match = { class = "^(firefox|brave-browser|brave-origin|Brave-browser)$",
    title = "^(Envoi du fichier|Enregistrer sous|Enregistrer l.image|Ouvrir un fichier|Save As|Open File).*" }, dim_around = true })

-- Animation d'ouverture selon le type de fenêtre (en plus du réglage général de Réglages › Fenêtres) :
-- dialogues et demandes de mot de passe = petit « pop » centré ; incrustation vidéo = glissement depuis le bord.
hl.window_rule({ match = { class = CLS.portalgtk }, animation = "popin 80%" })
hl.window_rule({ match = { class = CLS.zenity },    animation = "popin 80%" })
hl.window_rule({ match = { class = "^(gcr-prompter|pinentry.*|org\\.gnome\\.keyring.*)$" }, animation = "popin 80%" })
hl.window_rule({ match = { title = "^(Picture-in-Picture|Picture in picture|Incrustation vidéo)$" }, animation = "slide" })

-- Imports Firefox : opaques pour rester lisibles.
floating({ class = CLS.firefox, title = "(?i).*(import|importer).*" }, { opacity = SOLID })

-- ────────────────────────────────────────────────────────────────
-- 7. Fenêtres flottantes (utilitaires)
-- ────────────────────────────────────────────────────────────────

-- Réseau et périphériques (pavucontrol, xarchiver et ProtonVPN en fenêtre ne sont plus installés : règles retirées le 24/12/2026)
floating(CLS.blueman, { size = "900 600", opacity = DIM })
-- nm-connection-editor : flottante mais NON centrée.
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, float = true, opacity = SOLID })

-- Outils système
floating("^(kvantummanager)$", { size = "600 500", opacity = DIM })
-- Satty (annotation de captures) : opaque, l'image doit être fidèle.
floating(CLS.satty,       { size = "1100 760", opacity = SOLID })
-- Visionneuse d'images (imv-dir) : flottante et centrée, opaque (image fidèle) ; les flèches parcourent le dossier.
floating("^imv$",         { size = "1100 760", opacity = SOLID })

-- Verre liquide : l'île (calque dynamique-island) et sa barre sont floutées comme la fenêtre Réglages.
-- xray = false (16/12/2026) : le découpage du flou d'un calque suit ignore_alpha pixel par pixel, sans lissage. Avec xray, l'intérieur
-- montrait le fond d'écran et non la fenêtre dessous : bords en escalier sur toutes les cartes et le dock. Contrepartie : une page
-- claire derrière une carte l'éclaircit. Sans effet en Material (surfaces opaques : rien à flouter).
hl.layer_rule({ match = { namespace = "^dynamique-island$" }, blur = true, ignore_alpha = ILE_ALPHA, xray = false })
hl.layer_rule({ match = { namespace = "^quickshell$" },       blur = true, ignore_alpha = ILE_ALPHA, xray = false })
-- Sélecteur de capture (HyprQuickShot) : même flou que ci-dessus ; l'animation de calque est coupée plus bas.
hl.layer_rule({ match = { namespace = "^hyprquickshot$" }, blur = true, ignore_alpha = 0.3 })
-- Widget Homepage du bureau : même verre flouté que l'île.
hl.layer_rule({ match = { namespace = "^dynamique-island-homepage$" }, blur = true, ignore_alpha = ILE_ALPHA, xray = false })
-- Dock du bas, coin son, coin capture : même flou que l'île (avant le 12/12/2026 ces calques n'étaient pas floutés : leur « verre »
-- n'était qu'un fond sombre translucide, d'où leur opacité de 82 %). Ne pas y ajouter le fond d'écran ni screenzoom.
hl.layer_rule({ match = { namespace = "^dynamique-island-(bottomdock|soundcorner|capturecorner|tray)$" }, blur = true, ignore_alpha = ILE_ALPHA, xray = false })

-- Pas d'animation de calque Hyprland (layersIn/layersOut, réglage « Couches » de Réglages › Fenêtres) sur
-- les surfaces de l'île : elles s'animent elles-mêmes (morphing, ressorts, fondus du fond d'écran). Sans cette
-- règle, le glissement/fondu d'Hyprland se joue EN PLUS à chaque apparition (dock, coins, fond).
-- Un seul motif (24/12/2026, avant : une liste) : il couvre aussi les calques ajoutés depuis et oubliés (effet d'écran
-- displayfx, transition du capot, épingle de capture shot-pin, visionneuse island-image-view, aperçu du verrou
-- island-lock-preview, réserves inhibit / dockreserve, bande « quickshell » du haut), et ceux qui garderont ces préfixes.
-- « connexion » : l'écran de connexion quand on l'essaie dans la session (quickshell/connexion/outils/essai.sh).
hl.layer_rule({ match = { namespace = "^(dynamique-island(-.+)?|island-.+|shot-pin|capot-transition|hyprquickshot|quickshell|connexion)$" }, no_anim = true })
