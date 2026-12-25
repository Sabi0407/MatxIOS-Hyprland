#!/usr/bin/env bash
set -euo pipefail

flags_file="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
WPDIR=$(jq -r '.wallpaperDir // ""' "$flags_file" 2>/dev/null || echo "")
FIT=$(jq -r '.wallpaperFit // "crop"' "$flags_file" 2>/dev/null || echo crop)
case "$FIT" in no|crop|fit|stretch) ;; *) FIT=crop ;; esac
if [ -z "$WPDIR" ]; then
    # No explicit folder set: adopt an existing collection in the usual spots.
    # Two or more images counts as a collection, a single stray file does not,
    # so an incidental picture never hijacks the default.
    for cand in "$HOME/Pictures/Wallpapers" "$HOME/Pictures/wallpapers" "$HOME/Wallpapers" "$HOME/wallpapers"; do
        [ -d "$cand" ] || continue
        n=$(find "$cand" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.png' -o -iname '*.webp' \) | awk 'NR<=2' | wc -l)
        if [ "$n" -ge 2 ]; then WPDIR="$cand"; break; fi
    done
    [ -n "$WPDIR" ] || WPDIR="$HOME/Pictures/Wallpapers"
fi
RESOLVED="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper-dir"
printf '%s\n' "$WPDIR" > "$RESOLVED"
# No-op mode for the QML side: re-resolve the folder and exit before touching any daemon state.
[ "${1:-}" = "resolve" ] && exit 0
# Queue de palette_update (lancee detachee, voir plus bas) : un seul rechargement pour une rafale de changements.
if [ "${1:-}" = "reload-tail" ]; then
    sleep 1.2
    [ "$(cat "${XDG_RUNTIME_DIR:-/tmp}/dynamique-island-wallpaper-reload" 2>/dev/null)" = "${2:-}" ] || exit 0
    hyprctl reload >/dev/null 2>&1 || true
    # kitty : generate-kitty-colors.sh réécrit colors.conf puis recharge la config de chaque kitty ouvert (socket /tmp/kitty-*).
    "$HOME/.config/Scripts/pywal/generate-kitty-colors.sh" >/dev/null 2>&1 || true
    exit 0
fi
# Mode cours : le fond d'écran actuel est verrouillé (ni tirage au sort, ni rotation automatique, ni choix manuel).
# Seuls « resolve » et « fit » (ajustement de l'image courante) passent.
if [ "$(cat /var/lib/cours/state 2>/dev/null)" = on ] && [ "${1:-}" != "fit" ]; then
    notify-send -a "Mode cours" -i education "Fond d'écran verrouillé" "Le mode cours garde le fond actuel." >/dev/null 2>&1 || true
    exit 0
fi
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper"
MAP="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper-map"
BAG="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper-bag"
WLOG="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/wallcolors.log"

RELOAD_TOKEN="${XDG_RUNTIME_DIR:-/tmp}/dynamique-island-wallpaper-reload"

# Fond d'écran affiché par l'île elle-même (components/WallpaperLayer.qml) :
# ce script ne dessine rien, il publie ce qu'il faut afficher dans un fichier JSON que l'île surveille.
SHOW="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/wallpaper-show.json"

# publish SORTIE SRC EFFET DUREE_MS : SORTIE vide = tous les écrans.
publish() {
    local only="$1" src="$2" ttype="$3" dur="$4" o outs
    if [ -n "$only" ]; then outs="$only"; else outs=$(outputs); fi
    mkdir -p "$(dirname "$SHOW")"
    (
        flock 8
        local cur
        cur=$(cat "$SHOW" 2>/dev/null || true)
        [ -n "$cur" ] || cur='{}'
        # Écrans absents (débranchés, écrans virtuels de test) : retirés du fichier, qui ne grossit plus.
        if [ -n "$(outputs)" ]; then
            cur=$(printf '%s' "$cur" | jq --arg keep "$(outputs)" \
                '.outs = ((.outs // {}) | with_entries(select(.key as $k | ($keep | split("\n")) | index($k))))')
        fi
        for o in $outs; do
            cur=$(printf '%s' "$cur" | jq --arg o "$o" --arg s "$src" \
                --arg t "$ttype" --argjson d "$dur" --arg f "$FIT" \
                '.fit = $f | .seq = ((.seq // 0) + 1) | .outs[$o] = { src: $s, t: $t, dur: $d, seq: .seq }')
        done
        printf '%s' "$cur" > "$SHOW.tmp" && mv "$SHOW.tmp" "$SHOW"
    ) 8>"$SHOW.lock"
}

list_pics() {
    # -L : WPDIR peut contenir des sous-dossiers en lien symbolique ; sans -L, find ne les traverse pas.
    find -L "$WPDIR" -type f \( -iname '*.jpg' -o -iname '*.png' -o -iname '*.webp' \)
}

# Fonds clairs exclus du tirage aleatoire selon Reglages > Fond d'ecran (wallpaperDarkMode) :
# « jour » (defaut, entre 10h et 20h), « toujours » ou « jamais ». Classification en cache
# (mtime+taille), voir wallpaper-classify.py ; lancee seulement si un fond est plus recent que
# le cache. Echec silencieux -> pas de filtre plutot que casser le tirage.
list_pics_filtered() {
    local all hour mode classify cache dark_list
    all=$(list_pics)
    mode=$(jq -r '.wallpaperDarkMode // "jour"' "$flags_file" 2>/dev/null || echo jour)
    case "$mode" in
        jamais) printf '%s\n' "$all"; return 0 ;;
        toujours) ;;
        *)
            hour=$(date +%-H)
            if [ "$hour" -lt 10 ] || [ "$hour" -ge 20 ]; then
                printf '%s\n' "$all"
                return 0
            fi
            ;;
    esac
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/wallpaper-brightness.json"
    classify="$(dirname "$0")/wallpaper-classify.py"
    if command -v python3 >/dev/null 2>&1 && [ -f "$classify" ]; then
        if [ ! -f "$cache" ] || [ -n "$(find -L "$WPDIR" -type f -newer "$cache" -print -quit 2>/dev/null)" ]; then
            python3 "$classify" "$WPDIR" >/dev/null 2>&1 || true
        fi
    fi
    if [ -f "$cache" ] && command -v jq >/dev/null 2>&1; then
        dark_list=$(jq -r 'to_entries[] | select(.value.class=="dark") | .key' "$cache" 2>/dev/null)
        if [ -n "$dark_list" ]; then
            comm -12 <(printf '%s\n' "$all" | sort) <(printf '%s\n' "$dark_list" | sort)
            return 0
        fi
    fi
    printf '%s\n' "$all"
}

