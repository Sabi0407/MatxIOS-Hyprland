#!/usr/bin/env bash
# battery-limit.sh — gere le seuil de charge batterie (ASUS, sysfs natif)
set -euo pipefail

THRESH_FILE="/sys/class/power_supply/BAT0/charge_control_end_threshold"
SERVICE="battery-charge-threshold.service"
SERVICE_FILE="/etc/systemd/system/${SERVICE}"

usage() {
  cat <<EOF
Usage: battery {limit N|unlimit|disable|status}

  limit N    Fixe le seuil a N% maintenant ET au demarrage (N entre 20 et 100)
  unlimit    Autorise 100% MAINTENANT seulement (une charge complete ponctuelle,
             le service remettra la limite habituelle au prochain demarrage)
  disable    Coupe definitivement la limite (100% + desactive le service)
  status     Affiche le seuil actuel et l'etat du service
EOF
}

current() { cat "$THRESH_FILE" 2>/dev/null || echo "?"; }

status() {
  echo "Seuil actuel        : $(current)%"
  if systemctl is-enabled "$SERVICE" >/dev/null 2>&1; then
    local val
    val="$(grep -oE '[0-9]+' "$SERVICE_FILE" 2>/dev/null | head -1)"
    echo "Service au demarrage: active (remet ${val:-?}% a chaque boot)"
  else
    echo "Service au demarrage: desactive"
  fi
}

case "${1:-}" in
  limit)
    n="${2:-}"
    [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 20 && n <= 100 )) || { echo "Donne un pourcentage entre 20 et 100"; exit 1; }
    sudo sed -i "s/echo [0-9]* >/echo ${n} >/" "$SERVICE_FILE"
    sudo systemctl daemon-reload
    sudo systemctl enable --now "$SERVICE" >/dev/null
    echo "$n" | sudo tee "$THRESH_FILE" >/dev/null
    echo "Limite fixee a ${n}% (maintenant + a chaque demarrage)."
    ;;
  unlimit)
    echo 100 | sudo tee "$THRESH_FILE" >/dev/null
    echo "100% autorise pour cette session. Le service la remettra au prochain demarrage."
    ;;
  disable)
    sudo systemctl disable --now "$SERVICE" >/dev/null 2>&1 || true
    echo 100 | sudo tee "$THRESH_FILE" >/dev/null
    echo "Limite desactivee definitivement (100%, service coupe)."
    ;;
  status|"")
    status
    ;;
  *)
    usage
    exit 1
    ;;
esac
