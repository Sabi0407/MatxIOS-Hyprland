#!/usr/bin/env bash
# lock-start.sh — verrouille la session avec l'écran Quickshell (~/.config/quickshell/lock, `qs -c lock`).
# Appelé par Super+L, hypridle (lock_cmd, inactivité), la fermeture du capot, yubikey-lock-watch et le menu d'alimentation.
#
# Secours : si l'écran Quickshell s'arrête de façon anormale (plantage, erreur QML) ou si `qs` manque, hyprlock prend le relais
# (hypr/hyprlock.conf ; Hyprland doit avoir misc:allow_session_lock_restore = true, posé dans configs/hyprland.lua).
# Sans hyprlock installé (paquet `hyprlock`), la session RESTE verrouillée : déverrouillage depuis un TTY avec
# `hyprctl --instance 0 dispatch 'hl.dsp.exec_cmd("qs -c lock")'` (config Lua : l'ancienne forme `dispatch exec "…"` échoue).
set -euo pipefail

LOCKFILE="${XDG_RUNTIME_DIR:-/tmp}/lock-start.lock"
QS_LOCK_PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/qs-lock.pid"
QS_LOCK_SHOTS="${XDG_RUNTIME_DIR:-/tmp}/qs-lock"
LOCK_OPTS_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/hyprlock.json"   # nom historique : réglages de Réglages › Verrouillage
VERR="$HOME/.config/Scripts/system/verrouillage"
FENETRES="$HOME/.config/Scripts/hypr/toggle_show_desktop.sh"

# Les fenêtres sortent par le haut avant le verrou, et reviennent par le bas au déverrouillage.
# Jamais bloquant : le verrouillage a lieu même si l'animation échoue.
sortir_fenetres() {
    timeout 2 bash "$FENETRES" verrou >/dev/null 2>&1 || return 0
    sleep 0.16
}
rendre_fenetres() {
    timeout 3 bash "$FENETRES" deverrou >/dev/null 2>&1 || logger -t lock-start "retour des fenêtres échoué (code $?)" 2>/dev/null || true
}

acquire_lock() {
    command -v flock >/dev/null 2>&1 || return 0
    exec 9>"$LOCKFILE"
    flock -n 9 || exit 0
}