refill_bag() {
    local current="" shuffled
    [ -r "$STATE" ] && current=$(cat "$STATE")
    shuffled=$(list_pics_filtered | shuf)
    [ -n "$shuffled" ] || return 0
    if [ "$(printf '%s\n' "$shuffled" | head -n1)" = "$current" ] && [ "$(printf '%s\n' "$shuffled" | wc -l)" -gt 1 ]; then
        shuffled=$(printf '%s\n' "$shuffled" | tail -n +2; printf '%s\n' "$current")
    fi
    mkdir -p "$(dirname "$BAG")"
    printf '%s\n' "$shuffled" > "$BAG"
}

pop_bag() {
    local line refilled=false
    mkdir -p "$(dirname "$BAG")"
    (
        flock 9
        while :; do
            if [ ! -s "$BAG" ]; then
                [ "$refilled" = true ] && exit 1
                refill_bag
                refilled=true
                [ -s "$BAG" ] || exit 1
            fi
            line=$(head -n1 "$BAG")
            tail -n +2 "$BAG" > "$BAG.tmp" && mv "$BAG.tmp" "$BAG"
            if [ -f "$line" ]; then
                printf '%s\n' "$line"
                exit 0
            fi
        done
    ) 9>"$BAG.lock"
}

outputs() { hyprctl monitors -j 2>/dev/null | jq -r '.[].name'; }

focused_output() { hyprctl monitors -j 2>/dev/null | jq -r '[.[] | select(.focused)] | first.name // empty'; }

cursor_output() {
    local pos cx cy hit
    pos=$(hyprctl cursorpos 2>/dev/null) || { focused_output; return; }
    cx=${pos%%,*}
    cy=${pos##*, }
    hit=$(hyprctl monitors -j 2>/dev/null | jq -r --argjson cx "$cx" --argjson cy "$cy" \
        'map(select(
            $cx >= .x and $cx < .x + ((if (.transform % 2) == 1 then .height else .width end) / .scale) and
            $cy >= .y and $cy < .y + ((if (.transform % 2) == 1 then .width else .height end) / .scale)
        )) | first.name // empty')
    [ -n "$hit" ] && printf '%s\n' "$hit" || focused_output
}

