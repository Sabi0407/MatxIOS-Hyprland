#!/usr/bin/env bash
# video-merge.sh — fusion de vidéos bout à bout pour l'île (VideoMerge.qml).
#
#   video-merge.sh probe FICHIER...        une ligne JSON par fichier :
#                                          {"path","dur","sig","ok"}
#   video-merge.sh merge SORTIE FICHIER... fusionne dans l'ordre donné ;
#                                          lignes JSON de progression :
#                                          {"mode"} puis {"pct","eta","speed"}…
#                                          puis {"done","out"} ou {"error"}
#   video-merge.sh history                 historique (JSON, plus récent d'abord,
#                                          avec « exists » : fichier encore là ?)
#   video-merge.sh history-rename AVANT APRÈS   suit un renommage
#   video-merge.sh history-forget SORTIE        retire une ligne
#   video-merge.sh history-clear                vide tout l'historique
#   video-merge.sh show FICHIER            ouvre son dossier dans Thunar, fichier sélectionné
#   video-merge.sh notify-done FICHIER [DÉTAIL]  notification « Fusion terminée »
#                                          avec le bouton « Afficher dans le dossier »
#
# Mode « copy » (mêmes codecs, résolution, images/s, audio) : les vidéos sont
# recopiées sans réencodage — rapide (quelques secondes) et sans perte.
# Pas de « -movflags +faststart » : il fait réécrire TOUT le fichier à la fin
# pour mettre l'index au début (≈ 5 min bloqué à 99 % pour 7 Go) ; mpv,
# Jellyfin et les navigateurs lisent très bien un MP4 avec l'index à la fin.
# Sinon mode « encode » : H.264 (CRF 20) + AAC, au format de la 1re vidéo
# (redimensionnée avec bandes noires si besoin ; silence ajouté si une vidéo
# n'a pas de son).
# Écrit d'abord dans « SORTIE.part » puis renomme : jamais de fichier à
# moitié écrit. Annulation (SIGTERM) : ffmpeg arrêté, fichier partiel effacé.
# La bulle « Copie » de l'île suit aussi la fusion pendant qu'elle tourne
# (~/.cache/dynamique-island/copies/Fusion vidéo.log, effacé à la fin).

set -u
COPYLOG="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/copies/Fusion vidéo.log"
# Historique des fusions réussies : une ligne JSON par fusion.
HISTORY="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/merge-history.jsonl"

json_str() { python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"; }

sig() {
    ffprobe -v error -show_entries stream=codec_type,codec_name,width,height,r_frame_rate,sample_rate,channels \
        -of csv=p=0 "$1" 2>/dev/null | sort | tr '\n' ';'
}
dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2>/dev/null | head -1; }

THUMBS="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/merge-thumbs"

probe() {
    # Une ligne JSON par fichier : durée, signature de format, résolution,
    # codecs, taille et aperçu (image à 15 % de la vidéo, gardée en cache).
    local f d s ok w h vc ac sz key th
    mkdir -p "$THUMBS"
    for f in "$@"; do
        d="$(dur "$f")"; s="$(sig "$f")"
        [[ -n "$d" && "$s" == *video* ]] && ok=true || ok=false
        IFS=, read -r vc w h < <(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height \
            -of csv=p=0 "$f" 2>/dev/null)
        ac="$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of csv=p=0 "$f" 2>/dev/null | head -1)"
        sz="$(stat -c %s "$f" 2>/dev/null || echo 0)"
        key="$(printf '%s|%s' "$f" "$(stat -c %Y "$f" 2>/dev/null)" | md5sum | cut -c1-16)"
        th="$THUMBS/$key.jpg"
        if [[ "$ok" == true && ! -s "$th" ]]; then
            ffmpeg -nostdin -v error -ss "$(awk -v d="$d" 'BEGIN{print d*0.15}')" -i "$f" -frames:v 1 \
                -vf "scale=320:-2" -q:v 5 -y "$th" 2>/dev/null || true
        fi
        [[ -s "$th" ]] || th=""
        # Nombre de vidéos dans le dossier : si on fusionne tout le dossier,
        # l'île prend son nom comme titre (dossier rangé par film).
        dc="$(find "$(dirname "$f")" -maxdepth 1 -type f \( -iname '*.mp4' -o -iname '*.mkv' -o -iname '*.mov' \
            -o -iname '*.m4v' -o -iname '*.webm' -o -iname '*.avi' -o -iname '*.ts' -o -iname '*.wmv' \
            -o -iname '*.mpg' -o -iname '*.mpeg' \) 2>/dev/null | wc -l)"
        printf '{"path":%s,"dur":%s,"sig":%s,"ok":%s,"w":%s,"h":%s,"vcodec":%s,"acodec":%s,"size":%s,"thumb":%s,"dircount":%s}\n' \
            "$(json_str "$f")" "${d:-0}" "$(json_str "$s")" "$ok" "${w:-0}" "${h:-0}" \
            "$(json_str "${vc:-?}")" "$(json_str "${ac:-aucun}")" "${sz:-0}" "$(json_str "$th")" "${dc:-0}"
    done
}

