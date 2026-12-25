#!/usr/bin/env bash
# Nettoyage systeme/caches.

# -E : les traps ERR sont héritées par les fonctions et sous-shells.
# -e : indispensable ici — ce script fait des « rm -rf », une erreur en amont
#      ne doit pas le laisser poursuivre sur un état incohérent.
set -Eeuo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_status() { echo -e "${BLUE}[INFO]${NC} $1"; }
print_success() { echo -e "${GREEN}[OK]${NC} $1"; }
print_warning() { echo -e "${YELLOW}[ATTENTION]${NC} $1"; }
print_error() { echo -e "${RED}[ERREUR]${NC} $1"; }

usage() {
  cat <<'EOF'
Usage: cleanup-system.sh [options]

Options:
  -a, --auto                Execute toutes les etapes sans confirmation.
  -n, --dry-run             Simulation uniquement (aucune suppression).
      --keep-pacman N       Garde N versions dans le cache pacman (defaut: 2).
      --journal-days N      Garde N jours de logs journal (defaut: 7).
      --no-user-cache       Ignore le nettoyage de ~/.cache.
      --help, -h            Affiche cette aide.
EOF
}

AUTO_MODE=false
DRY_RUN=false
KEEP_PACMAN=2
JOURNAL_DAYS=7
SKIP_USER_CACHE=false
TOTAL_FREED_ACC=0
SUDO_READY=false

# ~/.cache/dynamique-island contient la palette générée (colors.json, gtk-colors.css, gtk4-colors.css…) :
# la vider casse les couleurs de l'île et de GTK jusqu'au prochain changement de fond d'écran.
# ~/.cache/wal : Pywalfox y lit colors.json (sans lui, « Could not read colors » et Firefox garde un thème périmé).
declare -a USER_CACHE_EXCLUDES=(dynamique-island wal)

while [[ $# -gt 0 ]]; do
  case "$1" in
    --auto|-a) AUTO_MODE=true; shift ;;
    --dry-run|-n) DRY_RUN=true; shift ;;
    --keep-pacman)
      [[ $# -ge 2 ]] || { print_error "Valeur manquante pour --keep-pacman"; exit 1; }
      KEEP_PACMAN="$2"
      shift 2
      ;;
    --journal-days)
      [[ $# -ge 2 ]] || { print_error "Valeur manquante pour --journal-days"; exit 1; }
      JOURNAL_DAYS="$2"
      shift 2
      ;;
    --no-user-cache) SKIP_USER_CACHE=true; shift ;;
    --help|-h) usage; exit 0 ;;
    *)
      print_error "Option inconnue : $1"
      usage
      exit 1
      ;;
  esac
done

if ! [[ "$KEEP_PACMAN" =~ ^[0-9]+$ ]]; then
  print_error "--keep-pacman doit etre un entier >= 0"
  exit 1
fi
if ! [[ "$JOURNAL_DAYS" =~ ^[0-9]+$ ]] || (( JOURNAL_DAYS < 1 )); then
  print_error "--journal-days doit etre un entier >= 1"
  exit 1
fi

acquire_lock() {
  if ! command -v flock >/dev/null 2>&1; then
    return 0
  fi
  local lock_file="${XDG_RUNTIME_DIR:-/tmp}/cleanup-system.lock"
  exec 9>"$lock_file"
  if ! flock -n 9; then
    print_error "Un nettoyage est deja en cours (lock: $lock_file)."
    exit 1
  fi
}

confirm() {
  local question="$1"
  if "$AUTO_MODE"; then
    return 0
  fi
  read -r -p "$question (o/N) " reply
  [[ "$reply" =~ ^[OoYy]$ ]]
}

human_bytes() {
  local bytes="${1:-0}"
  # Evite les erreurs numfmt si une sortie non numerique s'est glissee
  # (ex: message info/sudo capture via substitution de commande).
  if [[ ! "$bytes" =~ ^[0-9]+$ ]]; then
    bytes="$(printf '%s' "$bytes" | awk 'match($0, /[0-9]+/) { print substr($0, RSTART, RLENGTH); exit }')"
    [[ "$bytes" =~ ^[0-9]+$ ]] || bytes=0
  fi
  if command -v numfmt >/dev/null 2>&1; then
    numfmt --to=iec --suffix=B "$bytes"
  else
    echo "${bytes}B"
  fi
}

