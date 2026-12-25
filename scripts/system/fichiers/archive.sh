#!/usr/bin/env bash
# archive.sh — archives de photos / vidéos pour l'île (Archiver.qml).
#
#   archive.sh size CHEMIN...        une ligne JSON par chemin :
#                                    {"path","size","files","dir"}
#   archive.sh make FORMAT SORTIE EMPREINTE MDP CHEMIN...
#        FORMAT    tar | tar.zst | zip | 7z
#        SORTIE    chemin complet de l'archive (avec extension)
#        EMPREINTE 1 = écrire SORTIE.sha256 à côté
#        MDP       1 = (7z seulement) lire le mot de passe sur l'entrée
#                  standard, jamais en argument (invisible dans ps)
#        lignes JSON : {"pct","eta","speed","phase"}… puis
#                      {"done","out","sha"} ou {"error"}
#   archive.sh extract DEST MDP ARCHIVE...
#        DEST      dossier de sortie ; "" = à côté de chaque archive
#        MDP       1 = lire le mot de passe sur l'entrée standard (7z/zip/rar)
#        Pause : SIGUSR1 suspend l'extraction (SIGSTOP), SIGUSR2 la reprend.
#        lignes JSON : {"pct","eta","speed","phase":"extract","name","paused"}… puis
#                      {"extracted":ARCHIVE} après chacune, puis
#                      {"done","out","count"} ou {"error"[,"password":true]}
#        Comme thunar-extract.sh : dossier caché temporaire, puis un seul
#        élément dedans → il remonte tel quel, sinon dossier au nom de
#        l'archive ; nom déjà pris → « nom (2) ».
#   archive.sh show FICHIER          ouvre son dossier, fichier sélectionné
#   archive.sh trash-checked FORMAT ARCHIVE MDP CHEMIN...   (22/12/2026)
#        relit ARCHIVE (tar -t, unzip -t, 7z t ; 7z chiffré : taille ≥ 98 % des originaux ; FORMAT « none » = pas de test),
#        puis met CHEMIN... à la corbeille (gio trash). MDP 1 = mot de passe 7z sur l'entrée standard.
#        une ligne JSON : {"trashed":N,"total":M} ou {"error"} (archive illisible : rien n'est touché)
#
# Photos et vidéos sont déjà compressées : on les range SANS recompresser
# (tar, zip -0, 7z -mx0) — aussi petit, bien plus rapide. tar.zst compresse
# légèrement (zstd -3), utile seulement s'il y a aussi des documents.
# Écrit d'abord SORTIE.part puis renomme : jamais d'archive à moitié écrite.
# Annulation (SIGTERM) : tout s'arrête, la partie écrite est effacée.
set -u

