# Powerlevel10k instant prompt configuration must be set before sourcing the instant prompt script.
typeset -g POWERLEVEL9K_INSTANT_PROMPT=off

# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# fastfetch au premier prompt : coupé tant que ~/.local/state/fastfetch.disabled existe (rm pour le remettre).
if [[ $- == *i* && -t 1 && ! -e ~/.local/state/fastfetch.disabled && -z $KITTY_PANNEAU ]] && command -v fastfetch >/dev/null 2>&1; then
  autoload -Uz add-zsh-hook
  __fastfetch_precmd() {
    add-zsh-hook -d precmd __fastfetch_precmd
    # Titre et icônes à la couleur d'accent du fond d'écran (matugen) ; sinon cyan ANSI par défaut.
    local __ff_accent __ff_args=()
    __ff_accent="$(command jq -r '.primary // empty' ~/.cache/dynamique-island/colors.json 2>/dev/null)"
    [[ "$__ff_accent" =~ '^#[0-9a-fA-F]{6}$' ]] && __ff_args=(--color "$__ff_accent")
    # Style « verre » (terminal-glass.sh) : lignes du modèle ; coupé : ta config d'origine.
    local __ff_cfg=~/.config/fastfetch/config.jsonc
    if [[ ! -e ~/.local/state/terminal-glass.disabled ]]; then
      # Responsive : la variante dépend de la taille du terminal (fenêtres côte à côte = colonnes étroites ; disposition
      # verticale = peu de lignes). Pleine (≥ 84 col) = grand logo ; moyenne (72-83) = logo réduit ; courte = sans logo ; étroite (< 62) = icônes seules ; mini = une ligne.
      local __cols=${COLUMNS:-80} __lines=${LINES:-24} __v=
      if (( __cols < 34 || __lines < 6 )); then __v=-mini
      elif (( __cols < 62 )); then __v=-narrow
      elif (( __cols < 72 || __lines < 14 )); then __v=-short
      elif (( __cols < 84 )); then __v=-medium
      fi
      __ff_cfg=~/.config/fastfetch/config-glass${__v}.jsonc
    fi
    command fastfetch --config "$__ff_cfg" --show-errors "${__ff_args[@]}"
  }
  add-zsh-hook precmd __fastfetch_precmd
fi


# Chemin d'installation de Oh My Zsh
export ZSH="$HOME/.oh-my-zsh"

# Thème utilisé pour le prompt
ZSH_THEME="powerlevel10k/powerlevel10k"

# Completion sensible à la casse
CASE_SENSITIVE="true"

# Plugins activés (sans zsh-completions)
plugins=(
  git
  z
  colored-man-pages
  command-not-found
  sudo
)

# Ajout du chemin correct pour zsh-completions (installé via pacman)
fpath=(/usr/share/zsh/plugins/zsh-completions $fpath)

# Charge le système de complétion une seule fois après avoir mis à jour fpath
autoload -Uz compinit
compinit

# Charge Oh My Zsh
source $ZSH/oh-my-zsh.sh

# Chemin principal de ton dépôt dotfiles
export DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"

# Alias personnalisés
source ~/.config/aliases/aliases.sh
# Surcharge l'alias pour utiliser le chemin centralisé ci-dessus
alias dotfiles='cd "$DOTFILES_DIR"'

# Powerlevel10k est maintenant chargé via Oh My Zsh (ligne 10)
# source ~/powerlevel10k/powerlevel10k.zsh-theme

# Charge la configuration du prompt Powerlevel10k si elle existe
[[ -f ~/.p10k.zsh ]] && source ~/.p10k.zsh

# Prompt en pastilles aux couleurs de l'île (style « verre » du terminal). Chargé ici et pas dans ~/.p10k.zsh :
# « p10k configure » réécrit ce fichier. Rappelé quand la palette change (__pywal_apply_colors).
__prompt_pastilles() {
  [[ ! -e ~/.local/state/terminal-glass.disabled && -r ~/.config/aliases/prompt-pastilles.zsh ]] || return 0
  source ~/.config/aliases/prompt-pastilles.zsh
}
__prompt_pastilles

