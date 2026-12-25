#!/usr/bin/env bash
# Range automatiquement dans ~/Téléchargements/<Dossier>/ tout fichier ou
# dossier dont le nom correspond à une règle (voir RULES). Le dossier cible est
# recréé à chaque fois s'il a été supprimé. Les téléchargements en cours
# (.part, .crdownload, .!qB...) sont ignorés puis rangés quand ils sont finis.
#
# Ajouter une règle : une ligne "motif-regex-insensible-à-la-casse|Dossier".

set -u

SRC="${XDG_DOWNLOAD_DIR:-$HOME/Téléchargements}"
RULES=(
  'south[ ._-]*park|South Park'
)
TEMP_RE='\.(part|crdownload|tmp|!qB|aria2|download)$'
STABLE_SECS=5
RESCAN_SECS=30   # filet de sécurité : un dossier fini ne génère pas d'évènement au 1er niveau

log() { printf '%s %s\n' "$(date '+%F %T')" "$*"; }

# Taille d'un fichier ou d'un dossier, pour détecter qu'il ne grossit plus.
size_of() { du -sb -- "$1" 2>/dev/null | cut -f1; }

# Vrai si un téléchargement est encore en cours : fichier temporaire dedans
# (qBittorrent .!qB, navigateurs .part/.crdownload...) ou taille qui bouge.
in_progress() {
  local path="$1"
  if [ -d "$path" ]; then
    find "$path" -type f \( -name '*.part' -o -name '*.crdownload' -o -name '*.!qB' \
      -o -name '*.tmp' -o -name '*.aria2' -o -name '*.download' \) -print -quit 2>/dev/null | grep -q . && return 0
  fi
  # Firefox crée d'abord un fichier VIDE au nom final et télécharge dans
  # « <nom>.<aléa>.<ext>.part » : ce faux fichier n'est pas le téléchargement.
  if [ -f "$path" ]; then
    [ -s "$path" ] || return 0
    local stem="${path%.*}"
    compgen -G "$stem".*.part >/dev/null 2>&1 && return 0
  fi
  local a b
  a="$(size_of "$path")"
  sleep "$STABLE_SECS"
  [ -e "$path" ] || return 1
  b="$(size_of "$path")"
  [ "$a" != "$b" ]
}

sort_one() {
  local path="$1" name dest_dir rule pat folder
  [ -e "$path" ] || return 0
  name="$(basename -- "$path")"
  [[ "$name" =~ $TEMP_RE ]] && return 0
  # Un .torrent est juste un jeton passé à qBittorrent : on ne le range pas,
  # sinon il « disparaît » de ~/Téléchargements juste après le clic.
  [[ "${name,,}" == *.torrent ]] && return 0
  [ "$(dirname -- "$path")" = "$SRC" ] || return 0

  for rule in "${RULES[@]}"; do
    pat="${rule%%|*}"; folder="${rule#*|}"
    printf '%s' "$name" | grep -Eiq -- "$pat" || continue
    # Ne pas ranger le dossier cible lui-même.
    [ "$name" = "$folder" ] && return 0

    # Téléchargement pas fini : on laisse tel quel, le rescan périodique
    # reviendra dessus (rien n'est déplacé tant qu'il reste du temporaire).
    in_progress "$path" && return 0
    [ -e "$path" ] || return 0

    dest_dir="$SRC/$folder"
    mkdir -p -- "$dest_dir" || return 0
    local target="$dest_dir/$name"
    if [ -e "$target" ]; then
      if [ ! -s "$target" ]; then
        rm -f -- "$target"        # ancien fichier vide (faux téléchargement)
      elif cmp -s -- "$path" "$target"; then
        log "DOUBLON identique déjà rangé, laissé en place : $name"
        return 0
      else
        local base="${name%.*}" ext="${name##*.}" n=2
        while [ -e "$dest_dir/$base ($n).$ext" ]; do n=$((n + 1)); done
        target="$dest_dir/$base ($n).$ext"
        log "NOM PRIS, fichier différent : rangé sous « $(basename "$target") »"
      fi
    fi
    # gio move garde les marques Thunar (vu / en cours) ; mv en secours.
    if gio move -- "$path" "$target" 2>/dev/null || mv -n -- "$path" "$target"; then
      log "RANGE $name -> $folder/"
    fi
    return 0
  done
}

scan() {
  local p
  shopt -s nullglob dotglob
  for p in "$SRC"/*; do sort_one "$p"; done
}

mkdir -p -- "$SRC"
scan
( while :; do sleep "$RESCAN_SECS"; scan; done ) &
# Événements du premier niveau seulement : un fichier fini (close_write), un
# fichier/dossier déplacé ou créé ici (moved_to, create pour les dossiers).
inotifywait -m -e close_write -e moved_to -e create --format '%w%f' -- "$SRC" 2>/dev/null \
  | while IFS= read -r p; do
      sort_one "$p" &
    done
