# prompt-pastilles.zsh — chargé par ~/.zshrc après ~/.p10k.zsh : prompt en pastilles arrondies sur une ligne (style « verre » ; coupé par terminal-glass.sh off).
# Couleurs = couleurs ANSI du terminal (elles suivent la palette pywal).
typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(context dir vcs prompt_char)
# À droite, seulement quand il y a quelque chose à dire : pastille d'erreur et durée des commandes de plus de 3 s.
typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(status command_execution_time)
typeset -g POWERLEVEL9K_STATUS_ERROR=true
typeset -g POWERLEVEL9K_STATUS_OK_PIPE=false
typeset -g POWERLEVEL9K_PROMPT_ADD_NEWLINE=false
typeset -g POWERLEVEL9K_LEFT_PROMPT_FIRST_SEGMENT_START_SYMBOL=$''
typeset -g POWERLEVEL9K_LEFT_SEGMENT_SEPARATOR=$''
typeset -g POWERLEVEL9K_LEFT_SUBSEGMENT_SEPARATOR=' '
typeset -g POWERLEVEL9K_LEFT_PROMPT_LAST_SEGMENT_END_SYMBOL=' '
# Pastille 1 : utilisateur, texte sombre sur le vert du terminal
typeset -g POWERLEVEL9K_ALWAYS_SHOW_CONTEXT=true
typeset -g POWERLEVEL9K_CONTEXT_TEMPLATE='%n'
typeset -g POWERLEVEL9K_CONTEXT_{DEFAULT,SUDO}_CONTENT_EXPANSION='${P9K_CONTENT}'
typeset -g POWERLEVEL9K_CONTEXT_{DEFAULT,SUDO}_VISUAL_IDENTIFIER_EXPANSION=''
typeset -g POWERLEVEL9K_CONTEXT_{DEFAULT,SUDO,ROOT,REMOTE,REMOTE_SUDO}_BACKGROUND=2
typeset -g POWERLEVEL9K_CONTEXT_{DEFAULT,SUDO,ROOT,REMOTE,REMOTE_SUDO}_FOREGROUND=0
# Pastille 2 : dossier, sur le gris du terminal
typeset -g POWERLEVEL9K_DIR_BACKGROUND=8
typeset -g POWERLEVEL9K_DIR_FOREGROUND=15
typeset -g POWERLEVEL9K_DIR_SHORTENED_FOREGROUND=7
typeset -g POWERLEVEL9K_DIR_ANCHOR_FOREGROUND=15
typeset -g POWERLEVEL9K_DIR_ANCHOR_BOLD=true
# Git : même pastille grise
typeset -g POWERLEVEL9K_VCS_BACKGROUND=8
# Le caractère d'invite reste hors pastille
typeset -g POWERLEVEL9K_PROMPT_CHAR_BACKGROUND=
# Couleurs et pastilles Material (palette de l'île) : généré par generate-material-apps.sh ; sans ce fichier, les ANSI ci-dessus restent.
[[ -r ${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/p10k-material.zsh ]] && source ${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/p10k-material.zsh
