#!/usr/bin/env bash
# hypr-safe-reload.sh — recharge Hyprland sans risquer de casser la session.
#   (sans argument) / reload : vérifie la syntaxe de tous les .lua, recharge, lit « hyprctl configerrors » ;
#                              en cas d'erreur, remet la dernière configuration qui avait chargé sans erreur et recharge.
#   check                    : vérification de syntaxe seule (rien n'est rechargé).
#   snapshot                 : mémorise l'état actuel comme « dernière bonne configuration ».
# Dernière bonne configuration : ~/.cache/hypr/derniere-bonne.tar.gz (toute la config hypr, sans les sauvegardes).
set -u

HYPR="$HOME/.config/hypr"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr"
BONNE="$CACHE/derniere-bonne.tar.gz"
mkdir -p "$CACHE"

notifier() { notify-send -a "Hyprland" -i video-display -t "${3:-4000}" "$1" "$2" >/dev/null 2>&1 || true; }

# Syntaxe de chaque fichier Lua ; affiche le premier fichier fautif.
verifier_syntaxe() {
    local f
    while IFS= read -r f; do
        if ! luac -p "$f" 2>"$CACHE/erreur-syntaxe.txt"; then
            printf '%s\n%s\n' "$f" "$(head -n 2 "$CACHE/erreur-syntaxe.txt")"
            return 1
        fi
    done < <(find "$HYPR" -name '*.lua' -not -path '*/.git/*')
    return 0
}

memoriser() {
    tar -czf "$BONNE.tmp" -C "$HOME/.config" hypr 2>/dev/null && mv -f "$BONNE.tmp" "$BONNE"
}

restaurer() {
    [[ -f "$BONNE" ]] || return 1
    tar -xzf "$BONNE" -C "$HOME/.config"
}

case "${1:-reload}" in
    check)
        if erreur="$(verifier_syntaxe)"; then echo "Syntaxe correcte."; else echo "$erreur"; exit 1; fi
        ;;
    snapshot)
        memoriser && echo "Configuration mémorisée."
        ;;
    reload)
        if ! erreur="$(verifier_syntaxe)"; then
            notifier "Config Hyprland : erreur de syntaxe" "Rien n'a été rechargé.\n$erreur" 9000
            echo "$erreur" >&2
            exit 1
        fi
        hyprctl reload >/dev/null 2>&1
        sleep 1.2
        erreurs="$(hyprctl configerrors 2>/dev/null | sed '/^$/d')"
        if [[ -n "$erreurs" ]]; then
            if restaurer; then
                hyprctl reload >/dev/null 2>&1
                notifier "Config Hyprland : retour arrière" "Erreur au chargement, dernière bonne configuration remise.\n$(echo "$erreurs" | head -n 3)" 10000
            else
                notifier "Config Hyprland : erreur" "$(echo "$erreurs" | head -n 3)\n(aucune sauvegarde pour revenir en arrière)" 10000
            fi
            echo "$erreurs" >&2
            exit 1
        fi
        memoriser
        echo "Rechargé sans erreur."
        ;;
    *)
        echo "Usage : $0 [reload|check|snapshot]" >&2
        exit 2
        ;;
esac
