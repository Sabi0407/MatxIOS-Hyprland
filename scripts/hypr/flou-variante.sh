#!/usr/bin/env bash
# flou-variante.sh — variante du flou du verre liquide (Hyprland 0.57) : suivante | precedente | <nom> | liste.
# Super+Ctrl+B (suivante) et Super+Ctrl+Maj+B (précédente), déclarés dans hypr/configs/keybindings.lua.
# Le choix est gardé dans flags.json (glassBlurVariant) et repris par glass-preset.sh à chaque passage en verre liquide.
# En verre liquide, il s'applique tout de suite : copie « avant » de look.lua dans ~/.local/state/backups (Super+Ctrl+Z
# annule, comme pour les Réglages), puis rechargement sûr de Hyprland. En Material (surfaces opaques, flou lisse) ou avec la
# clarté « Lisible » (flou lisse imposé pour la lecture), il est seulement retenu pour plus tard.
# Les variantes animées (aurore, pluie, chaleur, liquide) redessinent l'écran en continu : plus de batterie et de GPU.
set -u

FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
LOOK="$HOME/.config/hypr/configs/look.lua"
BACKUPS="$HOME/.local/state/backups"
ORDRE=(frost haze prism ripple water aurora drops heat_shimmer fluid_jar kawase)
declare -A NOM=(
    [frost]="givre" [haze]="nacré irisé" [prism]="prisme" [ripple]="onde au clic" [water]="eau (onde au clic)"
    [aurora]="aurore (animée)" [drops]="pluie sur la vitre (animée)" [heat_shimmer]="chaleur qui ondule (animée)"
    [fluid_jar]="liquide en bocal (animé)" [kawase]="lisse"
)

notifier() { notify-send -a "Flou" -i preferences-desktop-theme-symbolic -t 3000 "$1" "$2" >/dev/null 2>&1 || true; }

actuelle="$(jq -r '.glassBlurVariant // "frost"' "$FLAGS" 2>/dev/null)"
[[ -n "${NOM[$actuelle]:-}" ]] || actuelle=frost
i=0
for n in "${!ORDRE[@]}"; do [[ "${ORDRE[$n]}" == "$actuelle" ]] && i=$n; done

case "${1:-suivante}" in
    liste)
        for v in "${ORDRE[@]}"; do printf '%s\t%s\n' "$v" "${NOM[$v]}"; done
        exit 0 ;;
    suivante)   nouvelle="${ORDRE[$(( (i + 1) % ${#ORDRE[@]} ))]}" ;;
    precedente) nouvelle="${ORDRE[$(( (i - 1 + ${#ORDRE[@]}) % ${#ORDRE[@]} ))]}" ;;
    *)
        [[ -n "${NOM[$1]:-}" ]] || { echo "Variante inconnue : $1 (voir : $0 liste)" >&2; exit 2; }
        nouvelle="$1" ;;
esac

# Même écriture que glass-preset.sh : le fichier garde son inode (l'île le surveille).
tmp="$(mktemp)"
if jq --arg v "$nouvelle" '.glassBlurVariant = $v' "$FLAGS" > "$tmp" 2>/dev/null; then cat "$tmp" > "$FLAGS"; fi
rm -f "$tmp"

style="$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null)"
clarte="$(jq -r '.glassClarity // "equilibre"' "$FLAGS" 2>/dev/null)"
if [[ "$style" != "classic" ]]; then
    notifier "Flou retenu : ${NOM[$nouvelle]}" "Il s'appliquera en verre liquide (Super+F11)."
elif [[ "$clarte" == "lisible" ]]; then
    notifier "Flou retenu : ${NOM[$nouvelle]}" "La clarté « Lisible » impose le flou lisse : Réglages › Apparence › Clarté pour le voir."
else
    mkdir -p "$BACKUPS"
    command cp -p "$LOOK" "$BACKUPS/look.lua.$(date +%s)"
    sed -i -E "s|^( +variant +)= \"[a-z_]+\",|\1= \"$nouvelle\",|" "$LOOK"
    "$HOME/.config/Scripts/hypr/hypr-safe-reload.sh" >/dev/null 2>&1
    notifier "Flou : ${NOM[$nouvelle]}" "Super+Ctrl+B : suivante · Super+Ctrl+Z : annuler"
fi
echo "$nouvelle"
