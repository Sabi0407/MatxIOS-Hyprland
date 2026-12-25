#!/bin/bash
# espace-travail-hyprland.sh — crée ou met à jour l'espace de travail de la config (~/Projets/hyprland-config-workspace) :
# des liens symboliques rangés par thème vers les vrais dossiers (~/.config, /etc, ~/dotfiles), un README et le fichier
# .code-workspace de VSCodium. Super+Ctrl+E l'ouvre ; --no-open met seulement à jour (sans changer de bureau).
set -euo pipefail

WORKDIR="${HYPR_CFG_WORKDIR:-$HOME/Projets/hyprland-config-workspace}"
OPEN_WORKSPACE="${HYPR_CFG_OPEN:-1}"

case "${1:-}" in
  --no-open) OPEN_WORKSPACE=0 ;;
  -h|--help)
    cat <<'USAGE'
Usage: espace-travail-hyprland.sh [--no-open]

Crée ou met à jour l'espace de travail Hyprland :
  ~/Projets/hyprland-config-workspace

Variables:
  HYPR_CFG_WORKDIR  Chemin de l'espace de travail
  HYPR_CFG_OPEN     1 ouvre l'éditeur (et le bureau HYPRCFG), 0 met seulement à jour
USAGE
    exit 0
    ;;
esac

mkdir -p "$WORKDIR"

# Lien $WORKDIR/<chemin> → <source> ; ne remplace jamais un vrai fichier ou dossier.
create_or_update_link() {
  local link_name="$1" src="$2"
  local link_path="$WORKDIR/$link_name" src_real target_real

  [[ -e "$src" ]] || return 0

  src_real="$(readlink -f "$src" 2>/dev/null || true)"
  [[ -n "$src_real" ]] || return 0
  mkdir -p "$(dirname "$link_path")"

  if [[ -L "$link_path" ]]; then
    target_real="$(readlink -f "$link_path" 2>/dev/null || true)"
    if [[ "$target_real" == "$src_real" ]]; then return 0; fi
    rm -f "$link_path"
  elif [[ -e "$link_path" ]]; then
    return 0
  fi

  ln -s "$src" "$link_path"
}

# Anciens liens à plat (avant le 24/12/2026) : retirés seulement s'ils sont des liens symboliques.
for old in hypr hypr-configs hypr-colors wal mpv kitty micro zathura aliases environment.d autostart \
           systemd-user applications scripts-hypr scripts-system scripts-pywal scripts-wallpaper scripts-quickshell \
           hyprland-docs dotfiles-logind-config logind-conf.d ly-config; do
  [[ -L "$WORKDIR/$old" ]] && rm -f "$WORKDIR/$old"
done
# Groupes numérotés (24/12/2026, matin) : vidés de leurs liens puis retirés s'ils sont vides.
for grp in 1-hyprland 2-quickshell 3-scripts 4-applis 5-session 6-systeme-root 7-sauvegarde; do
  [[ -d "$WORKDIR/$grp" && ! -L "$WORKDIR/$grp" ]] || continue
  find "$WORKDIR/$grp" -mindepth 1 -maxdepth 1 -type l -delete
  rmdir "$WORKDIR/$grp" 2>/dev/null || true
done

# Même rangement que les dépôts dotfiles et MatxIOS-Hyprland (Scripts/system/sauvegarde/organisation.py)
# Applis Electron : seulement les fichiers utiles (leurs dossiers font des centaines de Mo de caches). Anciens liens vers
# le dossier entier retirés avant (sinon mkdir passerait au travers du lien).
for old in applis/obsidian applis/vesktop applis/VSCodium; do [[ -L "$WORKDIR/$old" ]] && rm -f "$WORKDIR/$old"; done
create_or_update_link "applis/obsidian/obsidian.json" "$HOME/.config/obsidian/obsidian.json"
create_or_update_link "applis/vesktop/settings.json"  "$HOME/.config/vesktop/settings.json"
create_or_update_link "applis/vesktop/settings"       "$HOME/.config/vesktop/settings"
create_or_update_link "applis/vesktop/themes"         "$HOME/.config/vesktop/themes"
create_or_update_link "applis/VSCodium/User/settings.json" "$HOME/.config/VSCodium/User/settings.json"
create_or_update_link "applis/VSCodium/User/snippets"      "$HOME/.config/VSCodium/User/snippets"
create_or_update_link "hyprland/hypr"               "$HOME/.config/hypr"
create_or_update_link "hyprland/environment.d"      "$HOME/.config/environment.d"
create_or_update_link "quickshell"                  "$HOME/.config/quickshell"
create_or_update_link "scripts"                     "$HOME/.config/Scripts"
for a in btop fastfetch git kitty micro mpv spicetify spotify Thunar wal xfce4 zathura; do
  create_or_update_link "applis/$a"                 "$HOME/.config/$a"
