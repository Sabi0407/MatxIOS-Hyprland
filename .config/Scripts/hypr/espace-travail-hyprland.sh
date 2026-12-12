#!/bin/bash
set -euo pipefail

WORKDIR="${HYPR_CFG_WORKDIR:-$HOME/Projets/hyprland-config-workspace}"
OPEN_WORKSPACE="${HYPR_CFG_OPEN:-1}"

case "${1:-}" in
  --no-open)
    OPEN_WORKSPACE=0
    ;;
  -h|--help)
    cat <<'USAGE'
Usage: espace-travail-hyprland.sh [--no-open]

Crée ou met à jour le workspace Hyprland :
  ~/Projets/hyprland-config-workspace

Variables:
  HYPR_CFG_WORKDIR  Chemin du workspace
  HYPR_CFG_OPEN     1 ouvre l'éditeur/fichiers, 0 crée seulement
USAGE
    exit 0
    ;;
esac

mkdir -p "$WORKDIR"

create_or_update_link() {
  local link_name="$1"
  local src="$2"
  local link_path="$WORKDIR/$link_name"
  local src_real target_real

  [[ -e "$src" ]] || return 0

  src_real="$(readlink -f "$src" 2>/dev/null || true)"
  [[ -n "$src_real" ]] || return 0

  if [[ -L "$link_path" ]]; then
    target_real="$(readlink -f "$link_path" 2>/dev/null || true)"
    if [[ "$target_real" == "$src_real" ]]; then
      return 0
    fi
    rm -f "$link_path"
  elif [[ -e "$link_path" ]]; then
    # Ne remplace pas un fichier/dossier reel deja present dans le workspace.
    return 0
  fi

  ln -s "$src" "$link_path"
}

create_or_update_link "hypr" "$HOME/.config/hypr"
create_or_update_link "hypr-configs" "$HOME/.config/hypr/configs"
create_or_update_link "hypr-colors" "$HOME/.config/hypr/colors"
create_or_update_link "quickshell" "$HOME/.config/quickshell"
create_or_update_link "wal" "$HOME/.config/wal"
create_or_update_link "mpv" "$HOME/.config/mpv"
create_or_update_link "kitty" "$HOME/.config/kitty"
create_or_update_link "micro" "$HOME/.config/micro"
create_or_update_link "zathura" "$HOME/.config/zathura"
create_or_update_link "aliases" "$HOME/.config/aliases"
create_or_update_link "environment.d" "$HOME/.config/environment.d"
create_or_update_link "autostart" "$HOME/.config/autostart"
create_or_update_link "systemd-user" "$HOME/.config/systemd/user"
create_or_update_link "applications" "$HOME/.local/share/applications"
create_or_update_link "scripts-hypr" "$HOME/.config/Scripts/hypr"
create_or_update_link "scripts-system" "$HOME/.config/Scripts/system"
create_or_update_link "scripts-pywal" "$HOME/.config/Scripts/pywal"
create_or_update_link "scripts-wallpaper" "$HOME/.config/Scripts/wallpaper"
create_or_update_link "scripts-quickshell" "$HOME/.config/Scripts/quickshell"
create_or_update_link "dotfiles" "$HOME/dotfiles"
create_or_update_link "hyprland-docs" "$HOME/dotfiles/Hyprland-Docs"
create_or_update_link "dotfiles-logind-config" "$HOME/dotfiles/logind-config"
create_or_update_link "logind-conf.d" "/etc/systemd/logind.conf.d"
create_or_update_link "ly-config" "/etc/ly"

cat > "$WORKDIR/README.md" <<'EOF'
# Espace de travail Hyprland

Ce dossier centralise les fichiers utiles pour travailler sur la session Hyprland.
La majorité des entrées sont des liens symboliques vers les vrais fichiers dans
`~/.config`, `/etc` ou `~/dotfiles`.

## Configuration principale

- hypr (hyprland.lua, hypridle.conf, lid.conf)
- hypr-configs
- hypr-colors
- hypr/configs
- hypr/colors

## Interface

