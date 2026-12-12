#!/bin/bash
# hyprlock-info.sh — infos de l'écran de verrouillage (hyprlock.conf).
#
#   greet     accueil selon l'heure, puis « Absent depuis 1 h 05 »
#   notifs    notifications arrivées depuis le verrouillage (île : notifCount)
#   homelab   état des services (seulement sur le LAN maison / Home VPN)
#   np-title  titre en cours (fichier écrit par l'île), avec le logo de la source
#   np-artist artiste
#   np-art    chemin de la pochette (image reload_cmd), image vide sinon
#   battery   batterie discrète « 󰁿 62 % »
#   uptime    « allumé depuis 8 h 55 », sous la capsule
#   date      « samedi 11 octobre », sous l'heure
#   yubikey   « YubiKey absente · tape ton code » quand aucune YubiKey n'est branchée
#   np-source source + état (« Spotify · en lecture »)
#   net       VPN + Wi-Fi « 󰦝 VPN NL · 󰖩 MonWiFi », ou « VPN coupé »
#   caps      « 󰪛 Verr. Maj activé » quand la touche est verrouillée (rien sinon)
#   chip X    image icône (style île) + texte, X = battery | uptime
#   np-keys   rappel des touches musique quand un morceau est en cours
#
# Tout est court et sans attente réseau (le homelab est mis en cache 60 s,
# rafraîchi en arrière-plan) : hyprlock coupe les commandes trop lentes.
set -u

STATE="${XDG_RUNTIME_DIR:-/tmp}/hyprlock-info"
mkdir -p "$STATE"
ISLAND="$HOME/.config/quickshell/dynamique-island"
ipc() { timeout 0.6 qs -p "$ISLAND" ipc call dynamique-island "$@" 2>/dev/null; }

# Début du verrouillage : âge du processus hyprlock (s).
lock_age() {
    local pid
    pid=$(pgrep -xo hyprlock) || { echo 0; return; }
    ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ' || echo 0
}
lock_pid() { pgrep -xo hyprlock || echo 0; }

greet() {
    local age h
    age=$(lock_age)
    if [ "${age:-0}" -ge 300 ]; then
        h=$((age / 3600)); m=$(((age % 3600) / 60))
        if [ "$h" -gt 0 ]; then printf 'Absent depuis %d h %02d\n' "$h" "$m"
        else printf 'Absent depuis %d min\n' "$m"; fi
        return
    fi
    h=$(date +%-H)
    if   [ "$h" -lt 5 ];  then echo "Bonne nuit"
    elif [ "$h" -lt 12 ]; then echo "Bonjour"
    elif [ "$h" -lt 18 ]; then echo "Bon après-midi"
    else                       echo "Bonsoir"; fi
}

notifs() {
    local n base f pid
    n=$(ipc notifCount) || return 0
    [[ "$n" =~ ^[0-9]+$ ]] || return 0
    pid=$(lock_pid); f="$STATE/notif-base.$pid"
    if [ ! -f "$f" ]; then rm -f "$STATE"/notif-base.*; echo "$n" >"$f"; fi
    base=$(cat "$f")
    [ "$n" -gt "$base" ] || return 0
    n=$((n - base))
    [ "$n" -eq 1 ] && echo "󰂚  1 notification" || echo "󰂚  $n notifications"
}

