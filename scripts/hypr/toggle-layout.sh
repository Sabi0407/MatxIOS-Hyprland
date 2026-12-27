#!/bin/bash
# Disposition du BUREAU COURANT (Super+Y : sélecteur de l'île ; Super+Y maintenu : retour à la disposition par défaut).
#   toggle-layout.sh NOM      lua:grille | dwindle | master | scrolling | monocle
#   toggle-layout.sh NOM N    même chose pour le bureau N, sans y aller et sans message (vue d'ensemble, Super+Alt+Espace)
#   toggle-layout.sh defaut   disposition par défaut (look.lua, Réglages › Fenêtres) : le bureau suit de nouveau ce réglage
#   toggle-layout.sh etat     affiche « bureau<TAB>disposition<TAB>disposition par défaut » (lu par Singletons/Dispositions.qml)
# Le choix est mémorisé par bureau (hypr/configs/runtime/layouts-bureaux.tsv, relu par workspaces.lua) : il survit aux
# rechargements de la config et aux redémarrages. Les autres bureaux gardent leur propre disposition.
# Hyprland est configuré en Lua : « hyprctl keyword » n'existe plus, on passe par « hyprctl eval ».
set -u

MEMOIRE="$HOME/.config/hypr/configs/runtime/layouts-bureaux.tsv"
dire() { "$HOME/.config/Scripts/hypr/osd-aide.sh" "$1" "$2"; }

IFS=$'\t' read -r ws actuel < <(hyprctl activeworkspace -j | jq -r '[.id, .tiledLayout] | @tsv')
defaut=$(hyprctl getoption general:layout -j | jq -r '.str')

demande="${1:-etat}"
[ -n "${2:-}" ] && ws="$2"
case "$demande" in
    etat) printf '%s\t%s\t%s\n' "$ws" "$actuel" "$defaut"; exit 0 ;;
    defaut) nouveau="$defaut" ;;
    lua:grille|dwindle|master|scrolling|monocle) nouveau="$demande" ;;
    *) echo "disposition inconnue : $demande" >&2; exit 2 ;;
esac

if ! [[ "$ws" =~ ^[0-9]+$ ]] || (( ws < 1 || ws > 10 )); then
    dire "Seuls les bureaux 1 à 10 ont une disposition" layers
    exit 0
fi

[ "$(hyprctl eval "hl.workspace_rule({ workspace = $ws, layout = '$nouveau' })" 2>/dev/null)" = "ok" ] || exit 1

mkdir -p "$(dirname "$MEMOIRE")"
{
    grep -v -P "^${ws}\t" "$MEMOIRE" 2>/dev/null
    [ "$demande" = defaut ] || printf '%s\t%s\n' "$ws" "$nouveau"
} > "$MEMOIRE.tmp"
mv -f "$MEMOIRE.tmp" "$MEMOIRE"

# Mêmes noms que le sélecteur (Singletons/Dispositions.qml) ; icônes dispo-* dans GlyphIcon.qml.
case "$nouveau" in
    lua:grille) nom="Cases égales";      icone=dispo-grille ;;
    dwindle)    nom="Partage";           icone=dispo-partage ;;
    master)     nom="Principale + pile"; icone=dispo-principale ;;
    scrolling)  nom="Défilant";          icone=dispo-defilant ;;
    monocle)    nom="Une à la fois";     icone=dispo-monocle ;;
esac
[ -n "${2:-}" ] || dire "Bureau $ws  ·  $nom" "$icone"
