-- VARIABLES D'ENVIRONNEMENT ET PROGRAMMES PAR DÉFAUT

local mainMod     = "SUPER"
local terminal    = "kitty"
local fileManager = "thunar"

-- Hyprland
hl.env("TERMINAL", "kitty")

-- Localisation
hl.env("LANG",    "fr_FR.UTF-8")
hl.env("LC_TIME", "fr_FR.UTF-8")

-- Thèmes Qt / GTK
hl.env("QT_QPA_PLATFORMTHEME", "qt5ct:qt6ct")
hl.env("QT_QPA_PLATFORM",      "wayland;xcb")
hl.env("QT_STYLE_OVERRIDE",    "kvantum")
-- GTK_THEME retiré : il forçait Orchis partout. Le thème vient de
-- gtk-3.0/gtk-4.0 (adw-gtk3-dark + couleurs matugen de l'île), icônes comprises.

-- Pywal
hl.env("PYWAL_CACHE_DIR",         os.getenv("HOME") .. "/.config/wal/cache")
hl.env("WAL_DEFAULT_BACKEND",     "haishoku")
hl.env("WAL_FAST_BACKEND",        "haishoku")
hl.env("MPV_WALL_PYWAL_BACKEND",  "haishoku")

-- XDG
hl.env("XDG_DATA_DIRS", os.getenv("HOME") .. "/.local/share:" .. os.getenv("HOME") .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share")

-- Curseurs
-- Le thème suit le style d'interface : écrit par Scripts/system/appareils/apply-current-cursor.sh.
local curseur, taille = "material_dark_cursors", "40"
local f = io.open(os.getenv("HOME") .. "/.cache/current-cursor", "r")
if f then
    local t, n = (f:read("l") or ""):match("^(%S+)%s+(%d+)")
    f:close()
    if t then curseur, taille = t, n end
end
hl.env("HYPRCURSOR_THEME", curseur)
hl.env("HYPRCURSOR_SIZE",  taille)
hl.env("XCURSOR_THEME",    curseur)
hl.env("XCURSOR_SIZE",     taille)

-- Fond d'écran vidéo
hl.env("MPV_WALL_VIDEO",            os.getenv("HOME") .. "/Images/anime-walls")
hl.env("MPV_WALL_VIDEO_SELECTION",  "last-used")
hl.env("MPV_WALL_VIDEO_EXTENSIONS", "mp4,mkv,webm,avi,mov")
hl.env("MPV_WALL_VIDEO_RECURSIVE",  "true")
hl.env("MPV_WALL_OPTIONS",          "--loop --no-audio --profile=fast --vo=gpu-next --hwdec=auto-safe --load-scripts=no")
-- Thunar : plugins choisis (sans archive-plugin, doublon d'« Archiver… », ni wallpaper-plugin)
hl.env("THUNARX_DIRS",              os.getenv("HOME") .. "/.local/lib/thunarx-3")
hl.env("MPV_WALL_AUTOMATION_FLAGS", "--auto-pause")

-- Firefox
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- ~/.local/bin en tête du PATH des applis lancées par Hyprland (raccourcis, scripts) : c'est là que vivent les enveloppes
-- firefox / brave-origin du mode cours. Sans ça, Super+B lançait le vrai Firefox sur le profil perso verrouillé.
do
    local path = os.getenv("PATH") or ""
    if not path:find("/.local/bin", 1, true) then
        hl.env("PATH", os.getenv("HOME") .. "/.local/bin:" .. path)
    end
end

return {
    mainMod      = mainMod,
    terminal     = terminal,
    fileManager  = fileManager,
}
