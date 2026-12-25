#!/usr/bin/env bash
# Actions PDF du clic droit Thunar (sous-menu « PDF »).
#   thunar-pdf.sh merge    fichier1.pdf fichier2.pdf ...   → qpdf, ordre alphabétique
#   thunar-pdf.sh compress fichier.pdf ...                 → ghostscript, qualité au choix
# Retour via notify-send ; zenity pour les choix et la progression.

set -uo pipefail

notify() {
    notify-send -a "Thunar" -i "${3:-application-pdf}" "$1" "$2" >/dev/null 2>&1 || true
}

need() {
    command -v "$1" >/dev/null 2>&1 && return 0
    notify "$1 introuvable" "Installer le paquet $2" dialog-error
    exit 1
}

human() { numfmt --to=iec --suffix=o "$1"; }

# Nom libre dans le dossier : fusion.pdf → fusion-2.pdf → fusion-3.pdf…
free_name() {
    local base="${1%.pdf}" out="$1" n=2
    while [[ -e "$out" ]]; do out="${base}-${n}.pdf"; n=$((n + 1)); done
    printf '%s' "$out"
}

merge() {
    need qpdf qpdf
    (( $# >= 2 )) || { notify "Fusion PDF" "Sélectionner au moins deux PDF" dialog-warning; exit 1; }

    # Thunar passe la sélection dans l'ordre du clic : on trie par nom, plus
    # prévisible (01-intro.pdf, 02-suite.pdf…).
    local -a files
    mapfile -t files < <(printf '%s\n' "$@" | sort -V)

    local dir name out
    dir=$(dirname -- "${files[0]}")
    name=$(zenity --entry --title="Fusionner les PDF" \
        --text="${#files[@]} fichiers, dans l'ordre alphabétique.\nNom du PDF fusionné :" \
        --entry-text="fusion.pdf" --width=380 2>/dev/null) || exit 0
    [[ -n "$name" ]] || exit 0
    [[ "$name" == *.pdf ]] || name="${name}.pdf"
    out=$(free_name "$dir/$name")

    local err
    if err=$(qpdf --empty --pages "${files[@]}" -- "$out" 2>&1); then
        notify "PDF fusionné" "$(basename -- "$out") — ${#files[@]} fichiers, $(human "$(stat -c %s "$out")")"
    else
        rm -f -- "$out"
        notify "Échec de la fusion" "$err" dialog-error
        exit 1
    fi
}

compress() {
    need gs ghostscript

    local level
    level=$(zenity --list --radiolist --title="Compresser les PDF" \
        --text="Qualité :" --column="" --column="Réglage" --column="Usage" \
        --hide-column=2 --print-column=2 --width=420 --height=260 \
        FALSE screen  "Forte compression (72 dpi, écran)" \
        TRUE  ebook   "Équilibré (150 dpi, lecture)" \
        FALSE printer "Légère (300 dpi, impression)" 2>/dev/null) || exit 0
    [[ -n "$level" ]] || exit 0

    local total=$# done=0 saved=0 skipped=0 f out before after
    (
        for f in "$@"; do
            echo "# $(basename -- "$f")"
            out=$(free_name "${f%.*}-compressé.pdf")
            if gs -sDEVICE=pdfwrite -dPDFSETTINGS="/$level" -dCompatibilityLevel=1.6 \
                  -dNOPAUSE -dBATCH -dQUIET -sOutputFile="$out" -- "$f" 2>/dev/null; then
                before=$(stat -c %s -- "$f")
                after=$(stat -c %s -- "$out")
                # Un PDF déjà optimisé peut grossir : on ne garde que les gains.
                if (( after >= before )); then
                    rm -f -- "$out"
                    echo "SKIP" >&3
                else
                    echo "SAVED $((before - after))" >&3
                fi
            else
                rm -f -- "$out"
                echo "FAIL $f" >&3
            fi
            done=$((done + 1))
            echo $((done * 100 / total))
        done
    ) 3>"${TMPDIR:-/tmp}/thunar-pdf.$$" \
      | zenity --progress --title="Compression PDF" --percentage=0 --auto-close --width=380 2>/dev/null

    local fails=() line
    while read -r line; do
        case "$line" in
            SAVED*) saved=$((saved + ${line#SAVED }));;
            SKIP)   skipped=$((skipped + 1));;
            FAIL*)  fails+=("$(basename -- "${line#FAIL }")");;
        esac
    done < "${TMPDIR:-/tmp}/thunar-pdf.$$"
    rm -f -- "${TMPDIR:-/tmp}/thunar-pdf.$$"

    local msg="Gain : $(human "$saved")"
    (( skipped )) && msg+=$'\n'"$skipped déjà optimisé(s), laissé(s) tel(s) quel(s)"
    (( ${#fails[@]} )) && msg+=$'\n'"Échec : ${fails[*]}"
    notify "Compression PDF ($level)" "$msg"
}

case "${1:-}" in
    merge)    shift; merge "$@";;
    compress) shift; compress "$@";;
    *) echo "usage: $0 merge|compress fichiers.pdf..." >&2; exit 2;;
esac
