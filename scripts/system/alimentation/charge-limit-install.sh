#!/bin/sh
# charge-limit-install.sh — à lancer une fois en root (pkexec / sudo).
# Permet à l'île (Singletons/ChargeLimit.qml) de changer la limite de charge
# de la batterie ASUS sans mot de passe, et de la garder au redémarrage.
#   - /etc/battery-charge-limit : valeur choisie (groupe wheel, 664) ;
#   - battery-charge-threshold.service : applique cette valeur au démarrage
#     et ouvre l'écriture du sysfs au groupe wheel.
set -e
SYS=/sys/class/power_supply/BAT0/charge_control_end_threshold
SAVE=/etc/battery-charge-limit
[ -e "$SYS" ] || { echo "Limite de charge non prise en charge" >&2; exit 1; }

[ -s "$SAVE" ] || cat "$SYS" > "$SAVE"
chgrp wheel "$SAVE"
chmod 664 "$SAVE"

cat > /etc/systemd/system/battery-charge-threshold.service <<'EOF'
[Unit]
Description=Limite de charge batterie (valeur dans /etc/battery-charge-limit, réglable depuis l'île)
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'f=/sys/class/power_supply/BAT0/charge_control_end_threshold; v=$(cat /etc/battery-charge-limit 2>/dev/null || echo 85); echo "$v" > "$f"; chgrp wheel "$f"; chmod 664 "$f"'

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable battery-charge-threshold.service >/dev/null 2>&1 || true
systemctl restart battery-charge-threshold.service
echo "OK : limite $(cat "$SYS") %, modifiable par le groupe wheel"
