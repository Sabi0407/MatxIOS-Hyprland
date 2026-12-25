#!/bin/bash
# audit-micro.sh [pc|casque|tous] — mesure le micro intégré du PC et/ou le micro du casque (jack) et dit si chacun capte la voix.
#   Pour chaque micro : un bip grave → 2,5 s de SILENCE (bruit de fond), un bip aigu → 4 s où l'on PARLE sans s'arrêter.
#   On enregistre directement le micro matériel (pas le filtre anti-bruit, qui coupe tout ce qu'il prend pour du bruit).
#   Verdict d'après l'écart voix − bruit (SNR) : ≥ 20 dB excellent, 12–20 bon, 6–12 faible, < 6 aucun signal de voix.
#   Résultat (lignes « RESULT … » + JSON) : ~/.cache/dynamique-island/micro-audit.json. Verrou test-micro.lock pour que
#   casque-watch.py ne remette pas le port d'origine pendant la mesure ; ports et muets sont restaurés à la fin.
set -u
KIND="${1:-tous}"
RUN="${XDG_RUNTIME_DIR:-/tmp}"
LOCK="$RUN/test-micro.lock"
OUT="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/micro-audit.json"
TMP="$(mktemp -d "$RUN/audit-micro.XXXXXX")"
mkdir -p "$(dirname "$OUT")"

jack_actif() {
  local n
  for n in 0 1 2 3; do
    if amixer -c "$n" controls 2>/dev/null | grep -q "Headphone Jack"; then
      amixer -c "$n" cget "iface=CARD,name='$1'" 2>/dev/null | grep -q ': values=on'; return $?
    fi
  done
  return 1
}

# Deux cas : pilote HDA classique (UNE source, deux ports : micro intégré / micro casque) ou SOF (DEUX sources : …Mic1… et …Headset…).
tous_src="$(pactl list short sources | awk '$2 ~ /^alsa_input\./ && $2 !~ /monitor/ {print $2}')"
[ -z "$tous_src" ] && { echo "RESULT erreur aucune-source"; exit 1; }
src_casque="$(printf '%s\n' "$tous_src" | grep -i 'headset' | head -n1)"
src_pc="$(printf '%s\n' "$tous_src" | grep -i -E 'mic[0-9]|dmic|internal' | head -n1)"
if [ -z "$src_casque" ] && [ -z "$src_pc" ]; then    # HDA classique : une seule source, on change de port
  src_casque="$(printf '%s\n' "$tous_src" | head -n1)"; src_pc="$src_casque"
  PORT_PC=analog-input-internal-mic; PORT_CASQUE=analog-input-headset-mic
else
  PORT_PC=""; PORT_CASQUE=""
fi
declare -A port_avant mute_avant
for s in $(printf '%s\n%s\n' "$src_pc" "$src_casque" | sort -u); do
  [ -z "$s" ] && continue
  port_avant[$s]="$(pactl list sources | awk -v s="$s" '$1=="Name:" {cur=$2} cur==s && /Active Port:/ {print $3; exit}')"
  mute_avant[$s]="$(pactl get-source-mute "$s" | awk '{print $2}')"
done

restaurer() {
  local s
  for s in "${!port_avant[@]}"; do
    [ -n "${port_avant[$s]}" ] && pactl set-source-port "$s" "${port_avant[$s]}" >/dev/null 2>&1
    [ "${mute_avant[$s]}" = yes ] && pactl set-source-mute "$s" 1
  done
  rm -rf "$TMP" "$LOCK"
}
trap restaurer EXIT
: > "$LOCK"
for s in "${!port_avant[@]}"; do pactl set-source-mute "$s" 0; done

python3 -I - "$TMP" <<'EOF'
import math, struct, sys, wave
d = sys.argv[1]
def tone(name, freqs, dur=0.18):
    w = wave.open(f"{d}/{name}.wav", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000)
    for f in freqs:
        n = int(48000 * dur)
        w.writeframes(b"".join(struct.pack("<h", int(26000 * math.sin(2 * math.pi * f * i / 48000) * min(1, i / 400, (n - i) / 400))) for i in range(n)))
        w.writeframes(b"\0\0" * 2400)
    w.close()