map_get() { awk -F'\t' -v o="$1" '$1 == o { print $2; exit }' "$MAP" 2>/dev/null || true; }

map_put() {
    mkdir -p "$(dirname "$MAP")"
    { awk -F'\t' -v o="$1" '$1 != o' "$MAP" 2>/dev/null || true; printf '%s\t%s\n' "$1" "$2"; } > "$MAP.tmp"
    mv "$MAP.tmp" "$MAP"
}

map_put_all() {
    local o
    mkdir -p "$(dirname "$MAP")"
    : > "$MAP.tmp"
    for o in $(outputs); do printf '%s\t%s\n' "$o" "$1" >> "$MAP.tmp"; done
    mv "$MAP.tmp" "$MAP"
}

# Publie l'image pour l'île : effet et vitesse choisis dans Réglages › Fond d'écran (flags.json).
apply_visual() {
    local pic="$1" out="${2:-}" ttype tspeed tdur
    ttype=$(jq -r '.wallTransition // "random"' "$flags_file" 2>/dev/null || echo random)
    tspeed=$(jq -r '.wallSpeed // "normal"' "$flags_file" 2>/dev/null || echo normal)
    # Cinq transitions originales (WallpaperLayer.qml) ; « random » en tire une au hasard, et toute ancienne valeur y retombe.
    case "$ttype" in
        none|iris|persiennes|mosaique|diagonale|zoom) ;;
        *) ttype=$(printf '%s\n' iris persiennes mosaique diagonale zoom | shuf -n1) ;;
    esac
    [ "$ttype" = random ] && ttype=$(printf '%s\n' iris persiennes mosaique diagonale zoom | shuf -n1)
    case "$tspeed" in
        rapide) tdur=500 ;;
        lent)   tdur=2200 ;;
        *)      tdur=1100 ;;
    esac
    # Image deja affichee (apercu du selecteur qui devient le choix) : rien a animer.
    if [ "$ttype" != none ]; then
        local o shown=true
        for o in $([ -n "$out" ] && echo "$out" || outputs); do
            [ "$(jq -r --arg o "$o" '.outs[$o].src // empty' "$SHOW" 2>/dev/null)" = "$pic" ] || shown=false
        done
        [ "$shown" = true ] && { ttype=none; tdur=0; }
    fi
    publish "$out" "$pic" "$ttype" "$tdur"
}

# Apres un choix sur UN ecran : les autres ecrans qui affichaient encore un apercu retrouvent leur fond choisi.
restore_others() {
    local keep="$1" o pic shown
    for o in $(outputs); do
        [ "$o" = "$keep" ] && continue
        pic=$(map_get "$o")
        [ -n "$pic" ] && [ -f "$pic" ] || pic=$(cat "$STATE" 2>/dev/null || true)
        [ -n "$pic" ] && [ -f "$pic" ] || continue
        shown=$(jq -r --arg o "$o" '.outs[$o].src // empty' "$SHOW" 2>/dev/null)
        [ "$shown" = "$pic" ] || publish "$o" "$pic" fondu 450
    done
}

# Signature des entrées de la palette : fond, date de l'image, mode de palette + teinte manuelle, moteur (wal/matugen).
# palette-apply.sh l'efface au début de chaque passage et l'écrit à la fin d'un passage réussi. À l'ouverture de session,
# une palette déjà calculée pour ces entrées n'est pas refaite (25/12/2026 : wal/matugen, les générateurs et un
# rechargement de Hyprland tournaient ~7 s pendant le chargement de l'île, pour un résultat identique).
PALETTE_SIG="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/palette-signature"
palette_signature() {
    local pic="$1" mode backend
    mode=$(jq -r '"\(.paletteMode // "static")|\(.manualHue // 30)"' "$flags_file" 2>/dev/null || echo "static|30")
    backend=$(head -n 1 "$HOME/.local/state/pywal/backend" 2>/dev/null || true)
    printf '%s|%s|%s|%s\n' "$pic" "$(stat -c %Y "$pic" 2>/dev/null || echo 0)" "$mode" "$backend"
}
# Vrai si la palette en place a déjà été calculée pour le fond de l'écran actif avec les mêmes réglages.
palette_a_jour() {
    local focused pic
    focused=$(focused_output || true)
    pic=""
    [ -n "$focused" ] && pic=$(map_get "$focused")
    [ -n "$pic" ] || pic=$(cat "$STATE" 2>/dev/null || true)
    [ -n "$pic" ] && [ -f "$pic" ] || return 1
    [ "$(head -n 1 "$STATE" 2>/dev/null || true)" = "$pic" ] || return 1
    [ -s "$HOME/.cache/dynamique-island/colors.json" ] && [ -s "$HOME/.cache/wal/colors.json" ] || return 1
    [ "$(cat "$PALETTE_SIG" 2>/dev/null || true)" = "$(palette_signature "$pic")" ]
}

