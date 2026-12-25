#!/usr/bin/env bash
# toggle_show_desktop.sh — Super+D : masque les fenêtres du bureau actif (elles partent par le haut), un second Super+D les
# ramène (elles reviennent par le bas). Deux appuis rapprochés avec un écran externe : les deux écrans.
#
# Les fenêtres ne bougent pas de leur bureau : l'écran passe sur un bureau vide (900+), puis revient. Le style
# « slidevert bottom » impose le même sens aux deux mouvements : sortie par le haut, arrivée par le bas.
# L'île ignore ces numéros (Workspaces.qml, Osd.qml).
#
# Un bureau 900+ ne garde jamais de fenêtre : ce qui s'y ouvre revient avec le bureau masqué (« ouverte », lancé par
# windowrules.lua), sinon aucun raccourci ne permettrait de le retrouver.
#
# Appelé aussi par lock-start.sh : « verrou » masque tout (scratchpads ouverts compris) avant le verrouillage,
# « deverrou » rend seulement ce que « verrou » a masqué.

set -uo pipefail

mode="${1:-touche}"

STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}/hypr_showdesktop"
BASE=900          # bureau vide d'un écran : BASE + numéro de l'écran + 1
DOUBLE_MS=450     # deux appuis plus rapprochés : « les deux écrans »

mkdir -p "$STATE_DIR"
exec 9>"$STATE_DIR/lock"
flock 9

lua() { hyprctl eval "$1" >/dev/null 2>&1; }
# Les déplacements sont mis de côté puis envoyés en un seul bloc : la souris ne peut pas changer l'écran actif entre deux.
ordres=""
ordre() { ordres+="$1; "; }
focus_mon() { ordre "hl.dispatch(hl.dsp.focus({ monitor = '$1' }))"; }
focus_ws() { ordre "hl.dispatch(hl.dsp.focus({ workspace = '$1' }))"; }

# nom, numéro, bureau actif, focus, scratchpad ouvert
monitors="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | "\(.name) \(.id) \(.activeWorkspace.id) \(.focused) \(.specialWorkspace.name)"')"
[ -n "$monitors" ] || exit 0
cursor="$(hyprctl cursorpos 2>/dev/null | tr -d ' ')"

clients="$(hyprctl -j clients 2>/dev/null | jq -r '.[] | select(.mapped) | "\(.workspace.id) \(.address)"')"

declare -A num ws sp
focused=""
while read -r name id active has_focus special; do
    sp[$name]="${special#special:}"
    num[$name]=$id
    ws[$name]=$active
    [ "$has_focus" = true ] && focused="$name"
done <<<"$monitors"
# Juste après un déverrouillage, aucun écran n'est forcément « actif » : prendre le premier plutôt que d'abandonner.
[ -n "$focused" ] || focused="${monitors%% *}"
[ "$mode" = touche ] || logger -t super-d "$mode : ${monitors//$'\n'/ ; }" 2>/dev/null

hidden() { (( ws[$1] > BASE )); }

now=$(date +%s%3N)
last=$(cat "$STATE_DIR/last" 2>/dev/null || echo 0)
echo "$now" >"$STATE_DIR/last"

# ── Animation verticale le temps du mouvement, puis retour au réglage de l'utilisateur ──
if [ ! -f "$STATE_DIR/restore.lua" ]; then
    hyprctl -j animations 2>/dev/null | jq -r '.[0][] | select(.overridden and (.name | test("^(workspaces|specialWorkspace)")))
        | "hl.animation({ leaf = \"\(.name)\", enabled = \(.enabled), speed = \(.speed), \(if (.bezier | startswith("spring:")) then "spring = \"\(.bezier | ltrimstr("spring:"))\"" else "bezier = \"\(.bezier)\"" end), style = \"\(.style)\" })"' \
        >"$STATE_DIR/restore.lua"
fi
# Autour du verrou, mouvement plus rapide (durée en dixièmes de seconde) : il ne doit pas faire attendre.
case "$mode" in verrou) vitesse=1.5 ;; deverrou) vitesse=2.2 ;; *) vitesse="" ;; esac
sed -e 's/style = "[^"]*"/style = "slidevert bottom"/' ${vitesse:+-e "s/speed = [0-9.]*/speed = $vitesse/"} \
    "$STATE_DIR/restore.lua" | while read -r line; do lua "$line"; done

