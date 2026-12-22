#!/bin/bash
# ========================================
# ALIASES DE BASE
# ========================================

# Navigation
alias ..='cd ..'    # Retour d'un niveau

# Dossiers rapides
alias dl='cd ~/Téléchargements' # Téléchargements
alias videos='cd ~/Vidéos'
alias docs='cd ~/Documents'
alias img='cd ~/Images'
alias config='cd ~/.config'
alias scripts='cd ~/.config/Scripts'


# ls amélioré
alias ll='ls -alF' # Liste détaillée avec tous les fichiers
alias la='ls -A'
alias l='ls -CF'

# cat amélioré avec bat (sans supprimer le cat classique)
alias batcat='bat --paging=never'

# Sécurité
alias rm='rm -i' # Suppression avec confirmation
alias cp='cp -i' # Copie avec confirmation
alias mv='mv -i' # Déplacement avec confirmation
alias mkdir='mkdir -p' # Création récursive même si le dossier existe déjà

# Recherche
alias grep='grep --color=auto' # Recherche avec coloration

# Système
alias df='df -h' # Disque
alias du='du -h' # Disque utilisé
alias free='free -h' # Mémoire libre

# Git basique
alias gs='git status' # État du dépôt
alias gcm='git commit -m' # Valider les modifications


# Redémarrage rapide
alias reloadb='source ~/.bashrc' # Recharger le fichier de configuration
alias reloadz='source ~/.zshrc'
alias thumbreset='~/.config/Scripts/thunar-thumbs-reset.sh'
# Pacman avec options
alias s='sudo pacman -S' # Installer un paquet
alias r='sudo pacman -R' # Supprimer un paquet
alias rns='sudo pacman -Rs' # Supprimer un paquet et ses dépendances
alias sy='sudo pacman -Syu' # Mettre à jour le système (évite les partial upgrades)
alias ss='pacman -Ss' # Rechercher un paquet
alias si='pacman -Si' # Afficher les détails d'un paquet
# Yay avec options
alias ys='yay -S' # Installer un paquet
alias yr='yay -R' # Supprimer un paquet
alias yrns='yay -Rns' # Supprimer un paquet et ses dépendances
alias ysy='yay -Syu' # Mettre à jour le système (évite les partial upgrades)
alias yss='yay -Ss' # Rechercher un paquet
alias ysi='yay -Si' # Afficher les détails d'un paquet
# Utilitaires rapides
alias x='exit' # Quitter le shell
alias c='clear' # Effacer l'écran
alias portfoliodev='cd /home/your-user/Projets/portfolio && export PATH=/home/your-user/.nvm/versions/node/v24.15.0/bin:$PATH && npm run dev -- -H 0.0.0.0 -p 3000'

# Scripts
alias saveconfig="/home/your-user/.config/Scripts/system/sauvegarde/saveconfig.sh"
alias maj-proton-pass="$HOME/.config/Scripts/system/outils/maj-proton-pass.sh"
alias clean='/home/your-user/.config/Scripts/system/outils/cleanup-system.sh'
alias wall1080='~/.config/Scripts/wallpaper/wallpaper-1080p.sh'
alias saveusb='~/.config/Scripts/system/sauvegarde/backup-usb.sh'
alias saveobs='~/.config/Scripts/system/sauvegarde/backup-obsidian.sh'
# Copie du home sur la clé USB chiffrée SCoffre (sans VM, caches, téléchargements, corbeille ni outils re-téléchargeables)
savehome() {
    mountpoint -q /run/media/your-user/s || { echo "Clé USB chiffrée non ouverte (/run/media/your-user/s)."; return 1; }
    rsync -aHAX --info=progress2 --exclude=vmware --exclude=.cache --exclude=Téléchargements --exclude=.local/share/Trash \
        --exclude=.rustup --exclude=.npm --exclude=aur --exclude=.local/share/pnpm \
        ~/ /run/media/your-user/s/sauvegarde-home/
}
alias screenlock='sleep 5 && grim -o "$(hyprctl monitors -j | jq -r '"'"'.[0].name'"'"')" hyprlock5.png'

# --- VPN maison WireGuard (alias vpnon / vpnoff) ---
vpnon()  { local c=$(sudo bash -c 'ls /etc/wireguard/*.conf 2>/dev/null | head -1'); [ -n "$c" ] && { sudo wg-quick up "$c" && echo "✅ VPN activé ($(basename "$c"))"; } || echo "❌ Aucune config WireGuard dans /etc/wireguard/"; }
vpnoff() { local c=$(sudo bash -c 'ls /etc/wireguard/*.conf 2>/dev/null | head -1'); [ -n "$c" ] && { sudo wg-quick down "$c" && echo "✅ VPN désactivé"; } || echo "❌ Aucune config WireGuard"; }
vpnstatus() { sudo wg show 2>/dev/null || echo "VPN inactif"; }




# ─── ProtonVPN : changement rapide de pays (distinct de vpnon/vpnoff qui
# gèrent le WireGuard maison ci-dessus) ────────────────────────────────
vpn() {
  case "$1" in
    is|islande)   protonvpn connect --country IS ;;
    us|usa)       protonvpn connect --country US ;;
    off|stop)     protonvpn disconnect ;;
    status|st)    protonvpn status ;;
    *) echo "Usage: vpn {is|us|off|status}"; echo "  is  : Islande (serveur le plus rapide)"; echo "  us  : USA (serveur le plus rapide)" ;;
  esac
}

# ─── Batterie : gestion du seuil de charge ─────────────────────────────
battery() { ~/.config/Scripts/system/alimentation/battery-limit.sh "$@"; }

# Série en cours : rouvre l'épisode là où on s'est arrêté, ou le suivant s'il était fini.
alias reprendre='~/.config/Scripts/mpv/mpv-reprendre.sh'

# Fichiers en double (contenu identique) : doublons DOSSIER  ·  -c = proposer la corbeille
alias doublons="$HOME/.config/Scripts/system/fichiers/doublons.sh"

# SSH : les serveurs ne connaissent pas le terminal kitty (TERM=xterm-kitty) et nano, top, etc. refusent de
# démarrer (« Error opening terminal: xterm-kitty »). On annonce un terminal standard au serveur, seulement
# pour cette connexion (une fonction, donc aussi utilisée par serv).
ssh() {
    if [ "$TERM" = "xterm-kitty" ]; then TERM=xterm-256color command ssh "$@"; else command ssh "$@"; fi
}

# eza remplace ls, fd remplace find (seulement si installés ; les scripts ne sont pas touchés, seuls les alias interactifs)
if command -v eza >/dev/null 2>&1; then
    alias ls='eza --icons --group-directories-first'
    alias ll='eza -alF --icons --group-directories-first --git'
    alias la='eza -a --icons --group-directories-first'
    alias l='eza -F --icons --group-directories-first'
fi
command -v fd >/dev/null 2>&1 && alias find='fd'

# --- Invités WireGuard (menu : créer / voir / supprimer, services en liste numérotée) ---
vpninvite() { unlockhomelab || return 1; ~/.config/Scripts/system/vpn/wg-guest.sh "$@"; }

# Mails Gmail via himalaya
alias mails='himalaya envelope list'
alias lire='himalaya message read'
alias ecrire='~/.config/Scripts/system/outils/mail-ecrire.sh ecrire'
alias repondre='~/.config/Scripts/system/outils/mail-ecrire.sh repondre'
