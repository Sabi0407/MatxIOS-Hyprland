#!/bin/sh
# rec-action.sh — actions sur un clip enregistré (carte « Enregistrement terminé » de l'île).
#   rec-action.sh gif FICHIER      convertit en GIF (12 i/s, 720 px de large au plus) à côté du clip
#   rec-action.sh copy FICHIER     met le fichier dans le presse-papiers (collable dans Thunar, Discord…)
#   rec-action.sh trash FICHIER    envoie le clip à la corbeille
cmd="$1"; f="$2"
[ -f "$f" ] || exit 1
nom="$(basename "$f")"
case "$cmd" in
  gif)
    out="${f%.*}.gif"
    notify-send -a Dynamic-Island -t 3000 "GIF en cours…" "$nom"
    if ffmpeg -y -v error -i "$f" -vf "fps=12,scale='min(720,iw)':-2:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" "$out"; then
      notify-send -a Dynamic-Island "GIF prêt" "$(basename "$out") · $(du -h "$out" | cut -f1)"
    else
      rm -f "$out"; notify-send -a Dynamic-Island -u critical "Échec du GIF" "$nom"
    fi ;;
  copy)
    url="$(python3 -c 'import sys,urllib.parse;print("file://"+urllib.parse.quote(sys.argv[1]))' "$f")"
    printf '%s\r\n' "$url" | wl-copy --type text/uri-list && notify-send -a Dynamic-Island -t 2500 "Clip copié" "$nom" ;;
  trash)
    gio trash "$f" && notify-send -a Dynamic-Island -t 2500 "Clip à la corbeille" "$nom" ;;
  *) exit 2 ;;
esac