hide() {
    echo "${ws[$1]}" >"$STATE_DIR/$1"
    focus_mon "$1"
    ws[$1]=$(( BASE + num[$1] + 1 ))
    focus_ws "${ws[$1]}"
}
show() {
    local back
    back="$(cat "$STATE_DIR/$1" 2>/dev/null)"
    [[ "$back" =~ ^[0-9]+$ ]] || back=$(( num[$1] * 5 + 1 ))   # état perdu : premier bureau de l'écran
    rm -f "$STATE_DIR/$1"
    # Fenêtres arrivées sur le bureau vide : elles suivent, au lieu d'y rester cachées.
    local w addr
    while read -r w addr; do
        [ "$w" = "${ws[$1]}" ] && ordre "hl.dispatch(hl.dsp.window.move({ workspace = $back, follow = false, window = 'address:$addr' }))"
    done <<<"$clients"
    focus_mon "$1"
    focus_ws "$back"
    ws[$1]=$back
}
toggle_sp() { ordre "hl.dispatch(hl.dsp.workspace.toggle_special('$1'))"; }

others_visible=()
for m in "${!ws[@]}"; do
    [ "$m" != "$focused" ] && ! hidden "$m" && others_visible+=("$m")
done

if [ "$mode" = ouverte ]; then
    if [ ! -f "$STATE_DIR/verrou-bureaux" ]; then        # pendant le verrou, « deverrou » s'en charge
        for m in "${!ws[@]}"; do
            hidden "$m" && grep -q "^${ws[$m]} " <<<"$clients" && show "$m"
        done
    fi
elif [ "$mode" = verrou ]; then
    for m in "${!ws[@]}"; do
        if [ -n "${sp[$m]}" ]; then
            echo "$m ${sp[$m]}" >>"$STATE_DIR/verrou-scratchpads"
            focus_mon "$m"
            toggle_sp "${sp[$m]}"
        fi
        if ! hidden "$m"; then
            echo "$m" >>"$STATE_DIR/verrou-bureaux"
            hide "$m"
        fi
    done
elif [ "$mode" = deverrou ]; then
    if [ -f "$STATE_DIR/verrou-bureaux" ]; then
        while read -r m; do
            [ -n "${ws[$m]:-}" ] && hidden "$m" && show "$m"          # écran débranché entre-temps : ignoré
        done <"$STATE_DIR/verrou-bureaux"
    fi
    if [ -f "$STATE_DIR/verrou-scratchpads" ]; then
        while read -r m name; do
            [ -n "${ws[$m]:-}" ] && [ "${sp[$m]}" != "$name" ] || continue
            focus_mon "$m"
            toggle_sp "$name"
            sp[$m]=$name
        done <"$STATE_DIR/verrou-scratchpads"
    fi
    rm -f "$STATE_DIR/verrou-bureaux" "$STATE_DIR/verrou-scratchpads"
elif (( now - last < DOUBLE_MS )) && hidden "$focused" && (( ${#others_visible[@]} )); then
    for m in "${others_visible[@]}"; do hide "$m"; done           # second appui rapide : les autres aussi
elif hidden "$focused"; then
    for m in "${!ws[@]}"; do
        [ "$m" != "$focused" ] && hidden "$m" && show "$m"
    done
    show "$focused"
else
    hide "$focused"
fi

# Retour sur l'écran et à la position de la souris d'origine.
focus_mon "$focused"
[[ "$cursor" =~ ^-?[0-9]+,-?[0-9]+$ ]] && ordre "hl.dispatch(hl.dsp.cursor.move({ x = ${cursor%,*}, y = ${cursor#*,} }))"
lua "$ordres"

# Réglage d'origine rendu quand le mouvement est fini (le dernier appui s'en charge).
(
    sleep 0.6
    flock 9
    [ "$(cat "$STATE_DIR/last" 2>/dev/null)" = "$now" ] || exit 0
    while read -r line; do lua "$line"; done <"$STATE_DIR/restore.lua"
    rm -f "$STATE_DIR/restore.lua"
) 9>"$STATE_DIR/lock" &
exit 0