# The palette follows the focused monitor: whatever hangs there drives matugen,
# the global state file and the global still, so the Settings dynamic re-run
# and the strip's current marker stay coherent with what the user looks at.
palette_update() {
    local pmode focused pic show mh md
    focused=$(focused_output)
    pic=""
    [ -n "$focused" ] && pic=$(map_get "$focused")
    [ -n "$pic" ] || pic=$(cat "$STATE" 2>/dev/null || true)
    [ -n "$pic" ] && [ -f "$pic" ] || return 0
    show="$pic"
    mkdir -p "$(dirname "$STATE")"
    printf '%s\n' "$pic" > "$STATE"
    pmode=$(jq -r '.paletteMode // "static"' "$flags_file" 2>/dev/null || echo static)
    mkdir -p "$(dirname "$WLOG")"
    if [ "$pmode" = "manual" ]; then
        mh=$(jq -r '.manualHue // 30' "$flags_file" 2>/dev/null || echo 30)
        md=dark
        python3 "$(dirname "$0")/wallcolors.py" --hue "$mh" "$md" >>"$WLOG" 2>&1 || true
    elif [ "$pmode" = "dark" ] || [ "$pmode" = "dynamic" ]; then
        # Dynamique (valeur "dark" ; l'ancien "dynamic" y est fusionné) : accent matugen (le même que Thunar/GTK/Qt) sur fond noir,
        # appliqué TOUT DE SUITE — avant, l'île attendait la fin de wal en
        # arrière-plan et gardait parfois la couleur de l'ancien fond.
        python3 "$(dirname "$0")/wallcolors.py" "$show" --black >>"$WLOG" 2>&1 || true
        printf '[%s] [palette] matugen sombre : accent île %s\n' "$(date +%T)" \
            "$(jq -r .primary "$HOME/.cache/dynamique-island/colors.json" 2>/dev/null)" >>"$WLOG"
    fi
    # static/light/dark (Sombre) ne touchent pas colors.json : Sombre est
    # regenere par generate-dynamique-island-colors.sh --dark (pywal), pas par
    # wallcolors.py. Appeler wallcolors.py ici l'ecraserait a chaque changement
    # de fond d'ecran et le ferait silencieusement diverger de la vraie palette
    # pywal (bug constate : colors.json passait au rendu Dynamique en pleine
    # session Sombre).

    # Pywalfox (theme Firefox) : independant de paletteMode, doit suivre
    # chaque changement de fond d'ecran comme le reste.
    # Genere la vraie palette pywal (jamais -l : toujours sombre) a partir de
    # la meme image que matugen, puis pousse vers l'extension via le script
    # pont. En arriere-plan et detache (setsid -f) : wal prend quelques
    # secondes, ca ne doit pas retarder la fin de ce script ni mourir avec lui.
    # Le travail (wal/matugen puis générateurs) est dans palette-apply.sh : un vrai fichier, pas un
    # `bash -c '…'` où une apostrophe oubliée dans un commentaire coupait tout en silence.
    if command -v wal >/dev/null 2>&1; then
        setsid -f env PALETTE_SIGNATURE="$(palette_signature "$pic")" "$(dirname "$0")/palette-apply.sh" "$show" "$pic" "$WLOG" >/dev/null 2>&1
    else
        printf '[%s] [palette] wal introuvable : palette terminal/bordures non mise à jour\n' "$(date +%T)" >>"$WLOG"
    fi

    # Queue lourde (rechargement Hyprland / kitty) : lancee detachee apres un court delai et abandonnee
    # si un changement de fond plus recent l'a remplacee, pour ne recharger qu'une fois lors d'une rafale.
    local tok="$$-$(date +%s%N)"
    printf '%s\n' "$tok" > "$RELOAD_TOKEN"
    setsid -f bash "$0" reload-tail "$tok" >/dev/null 2>&1 || true
}

