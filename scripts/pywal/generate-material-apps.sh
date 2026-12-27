#!/bin/bash
# generate-material-apps.sh — thèmes Material (palette matugen de l'île) pour
# btop, yazi et zathura. Lit ~/.cache/dynamique-island/colors.json, écrit :
#   ~/.config/btop/themes/material.theme   (btop.conf : color_theme = "material")
#   ~/.config/yazi/theme.toml
#   ~/.config/zathura/colors                (inclus par zathurarc)
#   ~/.cache/dynamique-island/p10k-material.zsh et fastfetch-palette   (terminal)
set -euo pipefail

PILL="$HOME/.cache/dynamique-island/colors.json"
command -v jq >/dev/null 2>&1 && [[ -s "$PILL" ]] || { echo "[material-apps] palette matugen introuvable." >&2; exit 1; }
c() { local v; v="$(jq -r --arg k "$1" '.[$k] // empty' "$PILL")"; [[ "$v" =~ ^#[0-9a-fA-F]{6}$ ]] && printf '%s' "$v" || printf '%s' "$2"; }

surface="$(c surface '#0a0a0a')";        container="$(c surface_container '#151515')"
high="$(c surface_container_high '#1c1c1d')"; highest="$(c surface_container_highest '#262626')"
primary="$(c primary '#a9c7ff')";        pcont="$(c primary_container '#266cc3')"
fg="$(c cream '#e1e2ea')";               subtle="$(c subtle '#a3a4ab')"
dim="$(c dim '#797a82')";                faint="$(c faint '#5a5b62')"
outline="$(c outline '#4a4b4b')"

# Fond = fond de l'île en Material (surface unie teintée) ; niveaux tonals (conteneurs) un cran plus clairs : même rendu que l'île.
isl_a=0.72
if read -r isl_bg isl_a _ < <(python3 "$(dirname "${BASH_SOURCE[0]}")/island-surface.py" 2>/dev/null); then
    mixc() { python3 -c 'import sys
a,b,t=sys.argv[1].lstrip("#"),sys.argv[2].lstrip("#"),float(sys.argv[3])
print("#"+"".join("%02x"%round(int(a[i:i+2],16)*(1-t)+int(b[i:i+2],16)*t) for i in (0,2,4)))' "$1" "$2" "$3"; }
    surface="$isl_bg"
    container="$(mixc "$isl_bg" "$fg" 0.04)"; high="$(mixc "$isl_bg" "$fg" 0.08)"; highest="$(mixc "$isl_bg" "$fg" 0.13)"
fi

# Verre liquide : btop ne peint pas de fond, on voit la transparence du terminal.
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
btop_bg="$surface"
[[ "$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null)" == "classic" ]] && btop_bg=""

# ── imv ────────────────────────────────────────────────────────────────
# imv ne lit qu'un seul fichier : on repart de /etc/imv_config (raccourcis) et on ajoute la teinte du fond.
# Un fichier personnel (sans notre en-tête) n'est jamais écrasé.
IMV="$HOME/.config/imv/config"
if [[ -f /etc/imv_config ]] && { [[ ! -e "$IMV" ]] || grep -q 'generate-material-apps' "$IMV"; }; then
    mkdir -p "$(dirname "$IMV")"
    {
        echo "# Visionneuse imv : fond teinté comme les autres fenêtres (généré par generate-material-apps.sh)."
        awk -v bg="${surface#\#}" -v fg="${fg#\#}" '{ print } /^\[options\]/ { print "background = " bg; print "overlay_text_color = " fg; print "overlay_background_color = " bg }' /etc/imv_config
    } > "$IMV"
fi

# ── btop ───────────────────────────────────────────────────────────────
mkdir -p "$HOME/.config/btop/themes"
cat > "$HOME/.config/btop/themes/material.theme" <<T
theme[main_bg]="$btop_bg"
theme[main_fg]="$fg"
theme[title]="$fg"
theme[hi_fg]="$primary"
theme[selected_bg]="$pcont"
theme[selected_fg]="$fg"
theme[inactive_fg]="$faint"
theme[graph_text]="$subtle"
theme[meter_bg]="$highest"
theme[proc_misc]="$primary"
theme[cpu_box]="$outline"
theme[mem_box]="$outline"
theme[net_box]="$outline"
theme[proc_box]="$outline"
theme[div_line]="$highest"
theme[temp_start]="$primary"
theme[temp_mid]="$subtle"
theme[temp_end]="#e5645a"
theme[cpu_start]="$pcont"
theme[cpu_mid]="$primary"
theme[cpu_end]="$fg"
theme[free_start]="$pcont"
theme[free_mid]="$primary"
theme[free_end]="$fg"
theme[cached_start]="$pcont"
theme[cached_mid]="$primary"
theme[cached_end]="$fg"
theme[available_start]="$pcont"
theme[available_mid]="$primary"
theme[available_end]="$fg"
theme[used_start]="$pcont"
theme[used_mid]="$primary"
theme[used_end]="$fg"
theme[download_start]="$pcont"
theme[download_mid]="$primary"
theme[download_end]="$fg"
theme[upload_start]="$pcont"
theme[upload_mid]="$primary"
theme[upload_end]="$fg"
T
if [[ -f "$HOME/.config/btop/btop.conf" ]]; then
    sed -i 's|^color_theme = .*|color_theme = "material"|' "$HOME/.config/btop/btop.conf"
fi

# ── yazi ───────────────────────────────────────────────────────────────
mkdir -p "$HOME/.config/yazi"
cat > "$HOME/.config/yazi/theme.toml" <<T
# Généré par generate-material-apps.sh (palette matugen) — ne pas éditer.
[mgr]
cwd = { fg = "$primary" }
hovered = { fg = "$surface", bg = "$primary" }
preview_hovered = { bg = "$highest" }
find_keyword = { fg = "$primary", bold = true }
find_position = { fg = "$subtle" }
marker_selected = { fg = "$primary", bg = "$primary" }
marker_copied = { fg = "$subtle", bg = "$subtle" }
marker_cut = { fg = "#e5645a", bg = "#e5645a" }
tab_active = { fg = "$surface", bg = "$primary" }
tab_inactive = { fg = "$subtle", bg = "$high" }
border_style = { fg = "$highest" }

[status]
separator_style = { fg = "$high", bg = "$high" }
mode_normal = { fg = "$surface", bg = "$primary", bold = true }
mode_select = { fg = "$surface", bg = "$subtle", bold = true }
mode_unset = { fg = "$surface", bg = "#e5645a", bold = true }
progress_label = { fg = "$fg", bold = true }
progress_normal = { fg = "$primary", bg = "$highest" }
progress_error = { fg = "#e5645a", bg = "$highest" }
perm_type = { fg = "$primary" }
perm_read = { fg = "$subtle" }
perm_write = { fg = "$primary" }
perm_exec = { fg = "$fg" }
perm_sep = { fg = "$faint" }

[input]
border = { fg = "$primary" }
title = {}
value = {}
selected = { reversed = true }

[select]
border = { fg = "$primary" }
active = { fg = "$primary" }
inactive = {}

[which]
cols = 3
mask = { bg = "$high" }
cand = { fg = "$primary" }
rest = { fg = "$dim" }
desc = { fg = "$subtle" }
separator = "  "
separator_style = { fg = "$faint" }
T

# ── zathura ────────────────────────────────────────────────────────────
mkdir -p "$HOME/.config/zathura"
# Verre liquide : même teinte et même opacité que Thunar autour des pages (les pages du PDF restent intactes).
# recolor-lightcolor transparent : avec Ctrl+R, la page elle-même devient translucide, texte clair.
zbg="${surface}d9"; zbar="$high"; zinput="$high"; zlight="$surface"
if [[ "$(jq -r 'if .uiStyle == "classic" and .glassEffect != false then 1 else 0 end' "$FLAGS" 2>/dev/null)" == 1 ]]; then
    rgb="$((16#${surface:1:2})),$((16#${surface:3:2})),$((16#${surface:5:2}))"
    zbg="rgba($rgb,$isl_a)"; zbar="rgba($rgb,$isl_a)"; zinput="rgba($rgb,0.92)"; zlight="rgba(0,0,0,0)"
fi
cat > "$HOME/.config/zathura/colors" <<T
set default-bg               "$zbg"
set default-fg               "$fg"
set statusbar-bg             "$zbar"
set statusbar-fg             "$fg"
set inputbar-bg              "$zinput"
set inputbar-fg              "$fg"
set notification-bg          "$high"
set notification-fg          "$fg"
set notification-error-bg    "$high"
set notification-error-fg    "#e5645a"
set notification-warning-bg  "$high"
set notification-warning-fg  "$subtle"
set highlight-color          "${pcont}"
set highlight-active-color   "$primary"
set completion-bg            "$high"
set completion-fg            "$fg"
set completion-highlight-bg  "$primary"
set completion-highlight-fg  "$surface"
set completion-group-bg      "$container"
set completion-group-fg      "$subtle"
set index-bg                 "$surface"
set index-fg                 "$fg"
set index-active-bg          "$primary"
set index-active-fg          "$surface"
set recolor                  false
set recolor-lightcolor       "$zlight"
set recolor-darkcolor        "$fg"
T
sed -i '/^# *include colors$/d' "$HOME/.config/zathura/zathurarc" 2>/dev/null || true
grep -q '^include colors' "$HOME/.config/zathura/zathurarc" 2>/dev/null || echo 'include colors' >> "$HOME/.config/zathura/zathurarc"

# ── prompt zsh (powerlevel10k, pastilles) ───────────────────────────────
# Lu par ~/.config/aliases/prompt-pastilles.zsh (style « verre » du terminal) : pastilles arrondies séparées d'un espace, couleurs de l'île.
# Le texte sur l'accent est choisi selon la luminance (toujours lisible), jamais une couleur ANSI du terminal.
P10K="$HOME/.cache/dynamique-island/p10k-material.zsh"
lum() { python3 -c 'import sys;h=sys.argv[1].lstrip("#");r,g,b=(int(h[i:i+2],16) for i in (0,2,4));print(int((r*299+g*587+b*114)/1000))' "$1"; }
if [[ "$(lum "$primary")" -gt 140 ]]; then on_primary="$surface"; else on_primary="#ffffff"; fi
CAP_L=$'\xee\x82\xb6'; CAP_R=$'\xee\x82\xb4'
pill() { # pill <fond> <texte> [préfixe] : enveloppe le contenu P9K_CONTENT dans une pastille arrondie
    printf '%%F{%s}%s%%K{%s}%%F{%s} %s${P9K_CONTENT}%%K{%s}%%F{%s} %%k%%F{%s}%s%%f' "$1" "$CAP_L" "$1" "$2" "${3:-}" "$1" "$2" "$1" "$CAP_R"
}
mkdir -p "$(dirname "$P10K")"
{
    echo "# Généré par generate-material-apps.sh (palette matugen) — ne pas éditer."
    echo "typeset -g POWERLEVEL9K_LEFT_SEGMENT_SEPARATOR=' '"
    echo "typeset -g POWERLEVEL9K_LEFT_SUBSEGMENT_SEPARATOR=' '"
    echo "typeset -g POWERLEVEL9K_LEFT_PROMPT_FIRST_SEGMENT_START_SYMBOL=''"
    echo "typeset -g POWERLEVEL9K_LEFT_PROMPT_LAST_SEGMENT_END_SYMBOL=' '"
    echo "typeset -g POWERLEVEL9K_{CONTEXT_{DEFAULT,SUDO,ROOT,REMOTE,REMOTE_SUDO},VCS}_BACKGROUND="
    echo "typeset -g POWERLEVEL9K_CONTEXT_{DEFAULT,SUDO,ROOT,REMOTE,REMOTE_SUDO}_FOREGROUND='$on_primary'"
    echo "typeset -g POWERLEVEL9K_CONTEXT_{DEFAULT,SUDO,ROOT,REMOTE,REMOTE_SUDO}_CONTENT_EXPANSION='$(pill "$primary" "$on_primary")'"
    echo "typeset -g POWERLEVEL9K_DIR_FOREGROUND='$fg'"
    echo "typeset -g POWERLEVEL9K_DIR_SHORTENED_FOREGROUND='$subtle'"
    echo "typeset -g POWERLEVEL9K_DIR_ANCHOR_FOREGROUND='$primary'"
    echo "typeset -g POWERLEVEL9K_DIR_ANCHOR_BOLD=true"
    # Dossier : le fond est donné au segment lui-même, car p10k le repeint à chaque niveau du chemin quand il le raccourcit.
    # Le séparateur qui précède prendrait ce fond : retiré, la pastille commence par « %k » + espace. Elle porte aussi le cadenas des dossiers protégés.
    dir_pill="$(pill "$highest" "$fg" '${P9K_VISUAL_IDENTIFIER:+$P9K_VISUAL_IDENTIFIER }')"
    echo "typeset -g POWERLEVEL9K_DIR_BACKGROUND='$highest'"
    echo "typeset -g POWERLEVEL9K_CONTEXT_LEFT_SEGMENT_SEPARATOR="
    echo "typeset -g POWERLEVEL9K_DIR_VISUAL_IDENTIFIER_EXPANSION="
    echo "typeset -g POWERLEVEL9K_DIR_CONTENT_EXPANSION='%k $dir_pill'"
    # Dans \${…+…}, l'accolade fermante d'une couleur doit être échappée, sinon elle termine l'expression.
    git_pill="%F{$highest\\}${CAP_L}%K{$highest\\} \${my_git_format}%K{$highest\\} %k%F{$highest\\}${CAP_R}%f"
    echo "typeset -g POWERLEVEL9K_VCS_CONTENT_EXPANSION='\${\$((my_git_formatter(1)))+$git_pill}'"
    echo "typeset -g POWERLEVEL9K_VCS_LOADING_CONTENT_EXPANSION='\${\$((my_git_formatter(0)))+$git_pill}'"
    echo "typeset -g POWERLEVEL9K_PROMPT_CHAR_OK_{VIINS,VICMD,VIVIS,VIOWR}_FOREGROUND='$primary'"
    echo "typeset -g POWERLEVEL9K_PROMPT_CHAR_ERROR_{VIINS,VICMD,VIVIS,VIOWR}_FOREGROUND='#e5645a'"
    # À droite : pastille rouge pour une erreur, grise pour une commande interrompue (Ctrl+C).
    echo "typeset -g POWERLEVEL9K_STATUS_ERROR{,_PIPE,_SIGNAL}_VISUAL_IDENTIFIER_EXPANSION="
    echo "typeset -g POWERLEVEL9K_STATUS_ERROR{,_PIPE}_CONTENT_EXPANSION='$(pill '#e5645a' "$surface" $'\uf00d ')'"
    echo "typeset -g POWERLEVEL9K_STATUS_ERROR_SIGNAL_CONTENT_EXPANSION='$(pill "$highest" "$subtle")'"
    echo "typeset -g POWERLEVEL9K_COMMAND_EXECUTION_TIME_FOREGROUND='$subtle'"
    echo "typeset -g POWERLEVEL9K_BACKGROUND_JOBS_FOREGROUND='$primary'"
} > "$P10K"

# ── fastfetch ───────────────────────────────────────────────────────────
# Les 8 ronds du bas : la palette de l'île, du plus soutenu au plus discret.
{
    for k in primary_container source_color primary secondary cream tertiary subtle faint; do
        v="$(c "$k" "$primary")"
        printf '\033[38;2;%d;%d;%dm● ' "$((16#${v:1:2}))" "$((16#${v:3:2}))" "$((16#${v:5:2}))"
    done
    printf '\033[0m'
} > "$HOME/.cache/dynamique-island/fastfetch-palette"
echo "[material-apps] btop, yazi, zathura, prompt zsh, fastfetch mis à jour."
