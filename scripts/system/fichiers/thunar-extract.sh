#!/bin/bash
# Clic droit Thunar → « Extraire ici » : décompresse chaque archive à côté
# d'elle, sans dossier en double.
#   tar, tar.gz/xz/bz2/zst (dont les .tar.zst de l'Archiver de l'île) → tar
#   zst seul → zstd ; zip, 7z, rar, gz, xz, bz2, cbz/cbr → 7z
#   archive protégée par mot de passe (7z/zip/rar) → xarchiver, qui le demande
# Extraction dans un dossier caché temporaire ; ensuite, s'il n'y a qu'un seul
# élément dedans (cas des archives de l'Archiver), il remonte à côté de
# l'archive, sinon le dossier prend le nom de l'archive. Si le nom existe
# déjà : « nom (2) ». Notification au début et à la fin (Ouvrir le dossier).
set -u

notify() { notify-send -a "Extraction" -i package-x-generic-symbolic "$@"; }

# « nom », « nom (2) »… : premier nom libre dans $1
free_name() {
    local dir="$1" base="$2" n=2 cand="$2"
    while [ -e "$dir/$cand" ]; do cand="$base ($n)"; n=$((n + 1)); done
    printf '%s' "$cand"
}

strip_ext() {
    local n="$1"
    shopt -s nocasematch
    case "$n" in
        *.tar.gz|*.tar.xz|*.tar.zst|*.tar.bz2) n="${n%.*}"; n="${n%.*}" ;;
        *) n="${n%.*}" ;;
    esac
    shopt -u nocasematch
    printf '%s' "$n"
}

extract_one() {
    local f="$1" dir name base tmp rc=0 lc
    dir="$(dirname -- "$f")"
    name="$(basename -- "$f")"
    base="$(strip_ext "$name")"
    if [ ! -w "$dir" ]; then
        notify "Extraction impossible" "Dossier en lecture seule : $dir"
        return 1
    fi
    tmp="$(mktemp -d "$dir/.extraction-XXXXXX")" || return 1
    lc="${name,,}"

    case "$lc" in
        *.tar|*.tar.gz|*.tgz|*.tar.xz|*.txz|*.tar.bz2|*.tbz2|*.tar.zst|*.tzst)
            tar -xf "$f" -C "$tmp" 2>"$tmp/.err" || rc=$? ;;
        *.zst)
            zstd -q -d "$f" -o "$tmp/$base" 2>"$tmp/.err" || rc=$? ;;
        *)
            # -p'' : échoue tout de suite si un mot de passe est demandé
            7z x -y -p'' -bso0 -bsp0 -o"$tmp" -- "$f" 2>"$tmp/.err" || rc=$?
            if [ "$rc" -ne 0 ] && grep -qiE "password|mot de passe|encrypted" "$tmp/.err"; then
                \rm -rf -- "$tmp"; tmp="$(mktemp -d "$dir/.extraction-XXXXXX")" || return 1
                rc=0
                xarchiver -x "$tmp" "$f" || rc=$?
            fi ;;
    esac

    if [ "$rc" -ne 0 ]; then
        local err; err="$(tail -n 3 "$tmp/.err" 2>/dev/null)"
        \rm -rf -- "$tmp"
        notify -u critical "Extraction échouée" "$name${err:+
$err}"
        return 1
    fi
    \rm -f -- "$tmp/.err"

    # Un seul élément dedans → il remonte ; sinon dossier au nom de l'archive
    local entries=("$tmp"/* "$tmp"/.[!.]*) real=()
    for e in "${entries[@]}"; do [ -e "$e" ] && real+=("$e"); done
    local out
    if [ "${#real[@]}" -eq 0 ]; then
        \rm -rf -- "$tmp"
        notify "Archive vide" "$name"
        return 0
    elif [ "${#real[@]}" -eq 1 ]; then
        local one; one="$(basename -- "${real[0]}")"
        out="$(free_name "$dir" "$one")"
        mv -- "${real[0]}" "$dir/$out" && rmdir -- "$tmp"
    else
        out="$(free_name "$dir" "$base")"
        mv -- "$tmp" "$dir/$out"
    fi
    # En arrière-plan : notify-send -A attend le clic, l'archive suivante non
    ( a="$(notify -A open="Ouvrir le dossier" "Extraction terminée" "$name → $out")"
      [ "$a" = open ] && thunar "$dir/$out" ) &
    return 0
}

[ $# -gt 0 ] || exit 0

# L'île affiche une petite fenêtre (progression, pause, annulation). Si elle ne
# tourne pas, est occupée ou si la sélection n'est pas faite que d'archives :
# extraction classique ci-dessous, avec simples notifications.
if [ "${EXTRACT_NO_ISLAND:-0}" != 1 ] \
   && [ "$(qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island extractHere "$(printf '%s\n' "$@")" 2>/dev/null)" = ok ]; then
    exit 0
fi

if [ $# -eq 1 ]; then
    notify -t 4000 "Extraction…" "$(basename -- "$1")"
else
    notify -t 4000 "Extraction…" "$# archives"
fi
status=0
for f in "$@"; do
    [ -f "$f" ] || continue
    extract_one "$f" || status=1
done
exit $status