tone("bip-silence", [440])
tone("bip-parle", [880, 880])
EOF

mesurer() {   # $1 = nom (pc|casque)   $2 = source   $3 = port (vide si la source est dédiée)
  local nom="$1" src="$2" port="$3"
  echo "STEP $nom"
  [ -n "$port" ] && pactl set-source-port "$src" "$port" >/dev/null 2>&1; sleep 0.6
  notify-send -t 2500 -u critical -a Audio -i audio-input-microphone "Test micro" "1. Silence : ne dis rien (2 s)" >/dev/null 2>&1
  pw-play "$TMP/bip-silence.wav"; sleep 0.3
  timeout 2.5 parec -d "$src" --channels=1 --rate=16000 --format=s16le > "$TMP/$nom-silence.raw" 2>/dev/null
  notify-send -t 4000 -u critical -a Audio -i audio-input-microphone "Test micro" "2. PARLE maintenant ! (4 s)" >/dev/null 2>&1
  pw-play "$TMP/bip-parle.wav"; sleep 0.2
  timeout 4 parec -d "$src" --channels=1 --rate=16000 --format=s16le > "$TMP/$nom-voix.raw" 2>/dev/null
  python3 -I - "$nom" "$TMP/$nom-silence.raw" "$TMP/$nom-voix.raw" "$OUT" <<'EOF'
import array, json, math, os, sys, time
nom, fs, fv, out = sys.argv[1:5]
def load(f):
    a = array.array("h"); a.frombytes(open(f, "rb").read()); return a
def db(x): return 20 * math.log10(max(x, 1) / 32768)
def frames(a, n=1600):   # 100 ms à 16 kHz, moyenne retirée (décalage continu)
    r = []
    for i in range(0, len(a) - n + 1, n):
        seg = a[i:i + n]; m = sum(seg) / n
        r.append(math.sqrt(sum((x - m) ** 2 for x in seg) / n))
    return r
s, v = load(fs), load(fv)
if len(s) < 8000 or len(v) < 16000:
    res = {"verdict": "erreur", "texte": "enregistrement trop court"}
else:
    fs_, fv_ = sorted(frames(s)), sorted(frames(v))
    bruit = fs_[len(fs_) // 2]
    voix = fv_[int(len(fv_) * 0.9) - 1] if len(fv_) > 1 else fv_[-1]
    snr = db(voix) - db(bruit)
    sat = sum(1 for x in v if abs(x) >= 32700) / len(v)
    dc = abs(sum(v) / len(v))
    if dc > 20000 or sat > 0.2: verdict, texte = "sature", "signal saturé ou bloqué : contact défectueux ou mauvais port"
    elif snr >= 20: verdict, texte = "excellent", "capte très bien la voix"
    elif snr >= 12: verdict, texte = "bon", "capte bien la voix"
    elif snr >= 6: verdict, texte = "faible", "voix à peine au-dessus du bruit : parler plus près ou vérifier la fiche"
    else: verdict, texte = "aucun", "aucune voix détectée : micro absent, mal enfiché, ou tu n'as pas parlé"
    res = {"bruit_dbfs": round(db(bruit), 1), "voix_dbfs": round(db(voix), 1), "snr_db": round(snr, 1),
           "pic": max(abs(x) for x in v), "satur_pct": round(sat * 100, 2), "verdict": verdict, "texte": texte}
print("RESULT %s %s bruit=%s voix=%s snr=%s verdict=%s" % (nom, res["verdict"], res.get("bruit_dbfs"), res.get("voix_dbfs"), res.get("snr_db"), res["verdict"]))
print("  → " + res["texte"])
try: data = json.load(open(out))
except Exception: data = {}
res["date"] = time.strftime("%F %T"); data[nom] = res
json.dump(data, open(out, "w"), ensure_ascii=False, indent=1)
EOF
}

case "$KIND" in pc|tous)
    if [ -n "$src_pc" ]; then mesurer pc "$src_pc" "$PORT_PC"; else echo "RESULT pc absent"; fi ;;
esac
case "$KIND" in
  casque|tous)
    if jack_actif "Headphone Jack"; then mesurer casque "$src_casque" "$PORT_CASQUE"
    else echo "RESULT casque nocasque"; fi ;;
esac
echo done