json_str() { python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"; }
say() { printf '%s\n' "$1" 2>/dev/null || true; }

size_cmd() {
    local p s n d
    for p in "$@"; do
        s=$(du -sb -- "$p" 2>/dev/null | cut -f1)
        if [[ -d "$p" ]]; then d=true; n=$(find "$p" -type f 2>/dev/null | wc -l); else d=false; n=1; fi
        say "$(printf '{"path":%s,"size":%s,"files":%s,"dir":%s}' "$(json_str "$p")" "${s:-0}" "$n" "$d")"
    done
}

make_cmd() {
    local fmt="$1" out="$2" sum="$3" pw="$4"; shift 4
    local items=("$@") part="$out.part" total=0 p s pass=""
    (( ${#items[@]} )) || { say '{"error":"Rien à archiver"}'; return 1; }
    [[ -e "$out" ]] && { say "$(printf '{"error":%s}' "$(json_str "Une archive porte déjà ce nom : ${out##*/}")")"; return 1; }
    mkdir -p -- "$(dirname -- "$out")" || { say '{"error":"Dossier de destination impossible à créer"}'; return 1; }
    for p in "${items[@]}"; do s=$(du -sb -- "$p" 2>/dev/null | cut -f1); total=$((total + ${s:-0})); done
    if [[ "$fmt" == 7z && "$pw" == 1 ]]; then
        # Le mot de passe arrive par l'entrée standard ; s'il ne vient pas, on
        # arrête plutôt que de laisser 7z attendre indéfiniment.
        IFS= read -r -t 15 pass || true
        [[ -n "$pass" ]] || { say '{"error":"Mot de passe non reçu"}'; return 1; }
    fi

    # Chemins relatifs au dossier parent : l'archive contient « Dossier/… »,
    # pas « /home/your-user/… ». Plusieurs éléments de dossiers différents :
    # chacun garde son propre nom (tar -C par élément).
    local tarargs=() first_parent rel=() same=1
    first_parent="$(dirname -- "${items[0]}")"
    for p in "${items[@]}"; do
        tarargs+=(-C "$(dirname -- "$p")" "$(basename -- "$p")")
        [[ "$(dirname -- "$p")" == "$first_parent" ]] || same=0
        rel+=("$(basename -- "$p")")
    done

    local err; err="$(mktemp)"
    case "$fmt" in
        tar)     tar -cf "$part" "${tarargs[@]}" 2>"$err" & ;;
        tar.zst) ( tar -cf - "${tarargs[@]}" | zstd -T0 -3 -q -o "$part" ) 2>"$err" & ;;
        zip)
            if (( same )); then ( cd -- "$first_parent" && zip -r -0 -q "$part" "${rel[@]}" ) 2>"$err" &
            else zip -r -0 -q "$part" "${items[@]}" 2>"$err" & fi ;;
        7z)
            local zargs=(a -t7z -mx0 -bso0 -bsp0 -bse2 -y)
            [[ -n "$pass" ]] && zargs+=(-p -mhe=on)
            if (( same )); then
                ( cd -- "$first_parent" && printf '%s\n' "$pass" | 7z "${zargs[@]}" "$part" "${rel[@]}" ) 2>"$err" &
            else
                ( printf '%s\n' "$pass" | 7z "${zargs[@]}" "$part" "${items[@]}" ) 2>"$err" &
            fi ;;
        *) say '{"error":"Format inconnu"}'; rm -f "$err"; return 1 ;;
    esac
    local job=$!
    pass=""
    trap 'pkill -TERM -P "$job" 2>/dev/null; kill "$job" 2>/dev/null; wait "$job" 2>/dev/null; rm -f "$part" "$err"; say "{\"error\":\"Archivage annulé\"}"; exit 130' TERM INT

    # Avancement : taille déjà écrite / taille des sources (pas de
    # recompression : l'archive fait quasi la taille des fichiers).
    local t0 now cur pct eta speed
    t0=$(date +%s)
    while kill -0 "$job" 2>/dev/null; do
        cur=$(stat -c %s "$part" 2>/dev/null || echo 0)
        now=$(date +%s)
        read -r pct eta speed < <(awk -v c="$cur" -v T="$total" -v dt="$((now - t0))" 'BEGIN{
            p=(T>0)?int(c*100/T):0; if(p>99)p=99
            r=(dt>0)?c/dt:0; e=(r>0)?int((T-c)/r):-1; if(e<0)e=-1
            printf "%d %d %.1f\n", p, e, r/1048576 }')
        say "$(printf '{"pct":%s,"eta":%s,"speed":%s,"phase":"write"}' "$pct" "$eta" "$speed")"
        sleep 1
    done
    wait "$job"; local rc=$?
    if (( rc != 0 )) || [[ ! -s "$part" ]]; then
        trap - TERM INT
        say "$(printf '{"error":%s}' "$(json_str "Échec : $(tr '\n' ' ' < "$err" | cut -c1-180)")")"
        rm -f "$part" "$err"; return 1
    fi
    rm -f "$err"
    mv -f -- "$part" "$out"

    # Empreinte SHA-256 : permet de vérifier plus tard que l'archive n'a pas
    # été abîmée (disque, copie, transfert) — sha256sum -c ARCHIVE.sha256
    local sha=""
    if [[ "$sum" == 1 ]]; then
        say '{"pct":99,"eta":-1,"speed":0,"phase":"checksum"}'
        sha256sum -- "$out" | sed "s|  .*/|  |" > "$out.sha256" &
        local sj=$!
        trap 'kill "$sj" 2>/dev/null; rm -f "$out.sha256"; say "{\"error\":\"Empreinte annulée (archive gardée)\"}"; exit 130' TERM INT
        wait "$sj"
        sha=$(cut -d' ' -f1 "$out.sha256" 2>/dev/null)
    fi
    trap - TERM INT
    say "$(printf '{"done":true,"out":%s,"sha":%s}' "$(json_str "$out")" "$(json_str "$sha")")"
}

