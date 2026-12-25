#!/usr/bin/env bash
# yubikey-detection.sh — détection de la YubiKey (sysfs puis lsusb, filtres produit / numéro de série du fichier
# yubikey-lock-watch.conf). Chargée par yubikey-lock-watch.sh et alimentation/toggle-sleep-inhibit.sh, qui en avaient
# chacun une copie identique jusqu'au 25/12/2026.
# Que des définitions de fonctions : rien ne s'exécute au chargement.

csv_contains_ci() {
    local list_raw="$1" needle
    needle="$(to_lower "$(trim_spaces "$2")")"
    local part old_ifs="$IFS"
    IFS=','
    read -r -a _parts <<< "$list_raw"
    IFS="$old_ifs"
    for part in "${_parts[@]}"; do
        part="$(to_lower "$(trim_spaces "$part")")"
        [[ -n "$part" ]] || continue
        if [[ "$part" == "$needle" ]]; then return 0; fi
    done
    return 1
}

product_matches() {
    local product
    product="$(to_lower "$(trim_spaces "$1")")"
    if [[ -z "$YUBI_PRODUCT_IDS" ]]; then return 0; fi
    csv_contains_ci "$YUBI_PRODUCT_IDS" "$product"
}

serial_matches() {
    local serial
    serial="$(to_lower "$(trim_spaces "$1")")"
    if [[ -z "$YUBI_SERIAL" ]]; then return 0; fi
    [[ -n "$serial" ]] || return 1
    csv_contains_ci "$YUBI_SERIAL" "$serial"
}

has_yubikey_sysfs() {
    local dev vendor product serial
    for dev in /sys/bus/usb/devices/*; do
        [[ -d "$dev" ]] || continue
        [[ -f "$dev/idVendor" ]] || continue
        vendor="$(to_lower "$(cat "$dev/idVendor" 2>/dev/null || true)")"
        [[ "$vendor" == "$YUBI_VENDOR_ID" ]] || continue

        product="$(to_lower "$(cat "$dev/idProduct" 2>/dev/null || true)")"
        if ! product_matches "$product"; then continue; fi

        serial=""
        if [[ -f "$dev/serial" ]]; then serial="$(trim_spaces "$(cat "$dev/serial" 2>/dev/null || true)")"; fi
        if serial_matches "$serial"; then return 0; fi
    done
    return 1
}

has_yubikey_lsusb() {
    if ! command -v lsusb >/dev/null 2>&1; then return 1; fi
    # lsusb ne fournit pas un serial fiable sans parsing supplémentaire:
    # on l'utilise uniquement si aucun serial n'est exigé.
    if [[ -n "$YUBI_SERIAL" ]]; then return 1; fi
    if [[ -n "$YUBI_PRODUCT_IDS" ]]; then
        local pid old_ifs="$IFS"
        IFS=','
        read -r -a _pids <<< "$YUBI_PRODUCT_IDS"
        IFS="$old_ifs"
        for pid in "${_pids[@]}"; do
            pid="$(to_lower "$(trim_spaces "$pid")")"
            [[ -n "$pid" ]] || continue
            if lsusb -d "${YUBI_VENDOR_ID}:${pid}" >/dev/null 2>&1; then return 0; fi
        done
        return 1
    fi
    lsusb -d "${YUBI_VENDOR_ID}:" >/dev/null 2>&1
}
