#!/bin/bash
# Lance l'écran de connexion (commande de /etc/greetd/config.toml et essai.toml).
#  - Console propre : greetd branche la sortie sur le tty, on efface le texte resté du démarrage.
#  - Journal : la sortie de Hyprland et de Quickshell part dans le journal système (journalctl -t connexion), sans les lignes
#    DEBUG de Hyprland, au lieu de la console ou d'un fichier perdu à chaque démarrage.
#  - Cache permanent : /var/cache/connexion (à l'utilisateur greeter) garde les shaders de Mesa et le QML compilé d'un
#    démarrage à l'autre (le dossier personnel de greeter, /, n'est pas inscriptible).
#  - Écran de secours : après 3 plantages en 5 min (Quickshell ou Hyprland), greetd lance tuigreet (connexion en mode texte)
#    au lieu de reboucler sur un écran noir ; le lancement suivant retente l'écran Quickshell.
# Essais : CONNEXION_CACHE (dossier du cache et du compteur), CONNEXION_HYPRLAND (commande à la place de start-hyprland).
ici=$(dirname "$(readlink -f "$0")")
cache="${CONNEXION_CACHE:-/var/cache/connexion}"
echecs=""
if [[ -d "$cache" && -w "$cache" ]]; then
    export XDG_CACHE_HOME="$cache"
    echecs="$cache/echecs"
fi
journal() { systemd-cat -t connexion "$@" 2>/dev/null || cat >/dev/null; }
# Console noire. Le noyau d'Arch garde l'image du firmware (logo ASUS) à l'écran tant que la console n'a rien affiché
# (FRAMEBUFFER_CONSOLE_DEFERRED_TAKEOVER) : elle réapparaissait entre l'écran de connexion et la session. Les espaces et les
# codes d'effacement ne comptent pas ; un caractère visible fait prendre la main à la console, qui efface le logo, puis on
# efface ce caractère.
console_noire() { printf '.\r\033[2J\033[3J\033[H'; }
# Journal sans les couleurs, sans les lignes DEBUG de Hyprland ni son logo en lettres
filtre() { sed -u 's/\x1b\[[0-9;]*m//g' | grep --line-buffered -v -E '^DEBUG \]|^[[:space:]]*[YUJXzcvunxr]+([[:space:]]+[YUJXzcvunxr]+)?[[:space:]]*$'; }

maintenant=$(date +%s)
recents=0
if [[ -n "$echecs" && -f "$echecs" ]]; then
    recents=$(awk -v t=$((maintenant - 300)) '$1 >= t' "$echecs" | wc -l)
fi
if (( recents >= 3 )) && command -v tuigreet >/dev/null 2>&1; then
    echo "écran de connexion : $recents plantages en 5 min, écran de secours tuigreet" | journal -p warning
    : > "$echecs"
    console_noire
    exec tuigreet --time --remember --asterisks --greeting "Écran de connexion de secours (l'écran habituel a planté)" --cmd start-hyprland
fi

console_noire
rc_qs="${XDG_RUNTIME_DIR:-/tmp}/connexion-qs.rc"
rm -f "$rc_qs"
if [[ -n "${CONNEXION_HYPRLAND:-}" ]]; then read -r -a cmd <<<"$CONNEXION_HYPRLAND"; else cmd=(start-hyprland -- -c "$ici/hyprland.lua"); fi
"${cmd[@]}" 2>&1 | filtre | journal
rc_hypr=${PIPESTATUS[0]}
console_noire
rc=$(cat "$rc_qs" 2>/dev/null || echo absent)
if [[ "$rc" == 0 && "$rc_hypr" == 0 ]]; then
    [[ -n "$echecs" ]] && : > "$echecs"
else
    [[ -n "$echecs" ]] && echo "$maintenant qs=$rc hyprland=$rc_hypr" >> "$echecs"
    echo "écran de connexion : échec (Quickshell=$rc, Hyprland=$rc_hypr)" | journal -p err
fi
exit 0