done
for f in brave-origin-flags.conf spotify-flags.conf vesktop-flags.conf; do
  create_or_update_link "applis/$f"                 "$HOME/.config/$f"
done
for a in gtk-3.0 gtk-4.0 Kvantum qt5ct qt6ct xsettingsd; do
  create_or_update_link "apparence/$a"              "$HOME/.config/$a"
done
create_or_update_link "apparence/.gtkrc-2.0"        "$HOME/.gtkrc-2.0"
create_or_update_link "session/systemd-user"        "$HOME/.config/systemd/user"
create_or_update_link "session/autostart"           "$HOME/.config/autostart"
create_or_update_link "session/applications"        "$HOME/.local/share/applications"
create_or_update_link "session/aliases"             "$HOME/.config/aliases"
create_or_update_link "session/pipewire"            "$HOME/.config/pipewire"
for f in .zshrc .zshenv .profile .p10k.zsh; do create_or_update_link "session/shell/$f"          "$HOME/$f"; done
for f in mimeapps.list user-dirs.dirs user-dirs.locale xdg-terminals.list hyprland-xdg-terminals.list; do
  create_or_update_link "session/xdg/$f"            "$HOME/.config/$f"
done
create_or_update_link "systeme-root/greetd"         "/etc/greetd"
create_or_update_link "systeme-root/ly"             "/etc/ly"
create_or_update_link "systeme-root/logind.conf.d"  "/etc/systemd/logind.conf.d"
create_or_update_link "systeme-root/systemd-system/battery-charge-threshold.service" "/etc/systemd/system/battery-charge-threshold.service"
create_or_update_link "systeme-root/modprobe.d"     "/etc/modprobe.d"
create_or_update_link "dotfiles"                    "$HOME/dotfiles"

cat > "$WORKDIR/README.md" <<'EOF'
# Espace de travail Hyprland

Des liens symboliques, rangés par thème, vers les vrais dossiers (`~/.config`, `/etc`, `~/dotfiles`). Les dépôts GitHub
(dotfiles privé, MatxIOS-Hyprland public) ont le même rangement (`organisation.py liste` donne la correspondance).
Régénéré par `espace-travail-hyprland.sh` (Super+Ctrl+E) : modifier ce script plutôt que ce fichier.

| Dossier | Contenu |
|---|---|
| `hyprland` | `hypr` (hyprland.lua, configs/, colors/ du verrou de secours, shaders/, hypridle, lid.conf), `environment.d` |
| `quickshell` | `dynamique-island/` (l'île), `lock/` (verrouillage), `capture/` (Super+S), `ecrans/` (capot, HDMI), `banc/` (banc d'essai) |
| `scripts` | hypr, jellyfin, media, mpv, pywal, quickshell, system (rangé par thème), wallpaper |
| `applis` | btop, fastfetch, git, kitty, micro, mpv, obsidian, spicetify, spotify, Thunar, vesktop, VSCodium, wal, xfce4, zathura, `*-flags.conf` |
| `apparence` | `gtk-3.0`, `gtk-4.0`, `Kvantum`, `qt5ct`, `qt6ct`, `xsettingsd`, `.gtkrc-2.0` |
| `session` | `systemd-user`, `autostart`, `applications` (.desktop), `aliases`, `pipewire`, `shell/` (.zshrc…), `xdg/` |
| `systeme-root` | `greetd`, `ly`, `logind.conf.d`, `systemd-system`, `modprobe.d` : sous `/etc`, modifiables en sudo seulement |
| `dotfiles` | copie versionnée faite par `saveconfig`, rangée pareil (+ Hyprland-Docs, docs, screenshots) |

## Commandes utiles

```bash
bash ~/.config/Scripts/hypr/espace-travail-hyprland.sh --no-open
~/.config/Scripts/hypr/hypr-safe-reload.sh
hyprctl configerrors
bash ~/.config/Scripts/system/sauvegarde/saveconfig.sh --dry-run
bash ~/.config/Scripts/system/sauvegarde/saveconfig.sh
bash -n ~/.config/Scripts/hypr/*.sh ~/.config/Scripts/system/*/*.sh
~/.config/Scripts/system/ile/ile-deploy.sh restart
```