homelab() {
    local cache="$STATE/homelab" gw
    # Joignable ? Home VPN monté, ou passerelle de la maison (MAC du routeur).
    if ! ip link show wg0 >/dev/null 2>&1; then
        gw=$(ip -4 route show default table main | awk '/ via /{print $3; exit}')
        ip neigh show "$gw" 2>/dev/null | grep -qi "00:00:00:00:00:00" || return 0
    fi
    # Cache de plus de 60 s : rafraîchi en arrière-plan, on affiche l'ancien.
    if [ ! -f "$cache" ] || [ $(( $(date +%s) - $(stat -c %Y "$cache") )) -gt 60 ]; then
        ( "$HOME/.config/Scripts/system/homelab/island-homelab-health.sh" >"$cache.tmp" 2>/dev/null \
            && mv "$cache.tmp" "$cache" ) >/dev/null 2>&1 &
        disown 2>/dev/null
    fi
    [ -s "$cache" ] || return 0
    python3 - "$cache" <<'PY'
import json, sys
try:
    s = json.load(open(sys.argv[1]))
except Exception:
    sys.exit()
down = [x["name"] for x in s if not x.get("up")]
if down:
    print('<span foreground="#ff4757">●</span>  ' + ", ".join(down) + " hors ligne")
else:
    print('<span foreground="#2ed573">●</span>  Homelab OK')
PY
}

np_json() {
    # Écrit par l'île à chaque changement de lecture (shell.qml, nowPlayingJson).
    cat "${XDG_RUNTIME_DIR:-/tmp}/island-nowplaying.json" 2>/dev/null
}
np_field() {
    np_json | python3 -c '
import json, sys
k = sys.argv[1]
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit()
if not d.get("title"):
    sys.exit()
icons = {"spotify": "", "youtube": "", "jellyfin": "󰼁", "mpv": ""}
if k == "title":
    ico = icons.get(d.get("brand") or "", "󰎆")
    t = d["title"]
    t = t if len(t) <= 42 else t[:41] + "…"
    print(ico + "  " + t)
elif k == "source":
    names = {"spotify": "Spotify", "youtube": "YouTube", "jellyfin": "Jellyfin", "mpv": "mpv"}
    src = names.get(d.get("brand") or "", "")
    st = "en lecture" if d.get("playing") else "en pause"
    print((src + " · " if src else "") + st)
else:
    a = d.get("artist") or ""
    print(a if len(a) <= 48 else a[:47] + "…")
' "$1"
}
np_art() {
    local blank="$STATE/blank.png" out="$STATE/cover.png" url src key
    [ -f "$blank" ] || magick -size 2x2 xc:none "$blank" 2>/dev/null
    url=$(np_json | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("art") or "")
except Exception: pass')
    url="${url%%#*}"
    if [ -z "$url" ]; then echo "$blank"; return; fi
    key=$(printf '%s' "$url" | md5sum | cut -c1-12)
    if [ ! -f "$STATE/cover.$key" ]; then
        case "$url" in
            file://*) src="${url#file://}"; src=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.unquote(sys.argv[1]))' "$src") ;;
            http*)    src="$STATE/dl.$key"; timeout 3 curl -sfL -o "$src" "$url" || src="" ;;
            data:*)   src="$STATE/dl.$key"; printf '%s' "${url#*,}" | base64 -d >"$src" 2>/dev/null || src="" ;;
            *)        src="" ;;
        esac
        if [ -n "$src" ] && magick "$src" -resize 200x200^ -gravity center -extent 200x200 "PNG:$STATE/cover.$key" 2>/dev/null; then
            rm -f "$STATE"/dl.*
        else
            echo "$blank"; return
        fi
    fi
    cp -f "$STATE/cover.$key" "$out"
    # Une seule pochette en cache (celle de mpv change toutes les 4 s).
    find "$STATE" -maxdepth 1 -name 'cover.*' ! -name cover.png ! -name "cover.$key" -delete 2>/dev/null
    echo "$out"
}

battery() {
    # Discrète : icône de niveau + pourcentage (« 󰁿 62 % »), rouge sous 20 %
    # hors charge. (Avant : capsule noire + barre ▰▰▰▱ de 8 segments.)
    local b cap st icons ic col
    b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
    [ -n "$b" ] || return 0
    cap=$(cat "$b/capacity"); st=$(cat "$b/status")
    icons=(󰂎 󰁺 󰁻 󰁼 󰁽 󰁾 󰁿 󰂀 󰂁 󰂂 󰁹)
    ic=${icons[$(( cap / 10 ))]}
    [ "$st" = "Charging" ] && ic="󰂄"
    col=""
    [ "$cap" -le 20 ] && [ "$st" != "Charging" ] && col=' foreground="#ff4757"'
    printf '<span%s>%s %s %%</span>\n' "$col" "$ic" "$cap"
}

