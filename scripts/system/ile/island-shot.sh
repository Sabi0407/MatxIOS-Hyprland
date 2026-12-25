#!/usr/bin/env bash
# island-shot.sh — captures d'écran pilotées par l'île (Quickshell).
#
#   island-shot.sh annotate <fichier>               annotation (satty), réécrit le fichier
#   island-shot.sh blur <fichier>                   floute emails / IP / jetons détectés (OCR)
#   island-shot.sh post <fichier> [mode]            habillage « beau » des captures de fenêtre (flag shotBeautify : coins, liseré, ombre ; fond en option)
#   island-shot.sh pin <fichier>                    épingle la capture à l'écran (petite fenêtre flottante)
#   island-shot.sh text <fichier>                   texte lu sur une capture enregistrée -> presse-papier
#   island-shot.sh pick                             pipette : couleur hex -> presse-papier
#   island-shot.sh screen <écran>                   capture d'un écran entier (carte de choix de Mod+S)
#   island-shot.sh copy <fichier>                   recopie l'image dans le presse-papier
#   island-shot.sh delete <fichier>                 met la capture à la corbeille
#
# Après chaque capture (et après annotation / flou), l'état est publié dans
# $STATE_FILE ({path, ts, mon}) : l'île le surveille et affiche l'aperçu
# flottant (Copier / Annoter / Flouter / Supprimer) sur l'écran de la capture.
# Les captures elles-mêmes sont faites par HyprQuickShot (Super+S, bouton du dock) ; ce script ne fait que les retoucher.
set -u

STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
STATE_FILE="$STATE/island-shot.json"
FLAGS="$STATE/dynamique-island/flags.json"
COLORS="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/colors.json"
mkdir -p "$STATE"

# Réglage de l'île (Réglages › Captures), lu dans flags.json ; vide si absent.
flag(){ jq -r --arg k "$1" '.[$k] // empty' "$FLAGS" 2>/dev/null; }

notify(){ notify-send -a "Capture" -i camera-photo "$@" >/dev/null 2>&1 || true; }
focused_mon(){ hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused) | .name' | head -1; }

publish(){  # $1 = fichier
  jq -cn --arg p "$1" --arg m "$(focused_mon)" --arg t "$(date +%s%3N)" \
    '{path: $p, mon: $m, ts: $t}' >"$STATE_FILE.tmp" && mv -f "$STATE_FILE.tmp" "$STATE_FILE"
}

# Aperçu d'une image de l'HISTORIQUE du presse-papier (bouton « Prévisualiser ») : l'entrée cliphist est extraite dans un fichier
# temporaire (état de l'île, effacé après un jour) et affichée seule, au centre de l'écran, par le visualiseur de l'île
# (ipc imageView). Aucune annotation ; l'entrée de l'historique elle-même n'est jamais modifiée.
previewclip(){  # $1 = identifiant cliphist
  local id="$1" d="$STATE/dynamique-island/clip-preview" f
  [ -n "$id" ] || return 2
  mkdir -p "$d"; find "$d" -type f -mtime +1 -delete 2>/dev/null
  f="$d/presse-papier-$id.png"
  printf '%s\t\n' "$id" | cliphist decode >"$f" 2>/dev/null
  [ -s "$f" ] || { rm -f "$f"; notify "Capture introuvable" "Elle n'est plus dans l'historique"; return 1; }
  qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island imageView "$f" "$(focused_mon)" >/dev/null 2>&1
}