## Notes

- `quickshell/capture/dynamique-island` est un lien vers `../dynamique-island` : Quickshell ne résout pas les imports qui
  sortent du dossier du fichier lancé, l'outil de capture passe donc par ce lien. Ne pas le supprimer.
- L'île se modifie par `ile-deploy.sh` (copie, redémarrage, contrôle, retour arrière), jamais en écrivant dans ses fichiers
  pendant qu'elle tourne.
- `dotfiles` est une copie : modifier les fichiers de `~/.config`, puis lancer `saveconfig`.
EOF

# Serveur Lua (plugin lua-lsp de Claude, ou extension Lua de l'éditeur) : API de Hyprland (hl.*) connue grâce aux définitions
# livrées par Hyprland, global « mp » des scripts mpv déclaré, copie dotfiles/ et dossiers sans Lua ignorés,
# avertissement de style « lowercase-global » coupé (des dizaines dans uosc, bruit envoyé à Claude après chaque modification).
cat > "$WORKDIR/.luarc.json" <<'EOF'
{
  "$schema": "https://raw.githubusercontent.com/LuaLS/vscode-lua/master/setting/schema.json",
  "runtime.version": "Lua 5.4",
  "workspace.library": ["/usr/share/hypr/stubs"],
  "workspace.checkThirdParty": false,
  "workspace.ignoreDir": [".git", "dotfiles", "scripts", "apparence", "session", "systeme-root"],
  "diagnostics.globals": ["mp"],
  "diagnostics.disable": ["lowercase-global"]
}
EOF

cat > "$WORKDIR/hyprland-config.code-workspace" <<'EOF'
{
  "folders": [
    { "name": "Espace de travail", "path": "." }
  ],
  "settings": {
    "files.exclude": {
      "**/.git": true,
      "**/__pycache__": true,
      "**/node_modules": true,
      "**/capture/dynamique-island": true
    },
    "search.exclude": {
      "**/capture/dynamique-island": true,
      "dotfiles/hyprland": true,
      "dotfiles/quickshell": true,
      "dotfiles/scripts": true,
      "dotfiles/applis": true,
      "dotfiles/apparence": true,
      "dotfiles/session": true,
      "dotfiles/systeme-root": true,
      "dotfiles/.git": true,
      "dotfiles/wallpapers": true,
      "dotfiles/screenshots": true,
      "dotfiles/Hyprland-Docs/Images": true,
      "applis/wal/cache": true
    },
    "files.associations": {
      "*.conf": "properties",
      "*.jsonc": "jsonc",
      "*.rasi": "css"
    }
  },
  "tasks": {
    "version": "2.0.0",
    "tasks": [
      {
        "label": "Hyprland : erreurs de configuration",
        "type": "shell",
        "command": "hyprctl configerrors",
        "problemMatcher": []
      },
      {
        "label": "Hyprland : rechargement sûr",
        "type": "shell",
        "command": "~/.config/Scripts/hypr/hypr-safe-reload.sh",
        "problemMatcher": []
      },
      {
        "label": "Scripts : vérifier la syntaxe bash",
        "type": "shell",
        "command": "bash -n ~/.config/Scripts/hypr/*.sh ~/.config/Scripts/system/*/*.sh",
        "problemMatcher": []
      },
      {
        "label": "Saveconfig : essai à blanc",
        "type": "shell",
        "command": "bash ~/.config/Scripts/system/sauvegarde/saveconfig.sh --dry-run",
        "problemMatcher": []
      },
      {
        "label": "Espace de travail : régénérer",
        "type": "shell",
        "command": "bash ~/.config/Scripts/hypr/espace-travail-hyprland.sh --no-open",
        "problemMatcher": []
      }
    ]
  }
}
EOF

if [[ "$OPEN_WORKSPACE" == "1" ]]; then
  if command -v hyprctl >/dev/null 2>&1; then
    hyprctl eval 'local d = hl.dsp.focus({ workspace = "name:HYPRCFG" }); hl.dispatch(d)' >/dev/null 2>&1 || true
  fi
  if command -v codium >/dev/null 2>&1; then
    codium "$WORKDIR/hyprland-config.code-workspace" >/dev/null 2>&1 &
  elif command -v code >/dev/null 2>&1; then
    code "$WORKDIR/hyprland-config.code-workspace" >/dev/null 2>&1 &
  elif command -v thunar >/dev/null 2>&1; then
    thunar "$WORKDIR" >/dev/null 2>&1 &
  fi
fi

printf '%s\n' "$WORKDIR"