# Suggestions grisées tirées de l'historique (→ ou Fin pour accepter) ; à charger AVANT syntax-highlighting
[[ -f /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && \
  source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh

# fzf : Ctrl+R (historique), Ctrl+T (fichiers), Alt+C (dossiers)
command -v fzf >/dev/null 2>&1 && source <(fzf --zsh)

# Coloration syntaxique des commandes
source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# Améliore la complétion (insensible à la casse)
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

# Lance fastfetch avec mon logo
#if [[ -t 1 ]]; then
 # fastfetch --config ~/.config/fastfetch/config.jsonc --show-errors
#fi







# Fonction de mise à jour
update() {
    echo "🔄 Système officiel (pacman)..."
    sudo pacman -Syu

    echo "📦 AUR (yay)..."
    yay -Sua                          # -a = AUR uniquement (pacman déjà fait)

    echo "🫙 Flatpak..."
    flatpak update -y
    flatpak uninstall --unused -y     # nettoie les runtimes inutilisés

    echo "🧹 Nettoyage cache (garde 2 versions, rollback possible)..."
    sudo paccache -rk2                # garde les 2 dernières versions de chaque paquet
    sudo paccache -ruk0               # supprime le cache des paquets désinstallés

    command -v notify-send >/dev/null && notify-send "✅ Système à jour" -t 3000
    echo "✅ Terminé"
}

## [Completion]
## Completion scripts setup. Remove the following line to uninstall
## [/Completion]

export PATH="$HOME/.local/bin:$PATH"

# Charge la palette Pywal (couleurs du terminal + LS_COLORS)
autoload -Uz add-zsh-hook
zmodload zsh/stat 2>/dev/null || true
typeset -g _PYWAL_COLORS_MTIME=0
typeset -g _PYWAL_RELOADING=0

# pywal ecrit dans ~/.config/wal/cache ici (~/.cache/wal n'existe pas).
__pywal_colors_file() {
  local f
  for f in "$HOME/.config/wal/cache/colors.sh" "${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors.sh"; do
    [[ -r "$f" ]] && { print -r -- "$f"; return; }
  done
}

__pywal_hex_luma() {
  local hex="${1#\#}"
  if [[ ${#hex} -ne 6 ]]; then
    echo 0
    return 0
  fi
  local r=$((16#${hex[1,2]}))
  local g=$((16#${hex[3,4]}))
  local b=$((16#${hex[5,6]}))
  echo $(( (r * 299 + g * 587 + b * 114) / 1000 ))
}

__pywal_best_contrast() {
  local bg="$1"
  shift
  local bg_luma=$(__pywal_hex_luma "$bg")
  local best=""
  local best_score=-1
  local color luma diff
  for color in "$@"; do
    [[ -n "$color" ]] || continue
    luma=$(__pywal_hex_luma "$color")
    diff=$(( luma - bg_luma ))
    (( diff < 0 )) && diff=$((-diff))
    if (( diff > best_score )); then
      best_score=$diff
      best="$color"
    fi
  done
  [[ -n "$best" ]] || best="$bg"
  echo "$best"
}

__pywal_hex_to_rgb_triplet() {
  local hex="${1#\#}"
  if [[ ${#hex} -ne 6 ]]; then
    echo "255;255;255"
    return 0
  fi
  local r=$((16#${hex[1,2]}))
  local g=$((16#${hex[3,4]}))
  local b=$((16#${hex[5,6]}))
  echo "${r};${g};${b}"
}

__pywal_apply_colors() {
  local colors_file="$(__pywal_colors_file)"
  [[ -r "$colors_file" ]] || return 0

  source "$colors_file"
  
  local bg_hex="${background:-#000000}"
  local fg_hex="${foreground:-#ffffff}"
  local accent_hex
  local ok_hex
  local warn_hex
  local err_hex
  local ls_dir_hex
  local ls_link_hex
  local ls_exec_hex
  local ls_pipe_hex
  local ls_blk_hex
  local ls_chr_hex
  local ls_dir_rgb
  local ls_link_rgb
  local ls_exec_rgb
  local ls_pipe_rgb
  local ls_blk_rgb
  local ls_chr_rgb
  local warn_rgb
  local err_rgb
  accent_hex="$(__pywal_best_contrast "$bg_hex" "${color12:-}" "${color4:-}" "$fg_hex")"
  # L'accent de l'île (matugen) l'emporte : les commandes tapées prennent la
  # même couleur que l'île, GTK et Qt.
  local matugen_accent="" matugen_dim=""
  read -r matugen_accent matugen_dim < <(jq -r '"\(.primary // "") \(.dim // "")"' "${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/colors.json" 2>/dev/null)
  # Suggestions tirées de l'historique : gris de l'île, lisible mais nettement en retrait.
  [[ "$matugen_dim" =~ ^#[0-9a-fA-F]{6}$ ]] && typeset -g ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=$matugen_dim"
  [[ "$matugen_accent" =~ ^#[0-9a-fA-F]{6}$ ]] && accent_hex="$matugen_accent"
  ok_hex="$(__pywal_best_contrast "$bg_hex" "${color10:-}" "${color2:-}" "$fg_hex")"
  warn_hex="$(__pywal_best_contrast "$bg_hex" "${color11:-}" "${color3:-}" "$fg_hex")"
  err_hex="$(__pywal_best_contrast "$bg_hex" "${color9:-}" "${color1:-}" "$fg_hex")"
  ls_dir_hex="$(__pywal_best_contrast "$bg_hex" "${color14:-}" "${color12:-}" "${color6:-}")"
  ls_link_hex="$(__pywal_best_contrast "$bg_hex" "${color6:-}" "${color13:-}" "${color12:-}")"
  ls_exec_hex="$(__pywal_best_contrast "$bg_hex" "${color10:-}" "${color2:-}")"
  ls_pipe_hex="$(__pywal_best_contrast "$bg_hex" "${color11:-}" "${color3:-}")"
  ls_blk_hex="$(__pywal_best_contrast "$bg_hex" "${color13:-}" "${color5:-}")"
  ls_chr_hex="$(__pywal_best_contrast "$bg_hex" "${color9:-}" "${color1:-}")"
  ls_dir_rgb="$(__pywal_hex_to_rgb_triplet "$ls_dir_hex")"
  ls_link_rgb="$(__pywal_hex_to_rgb_triplet "$ls_link_hex")"
  ls_exec_rgb="$(__pywal_hex_to_rgb_triplet "$ls_exec_hex")"
  ls_pipe_rgb="$(__pywal_hex_to_rgb_triplet "$ls_pipe_hex")"
  ls_blk_rgb="$(__pywal_hex_to_rgb_triplet "$ls_blk_hex")"
  ls_chr_rgb="$(__pywal_hex_to_rgb_triplet "$ls_chr_hex")"
  warn_rgb="$(__pywal_hex_to_rgb_triplet "$warn_hex")"
  err_rgb="$(__pywal_hex_to_rgb_triplet "$err_hex")"

  export PYWAL_ACCENT_READABLE="$accent_hex"
  export PYWAL_OK_COLOR="$ok_hex"
  export PYWAL_WARN_COLOR="$warn_hex"
  export PYWAL_ERR_COLOR="$err_hex"
  export PYWAL_DIM_COLOR="${color8:-$fg_hex}"
  # LS_COLORS dynamique avec contraste élevé pour éviter un `ls` illisible. Dossiers ouverts à tous (tw, ow, st) :
  # soulignés, sans le fond vert d'origine.
  export LS_COLORS="rs=0:fi=0:di=01;38;2;${ls_dir_rgb}:ln=01;38;2;${ls_link_rgb}:pi=01;38;2;${ls_pipe_rgb}:so=01;38;2;${warn_rgb}:bd=01;38;2;${ls_blk_rgb}:cd=01;38;2;${ls_chr_rgb}:or=01;38;2;${err_rgb}:mi=01;38;2;${err_rgb}:ex=01;38;2;${ls_exec_rgb}:su=37;41:sg=30;43:tw=01;04;38;2;${ls_dir_rgb}:ow=01;04;38;2;${ls_dir_rgb}:st=01;04;38;2;${ls_dir_rgb}"

  # Déclaré sans condition : zsh-syntax-highlighting ne crée ZSH_HIGHLIGHT_STYLES
  # qu'au premier prompt et ne remplit ensuite que les clés VIDES (`:=`). Avec
  # l'ancien test `${+ZSH_HIGHLIGHT_STYLES}`, nos couleurs étaient sautées au
  # démarrage et les commandes restaient en vert ANSI par défaut.
  typeset -gA ZSH_HIGHLIGHT_STYLES
  ZSH_HIGHLIGHT_STYLES[command]="fg=${PYWAL_ACCENT_READABLE}"
  ZSH_HIGHLIGHT_STYLES[alias]="fg=${PYWAL_ACCENT_READABLE}"
  ZSH_HIGHLIGHT_STYLES[builtin]="fg=${PYWAL_ACCENT_READABLE}"
  ZSH_HIGHLIGHT_STYLES[function]="fg=${PYWAL_ACCENT_READABLE}"
  ZSH_HIGHLIGHT_STYLES[precommand]="fg=${PYWAL_ACCENT_READABLE},underline"
  ZSH_HIGHLIGHT_STYLES[unknown-token]="fg=${PYWAL_ERR_COLOR}"

  if (( $+functions[p10k] )) && (( _PYWAL_RELOADING == 0 )); then
    _PYWAL_RELOADING=1
    __prompt_pastilles
    p10k reload >/dev/null 2>&1
    _PYWAL_RELOADING=0
  fi
}

__pywal_refresh_prompt() {
  local colors_file="$(__pywal_colors_file)"
  [[ -r "$colors_file" ]] || return 0

  local mtime=0
  if (( $+commands[zstat] )); then
    local -a st
    if zstat -A st +mtime -- "$colors_file" 2>/dev/null; then
      mtime=${st[1]:-0}
    fi
  else
    mtime=$(stat -c %Y -- "$colors_file" 2>/dev/null || echo 0)
  fi

  local island_colors="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/colors.json"
  if [[ -r "$island_colors" ]]; then
    local -a ist
    zstat -A ist +mtime -- "$island_colors" 2>/dev/null && mtime="${mtime}.${ist[1]:-0}"
  fi

  local p10k_mat="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/p10k-material.zsh"
  if [[ -r "$p10k_mat" ]]; then
    local -a pst
    zstat -A pst +mtime -- "$p10k_mat" 2>/dev/null && mtime="${mtime}.${pst[1]:-0}"
  fi

  if [[ "$mtime" != "${_PYWAL_COLORS_MTIME:-0}" ]]; then
    _PYWAL_COLORS_MTIME=$mtime
    __pywal_apply_colors
  fi
}

__pywal_refresh_prompt
add-zsh-hook precmd __pywal_refresh_prompt

export MOZ_ENABLE_WAYLAND=0

# Added by LM Studio CLI (lms)
export PATH="$PATH:/home/your-user/.lmstudio/bin"
# End of LM Studio CLI section
alias qwen='ollama run --think=false huihui_ai/qwen3-abliterated:8b'

alias classer='/home/your-user/.config/Scripts/media/classer.py'
alias range='/home/your-user/.config/Scripts/media/classer.py'

# Confidentialité de l'historique : une commande qui commence par un espace n'y entre pas, et celles qui portent un
# secret en clair (jeton, mot de passe, en-tête d'autorisation) ne sont jamais enregistrées dans ~/.zsh_history.
setopt HIST_IGNORE_SPACE
zshaddhistory() {
  [[ $1 =~ '(X-Gotify-Key|Authorization:|[Pp]assword=|passwd=|--password|[Tt]oken=|api[_-]?key=|SECRET=)' ]] && return 1
  return 0
}

# Fait trembler la fenêtre kitty quand une commande échoue (effet « screen-shake », voir kitty/nouveautes.conf).
if [[ -n $KITTY_WINDOW_ID ]]; then
  __secousse_avant() { __secousse_lancee=1 }
  __secousse_apres() {
    local s=$?
    (( __secousse_lancee && s != 0 && s != 130 && s != 148 )) && printf '\a'
    __secousse_lancee=0
    return $s
  }
  autoload -Uz add-zsh-hook
  add-zsh-hook preexec __secousse_avant
  add-zsh-hook precmd __secousse_apres
fi
