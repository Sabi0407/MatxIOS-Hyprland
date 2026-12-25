#!/usr/bin/env bash
# palette-apply.sh IMAGE FOND [JOURNAL]
# Régénère la palette « terminal / bordures / hyprlock / kitty / mpv / Spotify / Firefox » à partir d'un fond
# d'écran. Lancé détaché par wallpaper.sh (palette_update) ; sorti dans un vrai fichier (et non plus dans un
# `bash -c '…'` de wallpaper.sh : une simple apostrophe dans un commentaire coupait le script en deux et la
# palette ne suivait plus le fond, sans aucune erreur).
#   IMAGE   image à analyser (l'image fixe pour une vidéo)
#   FOND    chemin du fond tel que publié dans ~/.local/state/dynamique-island-wallpaper (pour détecter qu'il a changé)
#   JOURNAL fichier de log (défaut : ~/.local/state/dynamique-island/wallcolors.log)
# Ne touche pas à l'accent de l'île : wallpaper.sh le règle tout de suite avec wallcolors.py.
set -u

IMG="${1:-}"
PIC="${2:-$IMG}"
LOGF="${3:-$HOME/.local/state/dynamique-island/wallcolors.log}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper"
PW="$HOME/.config/Scripts/pywal"

log() { printf '[%s] [palette] %s\n' "$(date +%T)" "$*" >>"$LOGF"; }

[ -n "$IMG" ] && [ -f "$IMG" ] || { mkdir -p "$(dirname "$LOGF")"; log "ÉCHEC : image introuvable « $IMG »"; exit 1; }
mkdir -p "$(dirname "$LOGF")"

# Un seul passage à la fois, le dernier fond gagne : un passage lent sur l'ancien fond finirait après le
# nouveau et réécrirait la palette avec les mauvaises couleurs.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/island-palette.lock"
flock -w 180 9 || { log "verrou occupé 180 s, abandon pour $PIC"; exit 1; }

# Signature de la palette (wallpaper.sh, palette_signature) : effacée tant que ce passage n'a pas réussi, pour qu'un
# passage interrompu ou en échec soit refait à la prochaine ouverture de session ; écrite à la fin s'il réussit.
SIG="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/palette-signature"
rm -f "$SIG"

stale() {
    local cur; cur=$(head -n 1 "$STATE" 2>/dev/null)
    [ -n "$cur" ] && [ "$cur" != "$PIC" ]
}
stale && { log "ignoré (fond remplacé entre-temps) : $PIC"; exit 0; }

wal_generic() { timeout 40 wal -q -n --backend wal --cols16 --out-dir "$HOME/.config/wal/cache" -i "$IMG" >>"$LOGF" 2>&1; }

backend=$(head -n 1 "$HOME/.local/state/pywal/backend" 2>/dev/null)
if [ "$backend" = matugen ]; then
    log "matugen sur $IMG"
    if ! timeout 40 "$PW/wal-matugen.sh" "$IMG" >>"$LOGF" 2>&1; then
        log "ÉCHEC matugen : repli sur wal pour que les couleurs suivent quand même le fond"
        wal_generic || { log "ÉCHEC wal aussi : palette non mise à jour"; exit 1; }
    fi
else
    log "wal sur $IMG"
    wal_generic || { log "ÉCHEC wal : palette non mise à jour"; exit 1; }
fi

# Le fond a changé pendant le calcul : inutile d'appliquer, le passage suivant (en attente du verrou) s'en charge.
stale && { log "ignoré avant application (fond remplacé pendant le calcul) : $PIC"; exit 0; }

# wal écrit dans ~/.config/wal/cache ; les générateurs lisent aussi ~/.cache/wal → on resynchronise les deux.
( . "$PW/pywal-common.sh" && pywal_source_colors && pywal_sync_cache_dirs ) >/dev/null 2>&1 \
    || log "synchro des caches wal en échec"

# L'île d'abord (elle suit elle-même paletteMode), puis bordures, hyprlock, kitty, mpv, Spotify, puis btop / yazi / zathura / prompt du terminal (material-apps) et le style GTK / Thunar (ui-style-files).
for g in dynamique-island-colors hyprland-colors hyprlock-colors kitty-colors mpv-colors spicetify-colors material-apps ui-style-files; do
    timeout 20 "$PW/generate-$g.sh" >>"$LOGF" 2>&1 || log "ÉCHEC generate-$g.sh (code $?)"
done
# Discord (Vesktop, thème walcord) : dégradé à l'accent ; absent sans la commande walcord.
timeout 20 "$PW/walcord-sync.sh" >>"$LOGF" 2>&1 || log "échec walcord-sync"
# Firefox (Pywalfox) en dernier : il lit la palette de l'île, qui vient d'être régénérée.
timeout 30 "$PW/update-pywalfox.sh" >>"$LOGF" 2>&1 || log "échec pywalfox"
# Dossiers Papirus à la couleur de l'accent (thème utilisateur Papirus-Island, sans root).
timeout 20 "$PW/island-folders.py" --image "$IMG" >>"$LOGF" 2>&1 || log "échec island-folders"

# Contrôle : la palette terminal écrite doit venir de CE passage (sinon on le dit au lieu de se taire).
if [ -n "$(find "$HOME/.cache/wal/colors.json" -mmin -2 2>/dev/null)" ]; then
    log "terminé : accent île $(jq -r .primary "$HOME/.cache/dynamique-island/colors.json" 2>/dev/null) · fond $(basename "$PIC")"
    [ -n "${PALETTE_SIGNATURE:-}" ] && printf '%s\n' "$PALETTE_SIGNATURE" > "$SIG"
else
    log "ATTENTION : ~/.cache/wal/colors.json n'a pas été mis à jour par ce passage"
fi
