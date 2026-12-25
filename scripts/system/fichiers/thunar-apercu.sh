#!/usr/bin/env bash
# thunar-apercu.sh <fichier> — aperçu rapide depuis Thunar (touche Espace) : Espace ou Échap referme.
# Images, vidéos et sons : mpv (sans scripts ni mémorisation de la position) ; PDF : zathura ; texte : bat dans kitty.
# Les fenêtres portent la classe « apercu » (flottante et centrée : windowrules.lua).
attente="${XDG_RUNTIME_DIR:-/tmp}/apercu-zathura"

# Second passage, lancé par Hyprland avec les règles de fenêtre : le PDF choisi est lu dans un fichier (évite de passer
# un nom quelconque à travers Lua puis le shell). « exec -a apercu » permet de le retrouver pour le fermer.
if [[ "${1:-}" == "--pdf" ]]; then
    IFS= read -r -d '' f < "$attente/fichier"
    exec -a apercu zathura --config-dir="$attente" -- "$f"
fi

f="${1:-}"
[[ -f "$f" ]] || exit 0

# Un seul aperçu à la fois : l'ancien se ferme.
pkill -f '^apercu --config-dir=' 2>/dev/null
for a in $(hyprctl -j clients 2>/dev/null | jq -r '.[] | select(.class == "apercu") | .address'); do
    hyprctl dispatch "hl.dsp.window.close({ window = \"address:$a\" })" >/dev/null 2>&1
done

case "$(file -b --mime-type -L -- "$f")" in
    image/*|video/*|audio/*)
        exec mpv --wayland-app-id=apercu --title="Aperçu · ${f##*/}" --load-scripts=no --no-resume-playback \
            --save-position-on-quit=no --keep-open=yes --image-display-duration=inf --loop-file=inf --force-window=yes \
            --autofit-larger=75%x80% --input-conf="$(dirname "$(readlink -f "$0")")/apercu-mpv.conf" -- "$f" ;;
    application/pdf)
        # zathura impose sa classe de fenêtre : la taille et le flottement sont donnés au lancement.
        mkdir -p "$attente"
        printf '%s\n' "include $HOME/.config/zathura/zathurarc" 'map <Space> quit' 'map <Esc> quit' > "$attente/zathurarc"
        printf '%s\0' "$f" > "$attente/fichier"
        hyprctl eval "hl.dispatch(hl.dsp.exec_cmd(\"$(readlink -f "$0") --pdf\", { float = true, center = true, size = { 1200, 800 } }))" >/dev/null ;;
    text/*|application/json|application/xml|application/x-shellscript|application/javascript|application/toml|application/yaml|inode/x-empty)
        exec kitty --class apercu --title "Aperçu · ${f##*/}" -o "map space close_window" -o "map escape close_window" \
            -o confirm_os_window_close=0 -- bat --paging=always --style=plain -- "$f" ;;
    *)
        notify-send -a "Fichiers" -i system-file-manager "Pas d'aperçu" "${f##*/}" ;;
esac