hms() { local s=${1%.*}; ((s < 0)) && s=0; printf '%d:%02d:%02d' $((s / 3600)) $((s % 3600 / 60)) $((s % 60)); }

# Sortie vers l'île ; si l'île a été relancée entre-temps (tube fermé), la
# fusion continue quand même et le script notifiera lui-même à la fin.
ORPHAN=0
say() { printf '%s\n' "$1" 2>/dev/null || ORPHAN=1; }

merge() {
    # Une relance de l'île ne doit pas tuer la fusion en cours.
    trap '' HUP PIPE
    local out="$1"; shift
    local files=("$@") n=$# total=0 f d mode=copy ref
    (( n >= 2 )) || { say '{"error":"Il faut au moins deux vidéos"}'; return 1; }
    ref="$(sig "${files[0]}")"
    for f in "${files[@]}"; do
        [[ -r "$f" ]] || { say "$(printf '{"error":%s}' "$(json_str "Fichier introuvable : ${f##*/}")")"; return 1; }
        d="$(dur "$f")"
        [[ -n "$d" ]] || { say "$(printf '{"error":%s}' "$(json_str "Vidéo illisible (incomplète ?) : ${f##*/}")")"; return 1; }
        total="$(awk -v a="$total" -v b="$d" 'BEGIN{print a+b}')"
        [[ "$(sig "$f")" == "$ref" ]] || mode=encode
    done
    say "$(printf '{"mode":"%s","total":%s}' "$mode" "$total")"

    # Dossier de sortie recréé à chaque fusion (même s'il a été supprimé),
    # et jamais d'écrasement : « nom (2).mp4 », « nom (3).mp4 »…
    mkdir -p "$(dirname "$out")"
    if [[ -e "$out" ]]; then
        local stem="${out%.*}" x="${out##*.}" k=2
        while [[ -e "$stem ($k).$x" ]]; do k=$((k + 1)); done
        out="$stem ($k).$x"
    fi
    local ext="${out##*.}" part="${out%.*}.part.${out##*.}" list links="" args=()
    list="$(mktemp --suffix=.txt)"
    mkdir -p "$(dirname "$COPYLOG")"
    : > "$COPYLOG"

    if [[ "$mode" == copy ]]; then
        # La liste de concaténation ne supporte pas tous les noms (retour à la
        # ligne, etc.) : on passe par des liens aux noms simples (1.mp4, 2.mp4…).
        links="$(mktemp -d)"
        local k=1
        for f in "${files[@]}"; do
            ln -s "$(realpath -- "$f")" "$links/$k.${f##*.}"
            printf "file '%s'\n" "$links/$k.${f##*.}" >> "$list"
            k=$((k + 1))
        done
        # Seulement l'image (0:V = vidéo, sans les vignettes intégrées) et le
        # son : les pistes de données, timecode ou images de couverture font
        # échouer le MP4 (« Cannot map stream … unsupported type »).
        args=(-f concat -safe 0 -i "$list" -map 0:V:0 -map "0:a?" -dn -sn -c copy)
    else
        # Format de référence : celui de la 1re vidéo.
        local w h fps i flt="" cat="" ai=$n has
        IFS=, read -r w h fps < <(ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate \
            -of csv=p=0 "${files[0]}")
        for f in "${files[@]}"; do args+=(-i "$f"); done
        for ((i = 0; i < n; i++)); do
            flt+="[$i:v:0]scale=$w:$h:force_original_aspect_ratio=decrease,pad=$w:$h:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=$fps[v$i];"
            has="$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "${files[i]}" | head -1)"
            if [[ -n "$has" ]]; then
                flt+="[$i:a:0]aresample=48000,aformat=channel_layouts=stereo[a$i];"
            else
                # Pas de son : silence de la même durée.
                args+=(-f lavfi -t "$(dur "${files[i]}")" -i "anullsrc=r=48000:cl=stereo")
                flt+="[$ai:a]anull[a$i];"
                ai=$((ai + 1))
            fi
            cat+="[v$i][a$i]"
        done
        flt+="${cat}concat=n=$n:v=1:a=1[v][a]"
        # Encodage par la puce graphique Intel (VAAPI, ~3× plus rapide que le
        # processeur) si elle répond ; sinon x264 sur le processeur.
        local dri=/dev/dri/renderD128
        if [[ -e "$dri" ]] && ffmpeg -v error -nostdin -vaapi_device "$dri" -f lavfi -i nullsrc=s=256x256 -frames:v 1 \
                -vf format=nv12,hwupload -c:v h264_vaapi -f null - 2>/dev/null; then
            args=(-vaapi_device "$dri" "${args[@]}" -filter_complex "$flt;[v]format=nv12,hwupload[vh]"
                  -map "[vh]" -map "[a]" -c:v h264_vaapi -qp 21)
        else
            args+=(-filter_complex "$flt" -map "[v]" -map "[a]" -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p)
        fi
        args+=(-c:a aac -b:a 192k)
    fi

    local fifo="$list.fifo"
    mkfifo "$fifo"
    ffmpeg -nostdin -hide_banner -loglevel error -y "${args[@]}" -progress "$fifo" -nostats "$part" \
        2> "$list.err" &
    local ff=$!
    trap 'kill "$ff" 2>/dev/null; wait "$ff" 2>/dev/null; rm -f "$part" "$list" "$list.err" "$fifo" "$COPYLOG"; [[ -n "$links" ]] && rm -rf -- "$links"; echo "{\"error\":\"Fusion annulée\"}"; exit 130' TERM INT

    local key val t=0 speed=0 pct eta
    while IFS='=' read -r key val; do
        case "$key" in
            out_time_us) [[ "$val" =~ ^[0-9]+$ ]] && t="$(awk -v u="$val" 'BEGIN{print u/1e6}')" ;;
            speed) speed="${val%x}"; speed="${speed// /}"; [[ "$speed" =~ ^[0-9.]+$ ]] || speed=0 ;;
            progress)
                # Fin du flux : reste l'écriture de l'index, la vérification
                # de durée et le renommage (quelques secondes).
                if [[ "$val" == end ]]; then
                    say '{"pct":99,"eta":-1,"speed":0,"phase":"final"}'
                    continue
                fi
                pct="$(awk -v t="$t" -v T="$total" 'BEGIN{p=(T>0)?t*100/T:0; if(p>99)p=99; printf "%d", p}')"
                eta="$(awk -v t="$t" -v T="$total" -v s="$speed" 'BEGIN{ if (s>0) printf "%d", (T-t)/s; else print -1 }')"
                say "$(printf '{"pct":%s,"eta":%s,"speed":%s}' "$pct" "$eta" "$speed")"
                printf '%s %s%% 0,00MB/s %s\n' "$(stat -c %s "$part" 2>/dev/null || echo 0)" "$pct" "$(hms "$eta")" >> "$COPYLOG"
                ;;
        esac
    done < "$fifo"
    wait "$ff"; local rc=$?
    trap - TERM INT
    # ffmpeg peut finir « sans erreur » alors qu'une vidéo source a disparu en
    # route (disque USB débranché : lecture coupée = fin de fichier). On
    # vérifie que la durée obtenue couvre bien toutes les vidéos (à 1 % près).
    local got
    if (( rc == 0 )) && [[ -s "$part" ]]; then
        got="$(dur "$part")"
        if ! awk -v g="${got:-0}" -v t="$total" 'BEGIN{exit !(g >= t*0.99 - 5)}'; then
            echo "Vidéo incomplète : $(hms "${got:-0}") sur $(hms "$total") — une source est devenue illisible (disque débranché ?)" > "$list.err"
            rc=1
        fi
    fi
    if (( rc == 0 )) && [[ -s "$part" ]]; then
        mv -f "$part" "$out"
        history_add "$out" "$mode" "$total" "${files[@]}"
        (( ORPHAN )) && notify_done "$out" &
        say "$(printf '{"done":true,"out":%s}' "$(json_str "$out")")"
    else
        rm -f "$part"
        say "$(printf '{"error":%s}' "$(json_str "$(tr '\n' ' ' < "$list.err" 2>/dev/null | cut -c1-200)")")"
    fi
    # La bulle « Copie » ne sert que pendant la fusion : la fin est annoncée
    # par l'île (VideoMerge), pas deux fois.
    rm -f "$list" "$list.err" "$fifo" "$COPYLOG"
    [[ -n "$links" ]] && rm -rf -- "$links"
    return "$rc"
}