# Habillage « beau » (flag shotBeautify) : une capture de FENÊTRE reçoit des coins arrondis aux rayons de Hyprland, un liseré
# clair d'1 px et une ombre en deux couches (large et douce + contact serré), ce qui rend bien mieux dans un document.
# Fond optionnel : `bg=gradient` dans ~/.local/state/dynamique-island/shot-beau.conf pose la fenêtre sur un dégradé tiré de la
# palette (primary_container -> surface) avec une marge ; `bg=none` (défaut) laisse le fond transparent.
# Réécrit le fichier en place ; sans effet sur zone / écran.
post(){  # $1 = fichier  $2 = region|window|screen|…
  local f="$1" mode="${2:-}" W H r tmp bg m sig off PW PH c1 c2 conf="$STATE/dynamique-island/shot-beau.conf"
  [ -f "$f" ] || return 0
  [ "$mode" = window ] && [ "$(flag shotBeautify)" = true ] || return 0
  read -r W H <<<"$(magick identify -format '%w %h' "${f}[0]" 2>/dev/null)"
  [ -n "${W:-}" ] || return 0
  r="$(hyprctl getoption decoration:rounding -j 2>/dev/null | jq -r '.int // empty' 2>/dev/null)"
  case "$r" in ''|*[!0-9]*) r=12 ;; esac
  bg="$(sed -n 's/^bg=//p' "$conf" 2>/dev/null | head -1)"
  if [ "$bg" = gradient ]; then m=72; sig=4; off=16; else m=40; sig=3; off=12; fi
  PW=$((W + 2 * m)); PH=$((H + 2 * m))
  local base=(-size "${PW}x${PH}" xc:none)
  if [ "$bg" = gradient ]; then
    c1="$(jq -r '.primary_container // "#2d6cbe"' "$COLORS" 2>/dev/null)"; c2="$(jq -r '.surface // "#0a0a0a"' "$COLORS" 2>/dev/null)"
    base=(-size "${PW}x${PH}" xc: -sparse-color Barycentric "0,0 ${c1:-#2d6cbe} ${PW},${PH} ${c2:-#0a0a0a}")
  fi
  tmp="${f%.png}.beau.png"
  magick "$f" +repage -alpha set \
    \( -size "${W}x${H}" xc:none -fill white -draw "roundrectangle 0,0 $((W - 1)),$((H - 1)) $r,$r" \) -compose DstIn -composite \
    -compose over -fill none -stroke 'rgba(255,255,255,0.14)' -strokewidth 1 -draw "roundrectangle 0.5,0.5 $((W - 1)).5,$((H - 1)).5 $r,$r" +stroke \
    -bordercolor none -border "${m}x${m}" +repage -write mpr:win +delete \
    "${base[@]}" \
    \( mpr:win -background black -alpha shape -resize 25% -blur "0x${sig}" -resize "${PW}x${PH}!" -roll "+0+${off}" -channel A -evaluate multiply 0.50 +channel \) -compose over -composite \
    \( mpr:win -background black -alpha shape -blur 0x1.5 -roll +0+3 -channel A -evaluate multiply 0.45 +channel \) -compose over -composite \
    mpr:win -compose over -composite \
    -depth 8 -define png:compression-level=1 "$tmp" 2>/dev/null \
    && mv -f "$tmp" "$f" || rm -f "$tmp"
}

# Épingle la capture : petite fenêtre flottante (ShotPin.qml), déplaçable, qui reste au-dessus de tout.
pin(){  # $1 = fichier
  [ -f "${1:-}" ] || exit 1
  SHOTPIN_PATH="$1" SHOTPIN_MON="$(focused_mon)" SHOTPIN_OFF="$((RANDOM % 60))" setsid quickshell -p "$HOME/.config/quickshell/capture/ShotPin.qml" >/dev/null 2>&1 &
}

# Configuration de satty aux couleurs de l'île : palette d'accent, outil de départ choisi dans Réglages › Captures,
# coins arrondis. Régénérée à chaque ouverture (la palette suit le fond d'écran).
satty_conf(){
  local conf="$STATE/dynamique-island/satty.toml" tool acc
  tool="$(flag shotTool)"; tool="${tool:-arrow}"
  acc="$(jq -r '.primary // "#a5caf4"' "$COLORS" 2>/dev/null)"; acc="${acc:-#a5caf4}"
  cat >"$conf" <<EOF
[general]
initial-tool = "$tool"
corner-roundness = 12
default-round-caps = true
brush-smooth-history-size = 8
primary-highlighter = "block"

[style]
color = 2

[font]
family = "JetBrainsMono Nerd Font Propo"
style = "Bold"

[color-palette]
palette = ["${acc}ff", "#f2545bff", "#ffb703ff", "#4fd18bff", "#e6e6e9ff", "#0a0a0aff"]
custom = ["${acc}", "#f2545b", "#ffb703", "#4fd18b", "#e6e6e9", "#0a0a0a"]
EOF
  printf '%s' "$conf"
}

annotate(){
  local f="$1" conf
  [ -f "$f" ] || exit 1
  conf="$(satty_conf)"
  satty --config "$conf" --filename "$f" --output-filename "$f" --copy-command "/home/your-user/.config/quickshell/dynamique-island/scripts/shot-copy.sh" \
        --early-exit --actions-on-enter save-to-file,save-to-clipboard,exit \
        --disable-notifications >/dev/null 2>&1
  publish "$f"
}

