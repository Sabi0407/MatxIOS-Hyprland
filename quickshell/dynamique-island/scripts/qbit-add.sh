#!/usr/bin/env bash
# Ajoute un magnet / une URL .torrent à qBittorrent (CT 103) avec une catégorie.
#   qbit-add.sh <catégorie> <magnet|url>   → imprime ok | noenv | auth | unreachable | fail
#   qbit-add.sh --setup                    → crée le fichier d'identifiants (read -s, chmod 600)
# Identifiants : ~/.local/state/dynamique-island/qbittorrent.env (QB_URL, QB_USER, QB_PASS).
set -u
ENV="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/qbittorrent.env"

if [ "${1:-}" = "--setup" ]; then
  mkdir -p "$(dirname "$ENV")"
  read -rp "URL de qBittorrent [http://192.0.2.40:8080] : " url
  read -rp "Utilisateur : " user
  read -rsp "Mot de passe : " pass; echo
  umask 077
  printf 'QB_URL=%q\nQB_USER=%q\nQB_PASS=%q\n' "${url:-http://192.0.2.40:8080}" "$user" "$pass" > "$ENV"
  echo "Écrit dans $ENV"
  exit 0
fi

cat="${1:-}"; link="${2:-}"
[ -r "$ENV" ] || { echo noenv; exit 0; }
# shellcheck disable=SC1090
. "$ENV"
[ -n "${QB_USER:-}" ] && [ -n "${QB_PASS:-}" ] || { echo noenv; exit 0; }
base="${QB_URL:-http://192.0.2.40:8080}"

jar=$(mktemp); trap 'rm -f "$jar"' EXIT
res=$(curl -sS -m 8 -c "$jar" --data-urlencode "username=$QB_USER" --data-urlencode "password=$QB_PASS" \
      "$base/api/v2/auth/login" 2>/dev/null) || { echo unreachable; exit 0; }
[ "$res" = "Ok." ] || { echo auth; exit 0; }

# Catégorie créée si besoin (409 si elle existe déjà : sans conséquence).
[ -n "$cat" ] && curl -sS -m 8 -b "$jar" --data-urlencode "category=$cat" "$base/api/v2/torrents/createCategory" >/dev/null 2>&1

res=$(curl -sS -m 15 -b "$jar" --data-urlencode "urls=$link" --data-urlencode "category=$cat" \
      "$base/api/v2/torrents/add" 2>/dev/null) || { echo unreachable; exit 0; }
[ "$res" = "Ok." ] && echo ok || echo fail
