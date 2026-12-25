#!/usr/bin/env bash
# banc.sh — banc d'essai de l'île : voir un élément se recharger en direct, sans toucher à l'île réelle.
#   banc.sh <Composant|scène>   copie neuve de l'île + fenêtre du banc sur cet élément ; retoucher les fichiers DE LA COPIE
#                                (chemin affiché) : le banc se recharge à chaque enregistrement
#   banc.sh appliquer           envoie les fichiers retouchés dans la copie vers l'île réelle (ile-deploy.sh : un seul
#                                redémarrage, retour arrière automatique si erreur)
#   banc.sh fermer              ferme la fenêtre du banc (la copie et ses retouches restent sur le disque)
#   banc.sh liste               éléments que le banc accepte, et scènes d'exemple
#   banc.sh journal             dernières lignes du journal du banc (erreurs QML)
#   banc.sh nettoyer            supprime les anciennes copies (sauf la copie en cours)
# Garde-fou (verif.py) : un élément qui démarrerait en double un service actif de l'île (polkit, notifications, filtre de
# nuit, écrans…) est refusé. Dans le banc, les boutons qui lancent des commandes agissent pour de vrai.
set -u

ILE="$HOME/.config/quickshell/dynamique-island"
BANC="$HOME/.config/quickshell/banc"
RACINE="${XDG_CACHE_HOME:-$HOME/.cache}/banc-ile"
ACTUEL="$RACINE/actuel"
DEPLOY="${BANC_DEPLOY:-$HOME/.config/Scripts/system/ile/ile-deploy.sh}"   # BANC_DEPLOY : seulement pour tester banc.sh
BOUCHONS=$(cd "$BANC/bouchons" && ls *.qml)

die() { printf 'banc : %s\n' "$*" >&2; exit 2; }
copie_actuelle() { [ -f "$ACTUEL" ] && cat "$ACTUEL"; }
pids_banc() { local c; c=$(copie_actuelle) || return 1; [ -n "$c" ] && pgrep -f "quickshell -p $c/banc.qml"; }

# Fichiers de l'île retouchés dans la copie, d'après l'empreinte prise à sa création (fichiers du banc et bouchons exclus).
# Sortie : « M chemin » (modifié), « A chemin » (ajouté), « D chemin » (supprimé).
retouches() {
    local c="$1"
    python3 -I - "$c" "$BOUCHONS" <<'PY'
import hashlib, os, sys
c, bouchons = sys.argv[1], set(sys.argv[2].split())
exclus = lambda r: r == "banc.qml" or r.startswith("banc-scenes/") or "__pycache__" in r or r in {"Singletons/" + b for b in bouchons}
avant = {}
for l in open(os.path.join(c + ".empreinte"), encoding="utf-8"):
    h, r = l.rstrip("\n").split("  ", 1)
    avant[r] = h
maintenant = {}
for d, _, fs in os.walk(c):
    for f in fs:
        p = os.path.join(d, f)
        r = os.path.relpath(p, c)
        if not exclus(r):
            maintenant[r] = hashlib.sha256(open(p, "rb").read()).hexdigest()
for r in sorted(set(avant) | set(maintenant)):
    if exclus(r):
        continue
    if r not in maintenant:
        print("D " + r)
    elif r not in avant:
        print("A " + r)
    elif avant[r] != maintenant[r]:
        print("M " + r)
PY
}

empreinte() {
    local c="$1"
    (cd "$c" && find . -type f ! -path '*/__pycache__/*' -printf '%P\n' | sort | while IFS= read -r r; do
        printf '%s  %s\n' "$(sha256sum "$r" | cut -d' ' -f1)" "$r"; done) > "$c.empreinte"
}