# Refit sans animation : un changement d'ajustement ré-affiche les fonds en place, sans transition.
silent_reapply() {
    local o pic
    for o in $(outputs); do
        pic=$(map_get "$o")
        [ -n "$pic" ] && [ -f "$pic" ] || pic=$(cat "$STATE" 2>/dev/null || true)
        [ -n "$pic" ] && [ -f "$pic" ] || continue
        publish "$o" "$pic" none 0
    done
}

restore_all() {
    local o pic any=false
    for o in $(outputs); do
        pic=$(map_get "$o")
        [ -n "$pic" ] && [ -f "$pic" ] || pic=$(cat "$STATE" 2>/dev/null || true)
        [ -n "$pic" ] && [ -f "$pic" ] || pic=$(pop_bag) || continue
        map_put "$o" "$pic"
        apply_visual "$pic" "$o"
        any=true
    done
    [ "$any" = true ] || exit 0
    if [ "${palette_si_change:-0}" = 1 ] && palette_a_jour; then
        printf '[%s] [palette] ouverture de session : palette déjà à jour pour ce fond, rien à régénérer\n' "$(date +%T)" >>"$WLOG"
    else
        palette_update
    fi
    exit 0
}

# sync : à chaque branchement / débranchement. Ne donne un fond QU'AUX écrans qui n'en ont pas encore (le fond courant) ;
# un écran qui a déjà son propre fond (choisi dans le sélecteur, case de l'écran) le garde.
sync_new() {
    local o pic any=false have
    for o in $(outputs); do
        have=$(jq -r --arg o "$o" '.outs[$o].src // empty' "$SHOW" 2>/dev/null || true)
        [ -z "$have" ] || continue
        pic=$(map_get "$o")
        # Écran sans fond mémorisé : il prend celui de l'écran affiché le plus récent (pas l'ancien fichier d'état, parfois périmé).
        [ -n "$pic" ] && [ -f "$pic" ] || pic=$(jq -r '[.outs[]? | select(.src != "")] | sort_by(.seq) | last | .src // empty' "$SHOW" 2>/dev/null || true)
        [ -n "$pic" ] && [ -f "$pic" ] || pic=$(cat "$STATE" 2>/dev/null || true)
        [ -n "$pic" ] && [ -f "$pic" ] || continue
        map_put "$o" "$pic"
        apply_visual "$pic" "$o"
        any=true
    done
    exit 0
}

cmd="${1:-}"
target=""

if [ "$cmd" = "sync" ]; then
    sync_new
elif [ "$cmd" = "init" ]; then
    if [ ! -s "$MAP" ] && [ -s "$STATE" ]; then
        pic=$(cat "$STATE")
        [ -f "$pic" ] && map_put_all "$pic"
    fi
    # Île relancée en cours de session : elle ré-affiche d'elle-même le dernier fond publié ; au premier lancement de la
    # session (marqueur absent), on restaure le fond de la session précédente.
    BOOTED="${XDG_RUNTIME_DIR:-/tmp}/dynamique-island-wallpaper-booted"
    if [ -e "$BOOTED" ]; then exit 0; fi
    : > "$BOOTED"
    palette_si_change=1
    restore_all
elif [ "$cmd" = "set" ]; then
    pic="${2:-}"
    [ -f "$pic" ] || exit 1
    target="${3:-}"
    [ "$target" = "all" ] && target=""
elif [ "$cmd" = "fit" ]; then
    mode="${2:-crop}"
    case "$mode" in no|crop|fit|stretch) ;; *) mode=crop ;; esac
    if command -v jq >/dev/null 2>&1; then
        jq --arg v "$mode" '.wallpaperFit = $v' "$flags_file" > "$flags_file.tmp" 2>/dev/null \
            && mv "$flags_file.tmp" "$flags_file" || true
    fi
    FIT="$mode"
    silent_reapply
    exit 0
else
    scope=$(jq -r '.randomScope // "all"' "$flags_file" 2>/dev/null || echo all)
    if [ "$scope" = "cursor" ]; then
        target=$(cursor_output)
    fi
    pic=$(pop_bag) || exit 0
fi

[ -n "$pic" ] || exit 0

if [ -n "$target" ]; then
    restore_others "$target"
    map_put "$target" "$pic"
else
    map_put_all "$pic"
fi

apply_visual "$pic" "$target"
palette_update
