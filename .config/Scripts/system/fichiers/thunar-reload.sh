#!/bin/bash
# thunar-reload.sh — relance le démon Thunar pour qu'il relise son CSS (gtk-style.css : Material opaque / verre liquide
# translucide). GTK ne relit pas le CSS utilisateur d'un processus déjà lancé. Si une fenêtre Thunar est ouverte, on ne
# la ferme pas : notification « Rouvre Thunar » et le démon sera relancé à la prochaine exécution.
n=$(hyprctl -j clients 2>/dev/null | jq '[.[]|select((.class|ascii_downcase)=="thunar")]|length' 2>/dev/null || echo 0)
if [ "${n:-0}" -gt 0 ] && [ "${1:-}" != "--force" ]; then
    notify-send -a "Style" -i system-file-manager "Thunar" "Ferme et rouvre Thunar pour appliquer le style" 2>/dev/null
    exit 0
fi
pkill -x thunar 2>/dev/null
sleep 0.4
# 9>&- : le démon ne doit pas hériter du verrou de ui-style.sh (descripteur 9), sinon il le garderait tant qu'il tourne
# et toute bascule de style suivante attendait 60 s puis abandonnait sans rien faire (constaté le 22/12/2026).
setsid thunar --daemon >/dev/null 2>&1 9>&- &