dir_bytes() {
  local path="$1"
  local mode="${2:-user}" # user|sudo
  local out

  if [[ ! -e "$path" ]]; then
    echo 0
    return 0
  fi

  if [[ "$mode" == "sudo" ]]; then
    if "$DRY_RUN"; then
      out="$(sudo -n du -sb "$path" 2>/dev/null || du -sb "$path" 2>/dev/null || true)"
    else
      ensure_sudo
      out="$(sudo du -sb "$path" 2>/dev/null || true)"
    fi
  else
    out="$(du -sb "$path" 2>/dev/null || true)"
  fi

  out="$(awk 'NR==1 {print $1}' <<<"$out")"
  if [[ "$out" =~ ^[0-9]+$ ]]; then
    echo "$out"
  else
    echo 0
  fi
}

run_step() {
  local label="$1"
  local before="$2"
  local after="$3"
  local delta=0

  if (( before > after )); then
    delta=$((before - after))
  fi

  if (( delta > 0 )); then
    TOTAL_FREED_ACC=$((TOTAL_FREED_ACC + delta))
    print_success "${label} -> libere $(human_bytes "$delta")"
  else
    if "$DRY_RUN"; then
      print_status "${label} -> simulation terminee"
    else
      print_status "${label} -> rien a liberer"
    fi
  fi
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    print_error "Commande introuvable: $cmd"
    exit 1
  fi
}

run_cmd() {
  local cmd=("$@")
  if "$DRY_RUN"; then
    print_status "[dry-run] ${cmd[*]}"
    return 0
  fi
  "${cmd[@]}"
}

ensure_sudo() {
  if "$DRY_RUN"; then
    return 0
  fi
  if "$SUDO_READY"; then
    return 0
  fi
  # Important: stderr pour ne jamais polluer une valeur capturee via $(...)
  print_status "Authentification sudo..." >&2
  if ! sudo -v; then
    print_error "Echec authentification sudo."
    exit 1
  fi
  SUDO_READY=true
}

run_sudo_cmd() {
  ensure_sudo
  local cmd=("$@")
  if "$DRY_RUN"; then
    print_status "[dry-run] sudo ${cmd[*]}"
    return 0
  fi
  sudo "${cmd[@]}"
}

clean_dir_contents_user() {
  local dir="$1"
  [[ -d "$dir" ]] || return 0
  run_cmd find "$dir" -mindepth 1 -delete >/dev/null 2>&1 || true
}

clean_dir_contents_sudo() {
  local dir="$1"
  [[ -d "$dir" ]] || return 0
  run_sudo_cmd find "$dir" -mindepth 1 -delete >/dev/null 2>&1 || true
}