free_name() {
    local dir="$1" base="$2" n=2 cand="$2"
    while [[ -e "$dir/$cand" ]]; do cand="$base ($n)"; n=$((n + 1)); done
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

# Taille décompressée annoncée (7z sait lister zip/7z/rar/tar sans tout
# décompresser) ; à défaut, la taille de l'archive (tar compressé : estimé).
unpacked_size() {
    local f="$1" pass="$2" s
    s=$(printf '%s\n' "$pass" | 7z l -ba -slt -- "$f" 2>/dev/null | awk -F' = ' '$1=="Size"{t+=$2} END{print t+0}')
    (( s > 0 )) || s=$(stat -c %s -- "$f" 2>/dev/null || echo 0)
    printf '%s' "$s"
}

extract_cmd() {
    local dest="$1" pw="$2"; shift 2
    local arcs=("$@") pass="" total=0 done_bytes=0 last="" count=0 f
    (( ${#arcs[@]} )) || { say '{"error":"Aucune archive"}'; return 1; }
    if [[ "$pw" == 1 ]]; then IFS= read -r -t 15 pass || true; fi
    for f in "${arcs[@]}"; do total=$((total + $(unpacked_size "$f" "$pass"))); done

    local tmp="" job=0 err
    err="$(mktemp)"
    trap 'pkill -CONT -P "$job" 2>/dev/null; kill -CONT "$job" 2>/dev/null; pkill -TERM -P "$job" 2>/dev/null; kill "$job" 2>/dev/null; wait "$job" 2>/dev/null; [[ -n "$tmp" ]] && rm -rf -- "$tmp"; rm -f "$err"; say "{\"error\":\"Extraction annulée\"}"; exit 130' TERM INT
    local t0 paused=0 pause_t=0; t0=$(date +%s)
    # Pause / reprise (USR1 / USR2) : on suspend le processus d'extraction et
    # on décale t0 de la durée de la pause pour que la vitesse reste juste.
    trap '(( paused )) || { paused=1; pause_t=$(date +%s); (( job > 0 )) && { pkill -STOP -P "$job" 2>/dev/null; kill -STOP "$job" 2>/dev/null; }; }' USR1
    trap '(( paused )) && { paused=0; t0=$((t0 + $(date +%s) - pause_t)); (( job > 0 )) && { pkill -CONT -P "$job" 2>/dev/null; kill -CONT "$job" 2>/dev/null; }; }' USR2
    for f in "${arcs[@]}"; do
        local dir name base lc rc=0
        name="$(basename -- "$f")"; base="$(strip_ext "$name")"; lc="${name,,}"
        dir="${dest:-$(dirname -- "$f")}"
        mkdir -p -- "$dir" 2>/dev/null
        [[ -w "$dir" ]] || { trap - TERM INT; say "$(printf '{"error":%s}' "$(json_str "Dossier en lecture seule : $dir")")"; rm -f "$err"; return 1; }
        tmp="$(mktemp -d "$dir/.extraction-XXXXXX")" || { trap - TERM INT; say '{"error":"Dossier temporaire impossible"}'; return 1; }
        case "$lc" in
            *.tar|*.tar.gz|*.tgz|*.tar.xz|*.txz|*.tar.bz2|*.tbz2|*.tar.zst|*.tzst)
                tar -xf "$f" -C "$tmp" 2>"$err" & ;;
            *.zst)
                zstd -q -d "$f" -o "$tmp/$base" 2>"$err" & ;;
            *)
                # Sans mot de passe : -p'' échoue tout de suite au lieu d'attendre.
                # Mot de passe : 7z le demande et le lit sur l'entrée standard
                # (sans -p : « -p » seul ne lit rien et échoue), jamais en argument.
                if [[ -n "$pass" ]]; then ( printf '%s\n' "$pass" | 7z x -y -bso0 -bsp0 -o"$tmp" -- "$f" ) 2>"$err" &
                else 7z x -y -p'' -bso0 -bsp0 -o"$tmp" -- "$f" 2>"$err" & fi ;;
        esac
        job=$!
        # Pause demandée entre deux archives : la suivante démarre déjà suspendue.
        (( paused )) && { sleep 0.2; pkill -STOP -P "$job" 2>/dev/null; kill -STOP "$job" 2>/dev/null; }
        local cur now pct eta speed
        while kill -0 "$job" 2>/dev/null; do
            cur=$(( done_bytes + $(du -sb -- "$tmp" 2>/dev/null | cut -f1) ))
            now=$(date +%s)
            read -r pct eta speed < <(awk -v c="$cur" -v T="$total" -v dt="$((now - t0))" 'BEGIN{
                p=(T>0)?int(c*100/T):0; if(p>99)p=99
                r=(dt>0)?c/dt:0; e=(r>0&&T>c)?int((T-c)/r):-1
                printf "%d %d %.1f\n", p, e, r/1048576 }')
            (( paused )) && { eta=-1; speed=0; }
            say "$(printf '{"pct":%s,"eta":%s,"speed":%s,"phase":"extract","name":%s,"paused":%s}' "$pct" "$eta" "$speed" "$(json_str "$name")" "$( (( paused )) && echo true || echo false)")"
            sleep 1
        done
        wait "$job"; rc=$?
        if (( rc != 0 )); then
            trap - TERM INT
            rm -rf -- "$tmp"
            if grep -qiE "password|wrong password|encrypted|mot de passe" "$err"; then
                say "$(printf '{"error":%s,"password":true}' "$(json_str "$([[ -n "$pass" ]] && echo "Mot de passe incorrect" || echo "Mot de passe requis") : $name")")"
            else
                say "$(printf '{"error":%s}' "$(json_str "Échec ($name) : $(tr '\n' ' ' < "$err" | cut -c1-160)")")"
            fi
            rm -f "$err"; pass=""; return 1
        fi
        done_bytes=$(( done_bytes + $(du -sb -- "$tmp" 2>/dev/null | cut -f1) ))
        # Un seul élément → il remonte ; sinon dossier au nom de l'archive.
        local real=() e out
        for e in "$tmp"/* "$tmp"/.[!.]*; do [[ -e "$e" ]] && real+=("$e"); done
        if (( ${#real[@]} == 0 )); then
            rm -rf -- "$tmp"; tmp=""; continue
        elif (( ${#real[@]} == 1 )); then
            out="$(free_name "$dir" "$(basename -- "${real[0]}")")"
            mv -- "${real[0]}" "$dir/$out" && rmdir -- "$tmp"
        else
            out="$(free_name "$dir" "$base")"
            mv -- "$tmp" "$dir/$out"
        fi
        tmp=""; last="$dir/$out"; count=$((count + 1))
        say "$(printf '{"extracted":%s}' "$(json_str "$f")")"
    done
    trap - TERM INT USR1 USR2
    pass=""; rm -f "$err"
    say "$(printf '{"done":true,"out":%s,"count":%s}' "$(json_str "$last")" "$count")"
}

show_cmd() {
    local f="$1" uri
    [[ -e "$f" ]] || f="$(dirname -- "$f")"
    uri="$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).absolute().as_uri())' "$f")"
    gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 \
        --method org.freedesktop.FileManager1.ShowItems "['$uri']" "" >/dev/null 2>&1 \
        || thunar "$(dirname -- "$1")" >/dev/null 2>&1 &
}

trash_checked_cmd() {
    local fmt="$1" arc="$2" mdp="$3"; shift 3
    local pass="" ok=0 n=0 p
    (( $# )) || { say '{"error":"Rien à mettre à la corbeille"}'; return 1; }
    [[ "$mdp" == 1 ]] && { IFS= read -r -t 15 pass || true; }
    case "$fmt" in
        none)    ok=1 ;;
        tar)     tar -tf "$arc" >/dev/null 2>&1 && ok=1 ;;
        tar.zst) tar --zstd -tf "$arc" >/dev/null 2>&1 && ok=1 ;;
        zip)     unzip -tqq "$arc" >/dev/null 2>&1 && ok=1 ;;
        7z)
            if [[ "$mdp" == 1 ]]; then
                # 7-Zip ne lit pas le mot de passe sur l'entrée standard pour « t » : il faudrait le passer en argument
                # (visible dans ps). Archive chiffrée = sans compression (-mx0) : elle doit peser au moins 98 % des originaux.
                local src got
                src=$(du -scb -- "$@" 2>/dev/null | tail -n 1 | cut -f1)
                got=$(stat -c %s -- "$arc" 2>/dev/null || echo 0)
                [[ -n "$pass" ]] && (( ${src:-0} > 0 && got * 100 >= src * 98 )) && ok=1
            else 7z t -bso0 -bsp0 -bse0 "$arc" >/dev/null 2>&1 && ok=1; fi ;;
    esac
    pass=""
    (( ok )) || { say '{"error":"Archive illisible à la relecture : originaux gardés"}'; return 1; }
    for p in "$@"; do gio trash -- "$p" 2>/dev/null && n=$((n + 1)); done
    say "$(printf '{"trashed":%d,"total":%d}' "$n" "$#")"
}

case "${1:-}" in
    size) shift; size_cmd "$@" ;;
    make) shift; make_cmd "$@" ;;
    extract) shift; extract_cmd "$@" ;;
    show) shift; show_cmd "$1" ;;
    trash-checked) shift; trash_checked_cmd "$@" ;;
    *) echo "usage: $0 size CHEMIN... | make FORMAT SORTIE EMPREINTE MDP CHEMIN... | show FICHIER" >&2; exit 2 ;;
esac
