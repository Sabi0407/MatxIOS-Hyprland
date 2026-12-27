#!/usr/bin/env bash
# ile-deploy.sh — déploie des fichiers modifiés de l'île Quickshell en une commande, avec retour arrière automatique.
#   ile-deploy.sh DOSSIER [--delete fichier…]   copie DOSSIER (même arborescence que l'île) dans l'île, redémarre, vérifie
#   ile-deploy.sh restart                       redémarre seulement (flags.json modifié à la main, etc.)
#   ile-deploy.sh rollback                      remet la dernière sauvegarde (cache ile-deploy/)
# Étapes : qmllint des .qml préparés → sauvegarde des originaux → arrêt de l'île (jamais de rechargement à chaud : il casse
# l'agent polkit) → copie → relance par Hyprland → contrôle : une seule île, aucune erreur QML dans son journal.
# Si le contrôle échoue, les originaux sont remis et l'île relancée (code de sortie 1).
# L'écran de verrouillage (quickshell/lock) n'est jamais arrêté. Ne pas lancer pendant une authentification polkit.
set -u

ILE="$HOME/.config/quickshell/dynamique-island"
SAUV="${XDG_CACHE_HOME:-$HOME/.cache}/ile-deploy"
# ILE_ERREURS : remplace la liste (ex. sans « Binding loop » quand ces avertissements existent déjà dans la version en place ;
# comparer alors les avertissements avant/après à la main).
ERREURS="${ILE_ERREURS:-ERROR|is not a type|Cannot assign|Unable to assign|ReferenceError|TypeError|failed to load|Failed to load|is not installed|Cannot read property|Binding loop}"

die() { printf 'ile-deploy: %s\n' "$*" >&2; exit 2; }
say() { printf '%s\n' "$*"; }

# PID des îles (et copies orphelines) : tout quickshell sauf l'écran de verrouillage.
pids_ile() {
    local p
    for p in $(pgrep -x quickshell 2>/dev/null); do
        tr '\0' ' ' </proc/"$p"/cmdline 2>/dev/null | grep -q '/lock' && continue
        printf '%s\n' "$p"
    done
}

arreter() {
    local p i
    for p in $(pids_ile); do kill "$p" 2>/dev/null; done
    for i in $(seq 1 50); do [ -z "$(pids_ile)" ] && return 0; sleep 0.1; done
    for p in $(pids_ile); do kill -KILL "$p" 2>/dev/null; done
    sleep 0.5
}

lancer() { hyprctl eval "hl.dispatch(hl.dsp.exec_cmd(\"$ILE/launch.sh\"))" >/dev/null 2>&1 || return 1; }

# Nombre d'îles (propriétaires distincts des couches dynamique-island*).
nb_iles() {
    hyprctl layers -j 2>/dev/null | python3 -c '
import json, sys
try: d = json.load(sys.stdin)
except Exception: print(0); raise SystemExit
pids = set()
for v in d.values():
    for ls in v.get("levels", {}).values():
        for l in ls:
            if l.get("namespace", "").startswith("dynamique-island"): pids.add(l["pid"])
print(len(pids))'
}

# Attend l'île, laisse passer le démarrage, puis contrôle. Code 0 = tout va bien.
verifier() {
    local i n=0
    for i in $(seq 1 60); do
        n="$(nb_iles)"
        [ "$n" -ge 1 ] && break
        sleep 0.5
    done
    sleep 5
    n="$(nb_iles)"
    if [ "$n" != 1 ]; then say "✗ $n île(s) au lieu d'une"; return 1; fi
    local erreurs
    erreurs="$(timeout 10 qs -p "$ILE" log 2>/dev/null | grep -E "$ERREURS" | head -8)"
    if [ -n "$erreurs" ]; then say "✗ erreurs dans le journal de l'île :"; printf '%s\n' "$erreurs"; return 1; fi
    say "✓ une seule île, aucune erreur dans le journal (PID $(pids_ile | head -1))"
}

restaurer() {
    local bk="$1" f
    [ -d "$bk" ] || return 0
    (cd "$bk" && find . -type f ! -name '.nouveaux' -print0) | while IFS= read -r -d '' f; do
        mkdir -p "$ILE/$(dirname "$f")"; command cp -fp "$bk/$f" "$ILE/$f"
    done
    [ -f "$bk/.nouveaux" ] && while IFS= read -r f; do rm -f "$ILE/$f"; done <"$bk/.nouveaux"
}