uptime_() {
    # « allumé depuis 8 h 55 » (même style que la capsule batterie).
    local up d h m
    up=$(cut -d. -f1 /proc/uptime); d=$((up / 86400)); h=$(((up % 86400) / 3600)); m=$(((up % 3600) / 60))
    if [ "$d" -gt 0 ]; then printf '󰔟  allumé depuis %d j %d h\n' "$d" "$h"
    elif [ "$h" -gt 0 ]; then printf '󰔟  allumé depuis %d h %02d\n' "$h" "$m"
    else printf '󰔟  allumé depuis %d min\n' "$m"; fi
}

yubikey() {
    # Message seulement quand la clé MANQUE (branchée : on la touche, rien à dire).
    grep -qx 1050 /sys/bus/usb/devices/*/idVendor 2>/dev/null && return 0
    echo "󰌇  YubiKey absente · tape ton code"
}

date_() {
    # « samedi 11 octobre » (locale française, quelle que soit celle du shell)
    LC_TIME=fr_FR.UTF-8 date '+%A %-d %B' 2>/dev/null || date '+%A %-d %B'
}

# ── Pastilles icône + texte, aux icônes de l'île (mêmes tracés que GlyphIcon :
# trait fin arrondi), rendues en image : hyprlock n'a que des polices.
#   chip battery   batterie + « 79 % » (crans selon le niveau, éclair en charge)
#   chip uptime    horloge + « allumé depuis 8 h 55 »
# Image CARRÉE transparente (le bloc image de hyprlock découpe en carré, il
# est fait pour les avatars), contenu centré : position et échelle fixes.
# Nom = empreinte du contenu → hyprlock recharge quand ça change.
declare -A GLYPH=(
    [battery]="M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M6 10v4 M10 10v4"
    [battery-low]="M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M6 10v4"
    [battery-full]="M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M6 10v4 M10 10v4 M14 10v4"
    [battery-charging]="M4 7h13a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2z M22 10.5v3 M11.5 9 9 12.2h3.5L10 15.5"
    [clock]="M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18z M12 7v5l3.5 2"
)
# Style Material (Flags.uiStyle) : icônes Material Design remplies, texte en police système.
declare -A MGLYPH=(
    [battery]='M17 5v16c0 .55-.45 1-1 1H8c-.55 0-1-.45-1-1V5c0-.55.45-1 1-1h2V3c0-.55.45-1 1-1h2c.55 0 1 .45 1 1v1h2c.55 0 1 .45 1 1zm-2 1H9v6h6V6z'
    [battery-low]='M17 5v16c0 .55-.45 1-1 1H8c-.55 0-1-.45-1-1V5c0-.55.45-1 1-1h2V3c0-.55.45-1 1-1h2c.55 0 1 .45 1 1v1h2c.55 0 1 .45 1 1zm-2 1H9v10h6V6z'
    [battery-full]='M15.67 4H14V3c0-.55-.45-1-1-1h-2c-.55 0-1 .45-1 1v1H8.33C7.6 4 7 4.6 7 5.33v15.33C7 21.4 7.6 22 8.34 22h7.32c.74 0 1.34-.6 1.34-1.33V5.33C17 4.6 16.4 4 15.67 4z'
    [battery-charging]='M15.67 4H14V3c0-.55-.45-1-1-1h-2c-.55 0-1 .45-1 1v1H8.33C7.6 4 7 4.6 7 5.33v15.33C7 21.4 7.6 22 8.34 22h7.32c.74 0 1.34-.6 1.34-1.33V5.33C17 4.6 16.4 4 15.67 4zm-1.06 9.24-2.67 5c-.24.45-.94.28-.94-.24v-3.5H9.83a.5.5 0 0 1-.44-.74l2.67-5c.24-.45.94-.28.94.24v3.5h1.17c.37 0 .62.4.44.74z'
    [clock]='M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm-.22-13h-.06c-.4 0-.72.32-.72.72v4.72c0 .35.18.68.49.86l4.15 2.49c.34.2.78.1.98-.24a.71.71 0 0 0-.25-.99l-3.87-2.3V7.72c0-.4-.32-.72-.72-.72z'
)
chip_style() { jq -r '.uiStyle // "material"' "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json" 2>/dev/null || echo material; }
chip_render() {   # glyphe couleur texte largeur(px, à 2x) → chemin du PNG
    local g="$1" col="$2" text="$3" w="$4" key out svg font st
    st=$(chip_style)
    key=$(printf '%s|%s|%s|%s|%s' "$g" "$col" "$text" "$w" "$st" | md5sum | cut -c1-12)
    out="$STATE/chip-$key.png"
    if [ ! -f "$out" ]; then
        font=/usr/share/fonts/TTF/JetBrainsMonoNerdFontMono-Regular.ttf
        svg="$STATE/chip-$key.svg"
        if [ "$st" = "classic" ]; then
            printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="40" height="40"><path d="%s" fill="none" stroke="%s" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>' "${GLYPH[$g]}" "$col" > "$svg"
        else
            f2=$(fc-match -f '%{file}' 'Adwaita Sans' 2>/dev/null); [ -n "$f2" ] && font="$f2"
            printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="40" height="40"><path d="%s" fill="%s"/></svg>' "${MGLYPH[$g]}" "$col" > "$svg"
        fi
        rsvg-convert -w 40 -h 40 "$svg" -o "$STATE/chip-$key-i.png" 2>/dev/null
        magick -background none -fill "$col" -font "$font" -pointsize 25 label:"$text" "$STATE/chip-$key-t.png" 2>/dev/null
        magick -background none "$STATE/chip-$key-i.png" \( -size 12x40 xc:none \) "$STATE/chip-$key-t.png" \
            -gravity center +append -gravity center -extent "${w}x${w}" "$out.tmp.png" 2>/dev/null \
            && mv -f "$out.tmp.png" "$out"
        rm -f "$svg" "$STATE/chip-$key-i.png" "$STATE/chip-$key-t.png"
        # vieilles pastilles (au-delà des 20 plus récentes)
        ls -t "$STATE"/chip-*.png 2>/dev/null | tail -n +21 | xargs -r rm -f
    fi
    echo "$out"
}
chip() {
    case "$1" in
        battery)
            local b cap st g col
            b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
            [ -n "$b" ] || { echo "$STATE/blank.png"; return; }
            cap=$(cat "$b/capacity"); st=$(cat "$b/status")
            if [ "$st" = "Charging" ]; then g=battery-charging
            elif [ "$cap" -ge 75 ]; then g=battery-full
            elif [ "$cap" -ge 35 ]; then g=battery
            else g=battery-low; fi
            col="#c1c3c5c0"
            [ "$cap" -le 20 ] && [ "$st" != "Charging" ] && col="#ff4757"
            chip_render "$g" "$col" "$cap %" 440 ;;
        uptime)
            local up d h m t
            up=$(cut -d. -f1 /proc/uptime); d=$((up / 86400)); h=$(((up % 86400) / 3600)); m=$(((up % 3600) / 60))
            if [ "$d" -gt 0 ]; then t=$(printf "allumé depuis %d j %d h %02d" "$d" "$h" "$m")
            elif [ "$h" -gt 0 ]; then t=$(printf 'allumé depuis %d h %02d' "$h" "$m")
            else t="allumé depuis $m min"; fi
            chip_render clock "#c1c3c599" "$t" 440 ;;
    esac
}

# Rappel des touches musique (seulement si un morceau est en cours)
np_keys() {
    [ -n "$(np_field title 2>/dev/null)" ] && echo "Super+F8 lecture/pause  ·  ⏮ ⏭ touches média" || echo ""
}

# VPN (ProtonVPN ou VPN maison, via NetworkManager) + réseau Wi-Fi
net_() {
    local act vpn ssid out
    act="$(nmcli -t -f NAME,TYPE con show --active 2>/dev/null)"
    vpn="$(printf '%s\n' "$act" | awk -F: '$2 ~ /wireguard|vpn/ && $1 !~ /^pvpn-/ {print $1; exit}')"
    # iw lit la connexion en cours sans scanner (nmcli dev wifi : ~12 s)
    ssid="$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | while read -r i; do iw dev "$i" link 2>/dev/null | sed -n 's/^\s*SSID: //p'; done | head -1)"
    if [ -n "$vpn" ]; then
        # « ProtonVPN NL#734 » → « NL »
        local cc; cc="$(printf '%s' "$vpn" | sed -nE 's/^ProtonVPN ([A-Z]{2}).*/\1/p')"
        out="󰦝 VPN ${cc:-$vpn}"
    else
        out="󰦞 VPN coupé"
    fi
    if [ -n "$ssid" ]; then out="$out  ·  󰖩 $ssid"
    elif printf '%s\n' "$act" | grep -q ':802-3-ethernet'; then out="$out  ·  󰈀 Câble"
    else out="$out  ·  󰖪 Hors ligne"; fi
    printf '%s\n' "$out"
}