# Floute les mots qui ressemblent à des données sensibles : adresses mail,
# IPv4, IPv6, adresses MAC, longues suites type jeton/clé (>= 20 caractères
# alphanumériques), et le mot qui suit "password" / "mot de passe" / "token".
blur(){
  local f="$1" tsv out boxes rc
  [ -f "$f" ] || exit 1
  # Lecture renforcée (ocr.py : image agrandie, contrastée, plusieurs variantes) + texte épars : rater un mot sensible = fuite.
  tsv="$("$HOME/.config/Scripts/system/ile/ocr.py" tsv "$f" 2>/dev/null)"; rc=$?
  [ "$rc" -ne 2 ] || { notify "OCR indisponible" "Installe tesseract-data-fra et tesseract-data-eng"; exit 1; }
  boxes="$(awk -F'\t' '
    NR > 1 && $12 != "" {
      w = $12; lw = tolower(w); hit = 0
      if (w ~ /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/) hit = 1
      if (w ~ /^[^0-9]*([0-9]{1,3}\.){3}[0-9]{1,3}/) hit = 1
      if (w ~ /([0-9a-fA-F]{1,4}:){3,}[0-9a-fA-F]{0,4}/) hit = 1
      if (w ~ /([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}/) hit = 1
      if (length(w) >= 20 && w ~ /[0-9]/ && w ~ /[A-Za-z]/) hit = 1
      if (prev) { hit = 1; prev = 0 }
      if (lw ~ /^(password|passwd|mdp|token|secret|clé|key)[:=]?$/) prev = 1
      if (hit) printf "%d,%d,%d,%d\n", $7, $8, $9, $10
    }' <<<"$tsv")"
  if [ -z "$boxes" ]; then
    notify "Rien de sensible détecté" "Aucun email, IP ou jeton reconnu sur la capture"
    exit 0
  fi
  out="${f%.png}-flou.png"
  local args=() x y w h n=0
  while IFS=, read -r x y w h; do
    args+=( \( -clone 0 -crop "$((w + 8))x$((h + 6))+$((x < 4 ? 0 : x - 4))+$((y < 3 ? 0 : y - 3))" +repage -scale 8% -scale 1250% \)
            -geometry "+$((x - 4))+$((y - 3))" -composite )
    n=$((n + 1))
  done <<<"$boxes"
  # +repage : les captures recadrées gardaient le décalage de l'écran
  # (page=1920x1080+X+Y) et les découpes tombaient hors de l'image.
  magick "$f" +repage "${args[@]}" "$out" 2>/dev/null || { notify "Échec du floutage"; exit 1; }
  "/home/your-user/.config/quickshell/dynamique-island/scripts/shot-copy.sh" --type image/png <"$out"
  notify "Capture floutée" "$n zone(s) masquée(s) · copiée dans le presse-papier"
  publish "$out"
}

ocrfile(){  # $1 = capture déjà enregistrée : texte lu copié dans le presse-papier
  local txt n rc
  [ -f "${1:-}" ] || exit 1
  # ocr.py : niveaux de gris, remise à l'endroit, agrandissement, 3 variantes lues en parallèle, la plus sûre gardée.
  txt="$("$HOME/.config/Scripts/system/ile/ocr.py" text "$1" 2>/dev/null)"; rc=$?
  [ "$rc" -ne 2 ] || { notify "OCR indisponible" "Installe tesseract-data-fra et tesseract-data-eng"; exit 1; }
  if [ -z "$txt" ]; then notify "Aucun texte reconnu"; exit 0; fi
  printf '%s' "$txt" | wl-copy
  n=$(printf '%s' "$txt" | wc -w)
  notify "Texte copié" "$n mot(s) · $(printf '%s' "$txt" | head -c 120)"
}

pick(){
  local c
  c="$(hyprpicker -a -f hex 2>/dev/null | tail -1)"
  [ -n "$c" ] && notify "Couleur copiée" "$c"
}

# Écran entier choisi dans la carte de Mod+S : même dossier, même nom et même aperçu que HyprQuickShot.
screen(){  # $1 = nom de la sortie (eDP-1, HDMI-A-1…)
  [ -n "${1:-}" ] || exit 2
  local pics dir f opts=(-o "$1")
  pics="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")"
  dir="${HYPRQUICKSHOT_OUTDIR:-$pics/Screenshots/$(date +%d-%m-%Y)}"
  mkdir -p "$dir"
  f="$dir/capture-$(date +%d-%m-%Y_%H-%M-%S).png"
  [ "$(flag shotCursor)" = true ] && opts+=(-c)
  grim "${opts[@]}" "$f" || { notify "Échec de la capture"; exit 1; }
  "$HOME/.config/quickshell/dynamique-island/scripts/shot-copy.sh" --type image/png <"$f" || true
  wl-copy --primary --type image/png <"$f" || true
  publish "$f"
}

case "${1:-}" in
  screen)   screen "${2:-}" ;;
  annotate) annotate "${2:-}" ;;
  blur)     blur "${2:-}" ;;
  text)     ocrfile "${2:-}" ;;
  pick)     pick ;;
  post)     post "${2:-}" "${3:-}" ;;
  pin)      pin "${2:-}" ;;
  previewclip) previewclip "${2:-}" ;;
  copy)     [ -f "${2:-}" ] && "/home/your-user/.config/quickshell/dynamique-island/scripts/shot-copy.sh" --type image/png <"$2" && notify "Image copiée" ;;
  delete)   [ -f "${2:-}" ] && gio trash -- "$2" && notify "Capture mise à la corbeille" ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