clean_user_cache_with_excludes() {
  local cache_dir="$1"
  [[ -d "$cache_dir" ]] || return 0

  local entry base skip
  shopt -s dotglob nullglob
  for entry in "$cache_dir"/*; do
    base="$(basename "$entry")"
    skip=false
    for keep in "${USER_CACHE_EXCLUDES[@]}"; do
      if [[ "$base" == "$keep" ]]; then
        skip=true
        break
      fi
    done
    if "$skip"; then
      continue
    fi
    if "$DRY_RUN"; then
      print_status "[dry-run] rm -rf -- $entry"
    else
      rm -rf -- "$entry" 2>/dev/null || true
    fi
  done
  shopt -u dotglob nullglob
}

sum_dirs_bytes() {
  local mode="$1"
  shift
  local total=0
  local d
  for d in "$@"; do
    total=$((total + $(dir_bytes "$d" "$mode")))
  done
  echo "$total"
}

preflight() {
  require_cmd pacman
  require_cmd du
  require_cmd awk
  require_cmd df
}

print_header() {
  echo "Nettoyage du systeme"
  echo "===================="
  print_status "Mode auto: $AUTO_MODE"
  print_status "Mode dry-run: $DRY_RUN"
  print_status "Pacman garde: $KEEP_PACMAN version(s)"
  print_status "Journal conserve: $JOURNAL_DAYS jour(s)"
}

step_orphans() {
  print_status "Recherche des paquets orphelins..."
  mapfile -t ORPHANS < <(pacman -Qtdq 2>/dev/null || true)

  if (( ${#ORPHANS[@]} == 0 )); then
    print_success "Aucun paquet orphelin."
    echo
    return 0
  fi

  printf '%s\n' "${ORPHANS[@]}"
  if confirm "Supprimer les paquets orphelins ?"; then
    print_status "Suppression des paquets orphelins..."
    if "$AUTO_MODE"; then
      run_sudo_cmd pacman -Rns --noconfirm "${ORPHANS[@]}" || print_warning "Suppression partielle des orphelins."
    else
      run_sudo_cmd pacman -Rns "${ORPHANS[@]}" || print_warning "Suppression partielle des orphelins."
    fi
  else
    print_warning "Suppression des orphelins ignoree."
  fi
  echo
}

step_pacman_cache() {
  local pacman_cache="/var/cache/pacman/pkg"
  local before after
  before="$(dir_bytes "$pacman_cache" "sudo")"
  print_status "Cache pacman avant: $(human_bytes "$before")"
  if confirm "Nettoyer le cache pacman (garde ${KEEP_PACMAN} versions) ?"; then
    if command -v paccache >/dev/null 2>&1; then
      run_sudo_cmd paccache -rk"$KEEP_PACMAN" >/dev/null 2>&1 || true
      run_sudo_cmd paccache -ruk0 >/dev/null 2>&1 || true
    else
      print_warning "paccache introuvable, etape ignoree."
    fi
  fi
  after="$(dir_bytes "$pacman_cache" "sudo")"
  run_step "Cache pacman" "$before" "$after"
  echo
}

step_yay_cache() {
  local yay_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/yay"
  local before after
  before="$(dir_bytes "$yay_cache_dir")"
  print_status "Cache yay avant: $(human_bytes "$before")"
  if command -v yay >/dev/null 2>&1; then
    if confirm "Nettoyer le cache yay ?"; then
      clean_dir_contents_user "$yay_cache_dir"
    fi
  else
    print_warning "yay non installe."
  fi
  after="$(dir_bytes "$yay_cache_dir")"
  run_step "Cache yay" "$before" "$after"
  echo
}

step_user_cache() {
  local user_cache="${XDG_CACHE_HOME:-$HOME/.cache}"
  local before after

  if "$SKIP_USER_CACHE"; then
    print_status "Nettoyage ~/.cache ignore (--no-user-cache)."
    echo
    return 0
  fi

  before="$(dir_bytes "$user_cache")"
  print_status "Cache utilisateur avant: $(human_bytes "$before")"
  print_status "Exclusions ~/.cache: ${USER_CACHE_EXCLUDES[*]}"
  if confirm "Vider ~/.cache (hors exclusions) ?"; then
    clean_user_cache_with_excludes "$user_cache"
  fi
  after="$(dir_bytes "$user_cache")"
  run_step "Cache utilisateur" "$before" "$after"
  echo
}

step_secondary_caches() {
  local -a dirs=(/var/cache/man /var/cache/hyprpm /var/cache/swcatalog)
  local before after d
  before="$(sum_dirs_bytes "sudo" "${dirs[@]}")"
  print_status "Caches systeme secondaires avant: $(human_bytes "$before")"
  if confirm "Nettoyer /var/cache/man, /var/cache/hyprpm, /var/cache/swcatalog ?"; then
    for d in "${dirs[@]}"; do
      clean_dir_contents_sudo "$d"
    done
  fi
  after="$(sum_dirs_bytes "sudo" "${dirs[@]}")"
  run_step "Caches systeme secondaires" "$before" "$after"
  echo
}

step_journal() {
  local journal_dir="/var/log/journal"
  local before after
  before="$(dir_bytes "$journal_dir" "sudo")"
  print_status "Logs journal avant: $(human_bytes "$before")"
  if confirm "Nettoyer les logs journal > ${JOURNAL_DAYS} jours ?"; then
    if command -v journalctl >/dev/null 2>&1; then
      run_sudo_cmd journalctl --vacuum-time="${JOURNAL_DAYS}d" >/dev/null 2>&1 || true
    else
      print_warning "journalctl introuvable, etape ignoree."
    fi
  fi
  after="$(dir_bytes "$journal_dir" "sudo")"
  run_step "Logs journal" "$before" "$after"
  echo
}

print_footer() {
  print_success "Nettoyage termine."
  print_status "Espace libere total (somme des etapes): $(human_bytes "$TOTAL_FREED_ACC")"
  print_status "Espace libre actuel:"
  df -h / "$HOME" | awk 'NR==1 || !seen[$1]++'
}

main() {
  acquire_lock
  preflight
  print_header
  step_orphans
  step_pacman_cache
  step_yay_cache
  step_user_cache
  step_secondary_caches
  step_journal
  print_footer
}

main "$@"