# Verr. Maj : LED du clavier
caps_() {
    local f
    for f in /sys/class/leds/*::capslock/brightness; do
        [ -r "$f" ] && [ "$(cat "$f")" != "0" ] && { echo "󰪛  Verr. Maj activé"; return; }
    done
    echo ""
}

# Pastille Material (hyprlock-chip.py) : icône Material + texte de la commande X, alignée west|east|center.
#   chipx status   caps + YubiKey + notifications, sur une seule ligne
chipx() {
    local kind="$1" align="$2" size="$3" txt
    case "$kind" in
        status) txt="$(caps_) $(yubikey) $(notifs)" ;;
        battery) txt="$(battery)" ;;
        uptime) txt="$(uptime_)" ;;
        net) txt="$(net_)" ;;
        *) echo "$STATE/blank.png"; return ;;
    esac
    txt="$(printf '%s' "$txt" | sed 's/<[^>]*>//g' | tr '\n' ' ')"
    local png keep="$HOME/.cache/hyprlock-chips"
    png="$(python3 "$HOME/.config/Scripts/hypr/hyprlock-chip.py" "$align" "$size" normal "$txt")"
    # Dernière image gardée par type : hyprlock l'affiche tout de suite au verrouillage (pas d'attente du premier rechargement).
    mkdir -p "$keep"; [ -f "$png" ] && cp -f "$png" "$keep/$kind.png"
    echo "$png"
}

case "${1:-}" in
    greet) greet ;;
    date) date_ ;;
    notifs) notifs ;;
    homelab) homelab ;;
    np-title) np_field title ;;
    np-artist) np_field artist ;;
    np-source) np_field source ;;
    np-art) np_art ;;
    battery) battery ;;
    uptime) uptime_ ;;
    yubikey) yubikey ;;
    net) net_ ;;
    np-keys) np_keys ;;
    chip) chip "${2:-}" ;;
    chipx) chipx "${2:-}" "${3:-center}" "${4:-600}" ;;
    caps) caps_ ;;
    *) echo "usage: $0 greet|date|notifs|homelab|np-title|np-artist|np-art|battery|yubikey|net|caps" >&2; exit 2 ;;
esac