ouvrir() {
    local nom="$1" rel src c etat
    if [ -f "$BANC/scenes/$nom.qml" ]; then
        rel="banc-scenes/Scene_${nom//[^A-Za-z0-9_]/_}.qml"; src="$BANC/scenes/$nom.qml"
    elif [ -f "$ILE/components/$nom.qml" ]; then
        rel="components/$nom.qml"; src="$ILE/components/$nom.qml"
    elif [ -f "$ILE/surfaces/$nom.qml" ]; then
        rel="surfaces/$nom.qml"; src="$ILE/surfaces/$nom.qml"
    else
        die "« $nom » introuvable (ni scène, ni composant, ni surface). Voir : banc.sh liste"
    fi
    python3 -I "$BANC/verif.py" "$ILE" "$src" || exit 1
    if [ -n "$(pids_banc)" ]; then
        die "un banc est déjà ouvert ($(copie_actuelle)). « banc.sh fermer » d'abord, ou « banc.sh appliquer »."
    fi
    c=$(copie_actuelle)
    if [ -n "$c" ] && [ -d "$c" ] && [ -n "$(retouches "$c")" ]; then
        printf 'Note : la copie précédente a des retouches non appliquées (elles restent dans %s) :\n' "$c"
        retouches "$c" | sed 's/^/  /'
    fi
    mkdir -p "$RACINE"
    c=$(mktemp -d -p "$RACINE" copie.XXXX)
    command cp -a "$ILE/." "$c/" || die "copie de l'île impossible"
    for b in $BOUCHONS; do command cp -f "$BANC/bouchons/$b" "$c/Singletons/$b"; done
    command cp -f "$BANC/banc.qml" "$c/banc.qml"
    # Scènes copiées sous un nom de type (Scene_<nom>.qml) et élément testé écrit à la place de __CIBLE__ dans banc.qml, qui
    # importe lui-même components/, surfaces/ et banc-scenes/ : Quickshell ne surveille que ce qu'il trouve en suivant les
    # `import` depuis banc.qml (sinon pas de rechargement à l'enregistrement).
    mkdir -p "$c/banc-scenes"
    for f in "$BANC/scenes/"*.qml; do
        [ -f "$f" ] || continue
        n=$(basename "$f" .qml); n="Scene_${n//[^A-Za-z0-9_]/_}"
        command cp -f "$f" "$c/banc-scenes/$n.qml"
        printf '%s %s.qml\n' "$n" "$n" >> "$c/banc-scenes/qmldir"
    done
    local type="$nom"; [ "${rel%%/*}" = "banc-scenes" ] && type="Scene_${nom//[^A-Za-z0-9_]/_}"
    sed -i "s/__CIBLE__/$type/" "$c/banc.qml"
    empreinte "$c"
    # État séparé : le banc lit et écrit ses réglages (style, groupes pliés) dans une copie, jamais dans l'état de l'île.
    etat="$c.etat"
    mkdir -p "$etat/dynamique-island"
    for f in flags.json reglages-folds.json wallpaper-show.json; do
        [ -f "$HOME/.local/state/dynamique-island/$f" ] && command cp -f "$HOME/.local/state/dynamique-island/$f" "$etat/dynamique-island/"
    done
    [ -f "$HOME/.local/state/dynamique-island-wallpaper" ] && command cp -f "$HOME/.local/state/dynamique-island-wallpaper" "$etat/"
    printf '%s\n' "$c" > "$ACTUEL"
    BANC_CIBLE="$rel" XDG_STATE_HOME="$etat" setsid -f quickshell -p "$c/banc.qml" >"$c.log" 2>&1 </dev/null
    # Prêt seulement une fois la configuration chargée, plus un instant : une retouche faite avant que Quickshell ait posé
    # sa surveillance des fichiers n'est pas vue (le banc ne se rechargerait qu'après une retouche de banc.qml).
    local i
    for i in $(seq 1 40); do
        grep -q 'Configuration Loaded\|Failed to load configuration' "$c.log" 2>/dev/null && break
        [ -n "$(pids_banc)" ] || break
        sleep 0.25
    done
    sleep 1
    [ -n "$(pids_banc)" ] || { tail -n 15 "$c.log" >&2; die "le banc ne s'est pas lancé (journal ci-dessus)"; }
    grep -q 'Failed to load configuration' "$c.log" && { sed 's/\x1b\[[0-9;]*m//g' "$c.log" | grep -A6 'Failed to load' >&2; die "erreur QML au chargement (ci-dessus)"; }
    printf 'Banc ouvert sur %s.\n' "$rel"
    printf 'Fichier à retoucher : %s\n' "$c/$rel"
    [ "${rel%%/*}" = "banc-scenes" ] && printf '(scène d'"'"'exemple ; les composants qu'"'"'elle montre sont dans %s/components/)\n' "$c"
    printf 'Chaque enregistrement recharge le banc. Ensuite : banc.sh appliquer   (ou banc.sh fermer)\n'
}