# Ouvre le dossier du fichier dans le gestionnaire de fichiers, fichier sélectionné.
show() {
    local f="$1" uri
    [[ -e "$f" ]] || f="$(dirname "$f")"
    uri="$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).absolute().as_uri())' "$f")"
    gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 \
        --method org.freedesktop.FileManager1.ShowItems "['$uri']" "" >/dev/null 2>&1 \
        || thunar "$(dirname "$1")" >/dev/null 2>&1 &
}

# Notification de fin avec bouton : attend la réponse (ou la fermeture).
notify_done() {
    local out="$1" detail="${2:-}" a
    a="$(notify-send -a "Vidéos" -i video-x-generic-symbolic -A "show=Afficher dans le dossier" \
        "Fusion terminée" "${out##*/}${detail:+ · $detail}" 2>/dev/null)"
    [[ "$a" == show ]] && show "$out"
}

# Ajoute une fusion réussie à l'historique : SORTIE MODE DURÉE PARTIES...
history_add() {
    mkdir -p "$(dirname "$HISTORY")"
    python3 - "$HISTORY" "$@" <<'PYH' 2>/dev/null || true
import json, os, sys, time
hist, out, mode, dur, *parts = sys.argv[1:]
rec = {"date": int(time.time()), "out": out, "mode": mode, "dur": float(dur or 0),
       "size": os.path.getsize(out) if os.path.exists(out) else 0,
       "parts": [os.path.basename(p) for p in parts], "src": os.path.dirname(parts[0]) if parts else ""}
with open(hist, "a", encoding="utf-8") as f:
    f.write(json.dumps(rec, ensure_ascii=False) + "\n")
# Journal borné : 300 fusions au plus.
with open(hist, encoding="utf-8") as f:
    lines = f.readlines()
if len(lines) > 300:
    with open(hist, "w", encoding="utf-8") as f:
        f.writelines(lines[-300:])
PYH
}

# history | history-rename AVANT APRÈS | history-forget SORTIE
history_cmd() {
    python3 - "$HISTORY" "$@" <<'PYH'
import json, os, sys
hist, cmd, *args = sys.argv[1:]
rows = []
try:
    with open(hist, encoding="utf-8") as f:
        for l in f:
            try: rows.append(json.loads(l))
            except ValueError: pass
except OSError:
    pass
if cmd == "history":
    for r in rows: r["exists"] = os.path.exists(r.get("out", ""))
    print(json.dumps(sorted(rows, key=lambda r: -r.get("date", 0)), ensure_ascii=False))
    sys.exit(0)
if cmd == "history-rename":
    for r in rows:
        if r.get("out") == args[0]: r["out"] = args[1]
elif cmd == "history-forget":
    rows = [r for r in rows if r.get("out") != args[0]]
elif cmd == "history-clear":
    rows = []
os.makedirs(os.path.dirname(hist), exist_ok=True)
tmp = hist + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    for r in rows: f.write(json.dumps(r, ensure_ascii=False) + "\n")
os.replace(tmp, hist)
PYH
}

# Se raccroche à une fusion dont le script pilote a disparu (île relancée,
# script tué…) : ffmpeg tourne encore et écrit « X.part.ext » dans le dossier
# de sortie. Avancement estimé d'après ce que ffmpeg a déjà lu de ses entrées
# (/proc/PID/fdinfo), mêmes lignes JSON que merge + bulle « Copie ».
# Si le script qui l'a lancée tourne encore (fusion lancée hors de l'île), on
# suit SA progression (vraie, lue dans la bulle « Copie ») sans rien écrire.
# Ne finalise rien : à la fin, rapporte le fichier s'il a été renommé.
attach() {
    local outdir="$HOME/Téléchargements/Vidéo fusion" pid="" part="" p fd t
    for p in $(pgrep -u "$USER" -x ffmpeg); do
        for fd in /proc/"$p"/fd/*; do
            t="$(readlink "$fd" 2>/dev/null)" || continue
            [[ "$t" == "$outdir"/*.part.* ]] && { pid=$p; part=$t; break 2; }
        done
    done
    [[ -n "$pid" ]] || return 3
    local out="${part%.part.*}.${part##*.part.}" t0 r0="" rd tot pct eta follow=0 pp line
    pp="$(ps -o ppid= -p "$pid" | tr -d ' ')"
    tr '\0' ' ' < "/proc/$pp/cmdline" 2>/dev/null | grep -q "video-merge.sh merge" && follow=1
    say '{"mode":"encode"}'
    mkdir -p "$(dirname "$COPYLOG")"
    t0=$(date +%s)
    while kill -0 "$pid" 2>/dev/null; do
        if (( follow )); then
            # Ligne « octets pct% vitesse h:mm:ss » écrite par merge
            line="$(tail -n 1 "$COPYLOG" 2>/dev/null)"
            if [[ "$line" =~ ^[0-9]+\ ([0-9]+)%\ [^\ ]+\ ([0-9]+):([0-9]+):([0-9]+)$ ]]; then
                eta=$(( 10#${BASH_REMATCH[2]} * 3600 + 10#${BASH_REMATCH[3]} * 60 + 10#${BASH_REMATCH[4]} ))
                say "$(printf '{"pct":%s,"eta":%s,"speed":0}' "${BASH_REMATCH[1]}" "$eta")"
            fi
            sleep 2; continue
        fi
        read -r rd tot < <(python3 - "$pid" <<'PYA' 2>/dev/null
import os, sys
pid = sys.argv[1]; rd = tot = 0
for fd in os.listdir(f"/proc/{pid}/fd"):
    try:
        info = open(f"/proc/{pid}/fdinfo/{fd}").read().split()
        if int(info[info.index("flags:") + 1], 8) & 3: continue   # écriture : la sortie
        path = os.readlink(f"/proc/{pid}/fd/{fd}")
        if not os.path.isfile(path): continue
        tot += os.path.getsize(path); rd += int(info[info.index("pos:") + 1])
    except (OSError, ValueError, IndexError): pass
print(rd, tot)
PYA
)
        [[ "${tot:-0}" -gt 0 ]] || { sleep 2; continue; }
        [[ -n "$r0" ]] || r0=$rd
        pct=$(( rd * 100 / tot )); (( pct > 99 )) && pct=99
        eta=$(awk -v a="$r0" -v b="$rd" -v T="$tot" -v dt="$(( $(date +%s) - t0 ))" \
            'BEGIN{ r=(dt>0)?(b-a)/dt:0; if (r>0) printf "%d", (T-b)/r; else print -1 }')
        say "$(printf '{"pct":%s,"eta":%s,"speed":0}' "$pct" "$eta")"
        printf '%s %s%% 0,00MB/s %s\n' "$(stat -c %s "$part" 2>/dev/null || echo 0)" "$pct" "$(hms "$eta")" >> "$COPYLOG"
        sleep 2
    done
    (( follow )) || rm -f "$COPYLOG"
    # Laisse le temps à celui qui finalise de renommer le .part
    for _ in $(seq 60); do [[ -e "$out" ]] && break; sleep 1; done
    if [[ -e "$out" ]]; then say "$(printf '{"done":true,"out":%s}' "$(json_str "$out")")"; return 0; fi
    say '{"error":"Fusion interrompue (fichier .part laissé en place)"}'; return 1
}

case "${1:-}" in
    probe) shift; probe "$@" ;;
    merge) shift; merge "$@" ;;
    attach) attach ;;
    history|history-rename|history-forget|history-clear) history_cmd "$@" ;;
    show) shift; show "$1" ;;
    notify-done) shift; notify_done "$@" ;;
    *) echo "usage: $0 probe FICHIER... | merge SORTIE FICHIER... | history" >&2; exit 2 ;;
esac
