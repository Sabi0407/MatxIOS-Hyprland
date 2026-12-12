#!/usr/bin/env bash
# État réseau pour l'écran de verrouillage Quickshell (lignes clé=valeur, rapide, sans accès réseau) :
#   wifi=<SSID ou vide>  signal=<0-100>  eth=<0|1>  vpn=<pays Proton ou vide>  vpnname=<nom>  home=<0|1>
export LC_ALL=C
act="$(timeout 2 nmcli -t -f TYPE,NAME connection show --active 2>/dev/null)"
wifi="$(awk -F: '$1=="802-11-wireless"{print $2; exit}' <<<"$act")"
eth=0; grep -q '^802-3-ethernet:' <<<"$act" && eth=1
signal="$(timeout 2 nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | awk -F: '$1=="*"{print $2; exit}')"
vpnname="$(awk -F: '($1=="wireguard"||$1=="vpn") && $2!="wg0"{print $2; exit}' <<<"$act")"
vpn=""
if [[ "$vpnname" =~ ProtonVPN[[:space:]]+([A-Z]{2}) ]]; then vpn="${BASH_REMATCH[1]}"; elif [[ -n "$vpnname" ]]; then vpn="$vpnname"; fi
home=0; ip link show wg0 >/dev/null 2>&1 && home=1
printf 'wifi=%s\nsignal=%s\neth=%s\nvpn=%s\nvpnname=%s\nhome=%s\n' "$wifi" "${signal:-0}" "$eth" "$vpn" "$vpnname" "$home"