derniere_sauvegarde() { ls -1d "$SAUV"/*/ 2>/dev/null | sort | tail -1; }

case "${1:-}" in
    "" | -h | --help) sed -n '2,10p' "$0"; exit 0 ;;
    restart)
        arreter; lancer || die "hyprctl indisponible"; verifier; exit $? ;;
    rollback)
        bk="$(derniere_sauvegarde)"; [ -n "$bk" ] || die "aucune sauvegarde"
        arreter; restaurer "$bk"; lancer; verifier; exit $? ;;
esac

stage="$1"; shift
[ -d "$stage" ] || die "dossier introuvable : $stage"
suppr=()
if [ "${1:-}" = "--delete" ]; then shift; suppr=("$@"); fi

mapfile -d '' fichiers < <(cd "$stage" && find . -type f -print0 | sort -z)
[ "${#fichiers[@]}" -gt 0 ] || [ "${#suppr[@]}" -gt 0 ] || die "rien à déployer"

# 1. Syntaxe : qmllint de Qt 6 (messages « [syntax] » seulement) sur une copie de l'île où les fichiers préparés
#    remplacent les vrais (les import relatifs « ../Singletons » doivent se résoudre) ; bash -n / py_compile pour les scripts.
#    Pas le qmllint du PATH : c'est celui de Qt 5, qui ne lit pas « pragma ComponentBehavior » ; et sans terminal, Qt
#    écrit dans le journal : QT_FORCE_STDERR_LOGGING ramène les messages ici (corrigé le 26/12/2026).
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
for d in "$ILE"/*/; do
    n="$(basename "$d")"
    if [ -d "$stage/$n" ]; then command cp -a "$d" "$tmp/$n"; else ln -s "$d" "$tmp/$n"; fi
done
for f in "$ILE"/*.qml; do ln -s "$f" "$tmp/$(basename "$f")"; done
mauvais=0
for f in "${fichiers[@]}"; do
    f="${f#./}"
    case "$f" in
        *.qml) mkdir -p "$tmp/$(dirname "$f")"; rm -f "$tmp/$f"; command cp -f "$stage/$f" "$tmp/$f"
               out="$(QT_FORCE_STDERR_LOGGING=1 /usr/lib/qt6/bin/qmllint "$tmp/$f" 2>&1 | grep -F '[syntax]' || true)"
               [ -n "$out" ] && { say "✗ $f"; say "$out"; mauvais=1; } ;;
        *.sh)  bash -n "$stage/$f" 2>/dev/null || { say "✗ $f (syntaxe shell)"; mauvais=1; } ;;
        *.py)  python3 -m py_compile "$stage/$f" 2>/dev/null || { say "✗ $f (syntaxe python)"; mauvais=1; } ;;
    esac
done
[ "$mauvais" = 0 ] || die "erreurs de syntaxe : rien n'a été touché"

# 2. Sauvegarde des originaux.
bk="$SAUV/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$bk"
for f in "${fichiers[@]}" "${suppr[@]}"; do
    f="${f#./}"
    if [ -e "$ILE/$f" ]; then mkdir -p "$bk/$(dirname "$f")"; command cp -p "$ILE/$f" "$bk/$f"; else printf '%s\n' "$f" >>"$bk/.nouveaux"; fi
done
# On ne garde que les 15 dernières sauvegardes.
ls -1d "$SAUV"/*/ 2>/dev/null | sort | head -n -15 | xargs -r rm -rf

# 3-4. Arrêt, copie, suppressions.
arreter
for f in "${fichiers[@]}"; do f="${f#./}"; mkdir -p "$ILE/$(dirname "$f")"; command cp -f "$stage/$f" "$ILE/$f"; done
for f in "${suppr[@]}"; do rm -f "$ILE/${f#./}"; done

# 5. Relance et contrôle ; retour arrière si ça échoue.
lancer || die "hyprctl indisponible (l'île est arrêtée)"
if verifier; then say "Sauvegarde : $bk"; exit 0; fi
say "↩ retour arrière"
arreter; restaurer "$bk"; lancer
verifier || say "⚠ l'île ne repart pas même avec les originaux : voir « qs -p $ILE log »"
exit 1