- quickshell
- hypr
- wal
- mpv
- kitty
- micro
- zathura

## Scripts

- scripts-hypr
- scripts-system
- scripts-pywal
- scripts-wallpaper
- scripts-quickshell

## Sauvegarde et restauration

- scripts-system (saveconfig.sh, backup-usb.sh, restore-usb.sh, usb-backup.conf)
- dotfiles
- hyprland-docs
- dotfiles-logind-config

## Système lié à Hyprland

- logind-conf.d
- ly-config
- systemd-user
- aliases
- environment.d
- autostart
- applications

## Commandes utiles

```bash
bash ~/.config/Scripts/hypr/espace-travail-hyprland.sh --no-open
bash ~/.config/Scripts/system/sauvegarde/saveconfig.sh --dry-run
bash ~/.config/Scripts/system/sauvegarde/saveconfig.sh
bash ~/.config/Scripts/system/sauvegarde/backup-usb.sh --dry-run
bash -n ~/.config/Scripts/hypr/*.sh ~/.config/Scripts/system/*/*.sh
hyprctl configerrors
hyprctl monitors -j
hyprctl clients -j
```

## Notes

- Ne pas supprimer les liens symboliques sans vérifier la cible avec `readlink -f`.
- Les fichiers dans `logind-conf.d` et `ly-config` sont sous `/etc`; leur modification
  demande souvent les droits administrateur.
- `saveusb` sauvegarde déjà `logind-conf.d` vers `dotfiles/logind-config`.
- `saveconfig` sauvegarde surtout `~/.config`; vérifier les chemins `/etc` à part.

EOF

cat > "$WORKDIR/hyprland-config.code-workspace" <<EOF
{
  "folders": [
    { "name": "workspace", "path": "." },
    { "name": "hypr", "path": "hypr" },
    { "name": "hypr-configs", "path": "hypr-configs" },
    { "name": "scripts-hypr", "path": "scripts-hypr" },
    { "name": "scripts-system", "path": "scripts-system" },
    { "name": "quickshell", "path": "quickshell" },
    { "name": "dotfiles", "path": "dotfiles" },
    { "name": "hyprland-docs", "path": "hyprland-docs" },
    { "name": "logind-conf.d", "path": "logind-conf.d" }
  ],
  "settings": {
    "files.exclude": {
      "**/.git": true,
      "**/.cache": true,
      "**/node_modules": true
    },
    "search.exclude": {
      "dotfiles/.git": true,
      "dotfiles/wallpapers": true,
      "hyprland-docs/Images": true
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
        "label": "Hyprland: configerrors",
        "type": "shell",
        "command": "hyprctl configerrors",
        "problemMatcher": []
      },
      {
        "label": "Scripts: bash -n",
        "type": "shell",
        "command": "bash -n scripts-hypr/*.sh scripts-system/*.sh",
        "problemMatcher": []
      },
      {
        "label": "Saveconfig: dry-run",
        "type": "shell",
        "command": "bash scripts-system/saveconfig.sh --dry-run",
        "problemMatcher": []
      },
      {
        "label": "Workspace: refresh links",
        "type": "shell",
        "command": "bash ~/.config/Scripts/hypr/espace-travail-hyprland.sh --no-open",
        "problemMatcher": []
      }
    ]
  }
}
EOF

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl eval 'local d = hl.dsp.focus({ workspace = "name:HYPRCFG" }); hl.dispatch(d)' >/dev/null 2>&1 || true
fi

if [[ "$OPEN_WORKSPACE" == "1" ]]; then
  if command -v codium >/dev/null 2>&1; then
    codium "$WORKDIR/hyprland-config.code-workspace" >/dev/null 2>&1 &
  elif command -v code >/dev/null 2>&1; then
    code "$WORKDIR/hyprland-config.code-workspace" >/dev/null 2>&1 &
  elif command -v thunar >/dev/null 2>&1; then
    thunar "$WORKDIR" >/dev/null 2>&1 &
  fi
fi

printf '%s\n' "$WORKDIR"
