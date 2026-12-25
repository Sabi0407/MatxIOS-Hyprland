#!/usr/bin/env bash
# verif-ile.sh — vérifie la config Quickshell / Hyprland avant de redémarrer l'île.
#   erreurs de syntaxe (qmllint, bash -n, luajit, python), fichiers QML jamais utilisés, fonctions IPC sans appelant,
#   scripts jamais référencés. Code de sortie 1 s'il y a une erreur de syntaxe ; le reste n'est qu'informatif.
set -u
ILE="$HOME/.config/quickshell/dynamique-island"
CFG="$HOME/.config"
err=0
say() { printf '%s\n' "$*"; }

say "== QML (qmllint) =="
n=0
while IFS= read -r f; do
  out="$(qmllint "$f" 2>&1 | grep -E '^Error' || true)"
  [ -n "$out" ] && { say "$f"; say "$out"; n=$((n + 1)); }
done < <(find "$ILE" "$CFG/quickshell/lock" "$CFG/quickshell"/*.qml -name '*.qml' 2>/dev/null)
say "$n fichier(s) en erreur"; [ "$n" -gt 0 ] && err=1

say "== Scripts shell / python =="
n=0
while IFS= read -r f; do
  case "$f" in
    *.py) python3 -m py_compile "$f" >/dev/null 2>&1 || { say "py: $f"; n=$((n + 1)); } ;;
    *) head -n1 "$f" | grep -q 'zsh' && continue; bash -n "$f" 2>/dev/null || { say "sh: $f"; n=$((n + 1)); } ;;
  esac
done < <(find "$CFG/Scripts" "$ILE/scripts" -type f \( -name '*.sh' -o -name '*.py' \))
say "$n script(s) en erreur"; [ "$n" -gt 0 ] && err=1

say "== Lua (Hyprland) =="
n=0
for f in "$CFG"/hypr/configs/*.lua "$CFG"/hypr/configs/runtime/*.lua "$CFG"/hypr/hyprland.lua; do
  [ -f "$f" ] || continue
  luajit -e "assert(loadfile('$f'))" >/dev/null 2>&1 || { say "$f"; n=$((n + 1)); }
done
say "$n fichier(s) en erreur"; [ "$n" -gt 0 ] && err=1

say "== QML jamais référencés (informatif) =="
for f in $(find "$ILE" -name '*.qml' ! -name shell.qml); do
  b="$(basename "$f" .qml)"
  grep -rwl --include='*.qml' --include=qmldir "$b" "$ILE" | grep -qv "^$f$" || say "$f"
done

say "== Fonctions IPC sans appelant (informatif) =="
# Les fonctions IPC de l'île sont dans ipc/IslandIpc.qml depuis le 23/12/2026 (plus dans shell.qml, devenu une racine
# minimale le 25/12/2026 : le contenu est dans Racine.qml).
ipc_ile="$ILE/ipc/IslandIpc.qml"; [ -f "$ipc_ile" ] || ipc_ile="$ILE/shell.qml"
sed -n '/IpcHandler/,/^    }/p' "$ipc_ile" | grep -oE 'function [A-Za-z]+' | awk '{print $2}' | sort -u | while read -r fn; do
  grep -rwF "$fn" "$CFG/hypr" "$CFG/Scripts" "$ILE" "$CFG"/quickshell/*.qml 2>/dev/null | grep -vq "function $fn" || say "$fn"
done

say "== Scripts jamais référencés (informatif) =="
find "$CFG/Scripts" -type f \( -name '*.sh' -o -name '*.py' \) | while read -r s; do
  b="$(basename "$s")"
  grep -rF "$b" "$CFG/hypr" "$CFG/quickshell" "$CFG/Scripts" "$CFG/systemd/user" "$CFG/autostart" "$HOME/.local/share/applications" "$CFG/mimeapps.list" "$CFG/Thunar" "$HOME/.config/systemd" "$HOME/.local/share/Thunar" 2>/dev/null \
    | grep -qv "^$s:" || say "$s"
done

[ "$err" -eq 0 ] && say "OK : aucune erreur de syntaxe." || say "ERREURS à corriger avant de redémarrer l'île."
exit "$err"
