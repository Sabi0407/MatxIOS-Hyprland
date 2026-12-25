#!/usr/bin/env bash
# test-visio.sh [minutes | Ns] —  (ex. 10 = 10 minutes, 30s = 30 secondes) surveille la machine pendant une visio test et donne un bilan à la fin.
#   Mesure toutes les 2 s : charge processeur, température, fréquence du processeur et du GPU, mémoire, perte réseau (ping),
#   profil d'énergie, secteur. À la fin : pics, creux, plantages (coredumps), erreurs GPU / mémoire dans le journal.
#   Ctrl+C arrête plus tôt et affiche quand même le bilan. Journal complet : ~/.local/state/test-visio/<date>.log
set -u
export LC_ALL=C
MIN="${1:-10}"
HOST="${TEST_VISIO_PING:-1.1.1.1}"
DIR="$HOME/.local/state/test-visio"; mkdir -p "$DIR"
LOG="$DIR/$(date +%Y-%m-%d_%H-%M-%S).log"
START_TS="$(date '+%Y-%m-%d %H:%M:%S')"
case "$MIN" in *s) SECS="${MIN%s}" ;; *) SECS=$(( MIN * 60 )) ;; esac
END=$(( $(date +%s) + SECS ))
temp_f="$(for z in /sys/class/thermal/thermal_zone*; do [ "$(cat "$z/type" 2>/dev/null)" = x86_pkg_temp ] && echo "$z/temp" && break; done)"
gpu_f="$(ls /sys/class/drm/card*/gt_cur_freq_mhz /sys/class/drm/card*/gt/gt0/rps_cur_freq_mhz 2>/dev/null | head -1)"
max_f="$(ls /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq 2>/dev/null)"
cpu_stat() { awk '/^cpu /{print $2+$3+$4+$7+$8, $2+$3+$4+$5+$6+$7+$8}' /proc/stat; }
declare -a T C F M L
read -r b0 t0 < <(cpu_stat)
n=0; lost=0; sent=0
summary() {
  trap - INT TERM
  echo; echo "══ Bilan du test de visio ($START_TS → $(date '+%H:%M:%S'), $n mesures) ══"
  pk() { printf '%s\n' "$@" | sort -n | tail -1; }
  mn() { printf '%s\n' "$@" | sort -n | head -1; }
  [ "$n" -gt 0 ] || { echo "Aucune mesure."; exit 0; }
  echo "Charge processeur  : max $(pk "${C[@]}") %"
  [ -n "$temp_f" ] && echo "Température        : max $(pk "${T[@]}") °C (au-delà de 90 °C la machine ralentit)"
  [ -n "$max_f" ] && echo "Fréquence CPU      : min $(mn "${F[@]}") MHz (une chute brutale = bridage thermique ou profil économie)"
  echo "Mémoire disponible : min $(mn "${M[@]}") Mo"
  [ "$sent" -gt 0 ] && echo "Réseau (ping $HOST) : $lost perdu(s) sur $sent ; latence max ${maxlat:-?} ms"
  echo "Profil d'énergie   : $(powerprofilesctl get 2>/dev/null || echo ?)  ·  secteur : $(cat /sys/class/power_supply/AC*/online 2>/dev/null | head -1 | sed 's/1/branché/;s/0/sur batterie/')"
  echo "── Plantages depuis le début du test :"
  coredumpctl list --since "$START_TS" --no-pager 2>/dev/null | tail -n +2 | grep -v "^$" | grep -v "No coredumps" || echo "   aucun"
  echo "── Erreurs système (GPU, mémoire, thermique) depuis le début :"
  journalctl -k --since "$START_TS" --no-pager -g "GPU HANG|gpu hang|Out of memory|oom-kill|throttl|i915.*error|xe.*error" 2>/dev/null | grep -v "^-- " | tail -5 || true
  journalctl -k --since "$START_TS" --no-pager -g "GPU HANG|gpu hang|Out of memory|oom-kill|throttl|i915.*error|xe.*error" 2>/dev/null | grep -qv "^-- " || echo "   aucune"
  echo "Journal détaillé : $LOG"
  exit 0
}
trap summary INT TERM
echo "Test de visio : $MIN (minutes, ou « Ns » pour des secondes). Lancez Teams (caméra + micro allumés) ; Ctrl+C pour terminer avant."
echo "heure  cpu%  °C  cpuMHz  gpuMHz  memMo  ping" | tee "$LOG"
maxlat=0
while [ "$(date +%s)" -lt "$END" ]; do
  sleep 2
  read -r b1 t1 < <(cpu_stat)
  cpu=$(( t1 > t0 ? 100 * (b1 - b0) / (t1 - t0) : 0 )); b0=$b1; t0=$t1
  tmp=0; [ -n "$temp_f" ] && tmp=$(( $(cat "$temp_f") / 1000 ))
  fr=0; [ -n "$max_f" ] && fr=$(awk '{s+=$1} END{printf "%d", s/NR/1000}' /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq)
  gp=0; [ -n "$gpu_f" ] && gp=$(cat "$gpu_f")
  mem=$(awk '/MemAvailable/{printf "%d", $2/1024}' /proc/meminfo)
  png="$(LC_ALL=C ping -c1 -W1 "$HOST" 2>/dev/null | awk -F'time=' '/time=/{print $2+0}')"
  sent=$((sent + 1)); if [ -z "$png" ]; then lost=$((lost + 1)); png="perdu"; else awk "BEGIN{exit !($png > ${maxlat:-0})}" && maxlat="$png"; fi
  C+=("$cpu"); T+=("$tmp"); F+=("$fr"); M+=("$mem"); n=$((n + 1))
  printf '%s  %3d  %3d  %5d  %5d  %6d  %s\n' "$(date +%H:%M:%S)" "$cpu" "$tmp" "$fr" "$gp" "$mem" "$png" | tee -a "$LOG"
done
summary