appliquer() {
    local c dep f liste suppr=()
    c=$(copie_actuelle); [ -n "$c" ] && [ -d "$c" ] || die "aucune copie en cours"
    liste=$(retouches "$c")
    [ -n "$liste" ] || { echo "Rien à appliquer : aucune retouche dans la copie."; return 0; }
    # Conflit : un fichier retouché a aussi changé dans l'île depuis la création de la copie.
    while read -r k f; do
        [ "$k" = "A" ] && continue
        h=$(awk -v f="$f" '{ if (substr($0, index($0, "  ") + 2) == f) { print $1; exit } }' "$c.empreinte")
        if [ -f "$ILE/$f" ] && [ "$(sha256sum "$ILE/$f" | cut -d' ' -f1)" != "$h" ]; then
            die "$f a changé dans l'île depuis l'ouverture du banc : rien n'est appliqué (reprendre la retouche dans une copie neuve)"
        fi
    done <<< "$liste"
    echo "Retouches à appliquer :"; printf '%s\n' "$liste" | sed 's/^/  /'
    dep=$(mktemp -d -p "$RACINE" appliquer.XXXX)
    while read -r k f; do
        case "$k" in
            M|A) mkdir -p "$dep/$(dirname "$f")"; command cp -f "$c/$f" "$dep/$f" ;;
            D) suppr+=("$f") ;;
        esac
    done <<< "$liste"
    fermer quiet
    if [ "${#suppr[@]}" -gt 0 ]; then
        "$DEPLOY" "$dep" --delete "${suppr[@]}"
    else
        "$DEPLOY" "$dep"
    fi
    local r=$?
    # Appliqué : la copie devient la nouvelle référence (une 2e application n'enverrait rien de plus).
    [ $r -eq 0 ] && empreinte "$c"
    return $r
}

fermer() {
    local p c; p=$(pids_banc); c=$(copie_actuelle)
    if [ -n "$p" ]; then kill $p 2>/dev/null; [ "${1:-}" = quiet ] || echo "Banc fermé (copie gardée : $c)."
    else [ "${1:-}" = quiet ] || echo "Aucun banc ouvert."; fi
    # La surveillance des fichiers du banc (inotifywait) survit à l'arrêt de Quickshell : on l'arrête aussi.
    [ -n "$c" ] && pkill -f "inotifywait .*$c" 2>/dev/null
    return 0
}

case "${1:-}" in
    ""|-h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//' ;;
    liste)
        python3 -I "$BANC/verif.py" "$ILE" --tout
        printf '\nScènes d'"'"'exemple : %s\n' "$(cd "$BANC/scenes" && ls *.qml 2>/dev/null | sed 's/\.qml$//' | tr '\n' ' ')" ;;
    appliquer) appliquer ;;
    fermer) fermer ;;
    journal) c=$(copie_actuelle); [ -n "$c" ] && tail -n "${2:-40}" "$c.log" ;;
    nettoyer)
        c=$(copie_actuelle)
        for d in "$RACINE"/copie.*; do
            [ -d "$d" ] || continue
            [ "$d" = "$c" ] && continue
            command rm -rf -- "$d" "$d.etat" "$d.empreinte" "$d.log"
        done
        command rm -rf -- "$RACINE"/appliquer.*
        echo "Anciennes copies supprimées (gardée : ${c:-aucune})." ;;
    *) ouvrir "$1" ;;
esac
