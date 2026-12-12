#!/usr/bin/env bash
# Met les fonds d'écran en 1920×1080 net, sans jamais agrandir « à la main ».
#
#   wall1080                 traite tout ~/Images/wallpapers
#   wall1080 a.jpg b.png     traite seulement ces fichiers
#
# Pour chaque image :
#   - déjà en 1920×1080           → rien
#   - plus grande                  → réduite (Lanczos) et recadrée au centre
#   - plus petite                  → si le nom est un identifiant X, on tente
#                                    d'abord l'original (name=orig) ; puis
#                                    agrandie par IA (Real-ESRGAN, modèle
#                                    « general ») et ramenée en 1920×1080
#   - .jpeg → .jpg, .heic/.avif → .jpg (l'île ne liste que jpg/png/webp/gif)
#
# Le fichier remplacé part à la corbeille (gio trash) : récupérable, rien à
# nettoyer à la main. Le nom et la date de modification sont gardés (pas de
# faux badge « Nouveau » dans Mod+W) et la vignette est refaite.
set -u

DIR="$HOME/Images/wallpapers"
ESRGAN="$HOME/.local/opt/realesrgan/realesrgan-ncnn-vulkan"
THUMBS="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/wp-thumbs"
W=1920 H=1080
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if [ $# -gt 0 ]; then
    files=("$@")
else
    mapfile -d '' files < <(find "$DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' \
        -o -iname '*.png' -o -iname '*.webp' -o -iname '*.heic' -o -iname '*.avif' \) -print0)
fi

ok=0 reduit=0 agrandi=0 erreur=0

# Écrit $1 (image source) en 1920×1080 recadré dans $2, au format de l'extension de $2.
vers_1080() {
    local opts=()
    case "${2,,}" in
        *.jpg) opts=(-quality 95 -sampling-factor 4:4:4) ;;
        *.png) opts=(-define png:compression-level=9) ;;
        *.webp) opts=(-quality 95) ;;
    esac
    magick "${1}[0]" -auto-orient -colorspace RGB -filter Lanczos -resize "${W}x${H}^" -colorspace sRGB \
        -gravity center -extent "${W}x${H}" +repage "${opts[@]}" "$2"
}

# Remplace $1 par $2 (nouveau contenu), $3 = chemin final ; garde la date, jette l'ancien.
remplacer() {
    local src=$1 neuf=$2 final=$3 date
    date=$(( $(stat -c %Y "$src") + 1 ))
    gio trash "$src" || return 1
    mv -f "$neuf" "$final"
    touch -d "@$date" "$final"
    find "$THUMBS" -name "$(basename "$src").png" -delete 2>/dev/null
}

for f in "${files[@]}"; do
    [ -f "$f" ] || { echo "introuvable : $f"; erreur=$((erreur + 1)); continue; }
    nom=$(basename "$f")
    base=${nom%.*}
    ext=${nom##*.}; ext=${ext,,}
    case "$ext" in jpeg|heic|avif) cible="$(dirname "$f")/$base.jpg" ;; *) cible=$f ;; esac
    read -r w h < <(magick identify -format '%w %h\n' "${f}[0]" 2>/dev/null | head -1)
    if [ -z "${w:-}" ]; then echo "illisible : $nom"; erreur=$((erreur + 1)); continue; fi

    if [ "$w" -eq $W ] && [ "$h" -eq $H ]; then
        if [ "$ext" = jpeg ] && [ ! -e "$cible" ]; then
            mv "$f" "$cible" && echo "renommée  $nom → $(basename "$cible")"
        elif [ "$cible" != "$f" ]; then
            :
        else
            ok=$((ok + 1)); continue
        fi
        [ "$ext" = jpeg ] && { ok=$((ok + 1)); continue; }
    fi

    out="$TMP/sortie.${cible##*.}"
    if [ "$w" -ge $W ] && [ "$h" -ge $H ]; then
        if vers_1080 "$f" "$out" && remplacer "$f" "$out" "$cible"; then
            echo "réduite   ${w}×${h} → ${W}×${H}  $nom"; reduit=$((reduit + 1))
        else
            echo "échec : $nom"; erreur=$((erreur + 1))
        fi
        continue
    fi

    entree=$f
    if [[ "$base" =~ ^[A-Za-z0-9_-]{15}$ ]]; then
        if curl -sf -A 'Mozilla/5.0' -o "$TMP/x.jpg" "https://pbs.twimg.com/media/$base?format=jpg&name=orig"; then
            read -r xw xh < <(magick identify -format '%w %h\n' "$TMP/x.jpg" 2>/dev/null | head -1)
            if [ -n "${xw:-}" ] && [ "$xw" -gt "$w" ]; then
                echo "original X plus grand : ${xw}×${xh}  $nom"
                entree="$TMP/x.jpg"; w=$xw; h=$xh
            fi
        fi
    fi

    if [ "$w" -ge $W ] && [ "$h" -ge $H ]; then
        if vers_1080 "$entree" "$out" && remplacer "$f" "$out" "$cible"; then
            echo "réduite   ${w}×${h} → ${W}×${H}  $nom"; reduit=$((reduit + 1))
        else
            echo "échec : $nom"; erreur=$((erreur + 1))
        fi
        continue
    fi

    if [ ! -x "$ESRGAN" ]; then
        echo "Real-ESRGAN absent ($ESRGAN) : $nom laissé en ${w}×${h}"; erreur=$((erreur + 1)); continue
    fi
    echo "agrandissement IA de $nom (${w}×${h})…"
    magick "${entree}[0]" -auto-orient "$TMP/entree.png"
    if (cd "$(dirname "$ESRGAN")" && ./realesrgan-ncnn-vulkan -i "$TMP/entree.png" -o "$TMP/x4.png" \
            -n realesrgan-x4plus -s 4 >/dev/null 2>&1) \
        && vers_1080 "$TMP/x4.png" "$out" && remplacer "$f" "$out" "$cible"; then
        echo "agrandie  ${w}×${h} → ${W}×${H}  $nom"; agrandi=$((agrandi + 1))
    else
        echo "échec de l'agrandissement : $nom (le pilote vulkan-intel est-il installé ?)"; erreur=$((erreur + 1))
    fi
    rm -f "$TMP/entree.png" "$TMP/x4.png" "$TMP/x.jpg"
done

echo
echo "déjà en 1080p : $ok · réduites : $reduit · agrandies : $agrandi · erreurs : $erreur"
[ $((reduit + agrandi)) -gt 0 ] && echo "Les anciennes versions sont dans la corbeille."
exit 0