# Fond de l'écran : capture de chaque écran (réglage « Capture floutée ») ou fond d'écran de l'île (réglage « Fond d'écran »),
# une image par sortie (shot-<écran>.png). Effacées au déverrouillage (elles montrent le bureau).
prepare_lock_shots() {
    local bg="" name wall st pids=()
    mkdir -p "$QS_LOCK_SHOTS" && chmod 700 "$QS_LOCK_SHOTS"
    rm -f "$QS_LOCK_SHOTS"/shot-*.png
    if [[ "$(jq -r '.bg // "screenshot"' "$LOCK_OPTS_FILE" 2>/dev/null || echo screenshot)" == wallpaper ]]; then
        st="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper"
        wall="$(head -n 1 "$st" 2>/dev/null || true)"
        case "${wall##*.}" in mp4|MP4|webm|WEBM|mkv|MKV|mov|MOV) wall="${st}-still.png" ;; esac
        [[ -n "$wall" && -f "$wall" ]] && bg="$wall"
    fi
    command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        if [[ -n "$bg" ]]; then
            ln -sfn "$bg" "$QS_LOCK_SHOTS/shot-$name.png"
        elif command -v grim >/dev/null 2>&1; then
            timeout 3 grim -l 0 -o "$name" "$QS_LOCK_SHOTS/shot-$name.png" >/dev/null 2>&1 &
            pids+=($!)
        fi
    done < <(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.disabled == false) | .name')
    if (( ${#pids[@]} )); then wait "${pids[@]}" 2>/dev/null || true; fi
    return 0
}

# Aides lancées pendant le verrouillage. `9>&-` : elles ne doivent PAS hériter du verrou flock (descripteur 9),
# sinon un nouveau Super+L est ignoré tant qu'elles tournent (le minuteur dort 10 s).
start_lock_helpers() {
    nohup "$VERR/lock-dpms-off-timer.sh" 10 >/dev/null 2>&1 9>&- &
    disown $!
}

# Relais hyprlock : images vides et pastilles préparées d'avance (hyprlock les lit au démarrage), puis exec.
fallback_hyprlock() {
    local code="${1:-1}" blank chips_dir spec chip_pids=()
    if ! command -v hyprlock >/dev/null 2>&1; then
        logger -t lock-start "écran Quickshell terminé (code $code), hyprlock absent : la session reste verrouillée" 2>/dev/null || true
        exit "$code"
    fi
    logger -t lock-start "écran Quickshell terminé (code $code) : secours hyprlock" 2>/dev/null || true
    blank="${XDG_RUNTIME_DIR:-/tmp}/hyprlock-info/blank.png"
    [[ -f "$blank" ]] || { mkdir -p "${blank%/*}"; magick -size 2x2 xc:none "$blank" 2>/dev/null || true; }
    chips_dir="$HOME/.cache/hyprlock-chips"; mkdir -p "$chips_dir"
    for spec in "status center 800" "net west 600" "pomo east 600" "battery east 600" "uptime east 600"; do
        # shellcheck disable=SC2086
        timeout 3 "$HOME/.config/Scripts/hypr/hyprlock-info.sh" chipx $spec >/dev/null 2>&1 9>&- &
        chip_pids+=($!)
    done
    wait "${chip_pids[@]}" 2>/dev/null || true
    exec hyprlock
}

launch_lock() {
    # Verrou flock relâché : lock-active.sh (PID ci-dessous) protège désormais contre un double lancement,
    # et un nouveau Super+L juste après le déverrouillage ne doit jamais être ignoré.
    exec 9>&- 2>/dev/null || true
    # Ce script reste vivant pendant tout le verrouillage : son PID sert à lock-active.sh.
    printf '%s\n' "$$" > "$QS_LOCK_PIDFILE"
    local rc=0
    if command -v qs >/dev/null 2>&1 && [[ -f "$HOME/.config/quickshell/lock/shell.qml" ]]; then
        QS_NO_RELOAD_POPUP=1 qs -c lock || rc=$?
    else
        rc=127
    fi
    rm -f "$QS_LOCK_PIDFILE" "$QS_LOCK_SHOTS"/shot-*.png
    "$VERR/lock-wake.sh" >/dev/null 2>&1 || true      # écran externe et luminosité rendus tout de suite, pas à la 10e seconde
    rendre_fenetres
    (( rc == 0 )) || fallback_hyprlock "$rc"
    exit 0
}

main() {
    acquire_lock
    "$VERR/lock-active.sh" && exit 0

    # Seulement ce que l'écran lit (captures par écran, état réseau, avatar, palette), en parallèle.
    mkdir -p "$QS_LOCK_SHOTS" && chmod 700 "$QS_LOCK_SHOTS"
    local pids=()
    ( sortir_fenetres; prepare_lock_shots ) 9>&- & pids+=($!)      # capture prise une fois les fenêtres sorties
    ( "$VERR/lock-status.sh" > "$QS_LOCK_SHOTS/status.tmp" 2>/dev/null \
        && mv -f "$QS_LOCK_SHOTS/status.tmp" "$QS_LOCK_SHOTS/status" ) 9>&- & pids+=($!)
    ( "$VERR/lock-avatar.sh" || true ) 9>&- & pids+=($!)
    ( "$HOME/.config/Scripts/pywal/generate-hyprlock-colors.sh" >/dev/null 2>&1 || true ) 9>&- & pids+=($!)
    ( "$HOME/.config/Scripts/system/alimentation/auto-backlight.sh" lock >/dev/null 2>&1 || true ) 9>&- &
    wait "${pids[@]}" 2>/dev/null || true
    start_lock_helpers
    launch_lock
}

main "$@"
