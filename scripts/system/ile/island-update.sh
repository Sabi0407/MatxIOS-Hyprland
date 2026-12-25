#!/usr/bin/env bash
# island-update.sh — mise à jour SYSTÈME pilotée par l'île (Quickshell).
# (Les serveurs homelab ont leur propre script : island-homelab.sh.)
#
#   island-update.sh check [--notify]   liste les mises à jour (pacman, AUR, Flatpak)
#   island-update.sh remind [--force]   rappel du matin (9 h) : notifie les mises à jour restantes, tous les 3 jours
#   island-update.sh run                met tout à jour puis nettoie, sans terminal
#   island-update.sh clean              nettoie : orphelins, cache pacman (3 versions), Flatpak inutilisés + cache, fichiers temporaires de Brave
#   island-update.sh open               ouvre la page Mise à jour de l'île
#
# Étapes (publiées une par une dans "steps" pour la bulle de l'île) :
#   Système    UN seul pkexec (une saisie du mot de passe) : pacman -Syu, puis
#              la partie root de l'alias `clean` — orphelins, cache pacman
#              (garde 3 versions), journaux > 7 jours, caches /var secondaires ;
#   AUR        yay -Sua (--sudo pkexec) ;
#   Flatpak    flatpak update + runtimes inutilisés ;
#   Nettoyage  partie utilisateur de `clean` : cache yay et ~/.cache (sauf les
#              caches de l'île).
# AUR / Flatpak : erreurs réseau réessayées 3 fois ; si ça échoue encore,
# l'étape est REPORTÉE (avertissement) et la mise à jour continue au lieu de
# tout arrêter — l'AUR coupe parfois les connexions (« connection reset »).
set -u

STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
STATUS="$STATE/island-update.json"
LOG="$STATE/island-update.log"
LOCK="$STATE/island-update.lock"
NOTIFIED="$STATE/island-update.notified"
# Dernière vérification Flatpak réussie (époque, s) : le minuteur de 3 h (FLATPAK_QUOTIDIEN=1 dans island-update-check.service)
# ne la refait qu'une fois par jour, car elle coûte ~6 s de CPU et ~360 Mo (contre ~2 s pour pacman + AUR).
FP_TS="$STATE/island-update.flatpak-ts"
QS_PATH="$HOME/.config/quickshell/dynamique-island"
CACHE_KEEP=(dynamique-island quickshell cliphist wal hyprlock)   # wal : lu par Pywalfox (Firefox) ; hyprlock : image de l'avatar (sinon l'écran verrouillé la perd)
mkdir -p "$STATE"

# ─── État publié ──────────────────────────────────────────────────────
st_state=idle st_step="" st_line="" st_done=0 st_total=0
st_ok=null st_summary="" st_reboot=false st_freed=""
steps='[]'
repo='[]' aur='[]' fp='[]' checked_ts="" run_ts=""

if [ -s "$STATUS" ]; then
  eval "$(jq -r '
    @sh "repo=\(.repo // [] | tojson)",
    @sh "aur=\(.aur // [] | tojson)",
    @sh "fp=\(.flatpak // [] | tojson)",
    @sh "checked_ts=\(.checkedTs // "")",
    @sh "run_ts=\(.runTs // "")",
    @sh "st_ok=\(.ok | tojson)",
    @sh "st_summary=\(.summary // "")",
    @sh "st_freed=\(.freed // "")",
    @sh "steps=\(.steps // [] | tojson)",
    @sh "st_reboot=\(.reboot // false | tojson)"' "$STATUS" 2>/dev/null)"
fi

write_status(){
  jq -cn --arg state "$st_state" --arg step "$st_step" --arg line "$st_line" \
    --argjson done "$st_done" --argjson total "$st_total" \
    --argjson ok "$st_ok" --arg summary "$st_summary" --argjson reboot "$st_reboot" \
    --arg freed "$st_freed" --argjson steps "$steps" \
    --argjson repo "$repo" --argjson aur "$aur" --argjson flatpak "$fp" \
    --arg checkedTs "$checked_ts" --arg runTs "$run_ts" \
    '{state:$state, step:$step, line:$line, done:$done, total:$total, ok:$ok,
      summary:$summary, reboot:$reboot, freed:$freed, steps:$steps,
      repo:$repo, aur:$aur, flatpak:$flatpak, checkedTs:$checkedTs, runTs:$runTs}' \
    >"$STATUS.tmp" && mv -f "$STATUS.tmp" "$STATUS"
  progress_notify
}
# État d'une étape : pending | running | done | warn | failed | skip
set_step(){ steps="$(jq -c --arg n "$1" --arg s "$2" 'map(if .name == $n then .state = $s else . end)' <<<"$steps")"; }

# Progression : UNE notification à barre de progression (hint « value »), remplacée à chaque palier (même identifiant) ;
# le message final la remplace à son tour (avec la barre à 100 %, sinon l'île la garderait à son dernier palier).
prog_id=""; prog_last=""
progress_notify(){
  [ "$st_state" = running ] || return 0
  local pct=0 lab="$st_step" body id
  [ "$lab" = "Système" ] && lab="MAJ"
  [ "$st_total" -gt 0 ] && pct=$(( st_done * 100 / st_total ))
  pct=$(( pct / 5 * 5 ))                       # paliers de 5 % : pas de rafale de notifications
  [ "$lab|$pct" = "$prog_last" ] && return 0
  prog_last="$lab|$pct"
  body="$lab"; [ "$st_total" -gt 0 ] && body="$lab · $st_done/$st_total"
  local args=(-a "Mises à jour" -i system-software-update -h "int:value:$pct" -p)
  [ -n "$prog_id" ] && args+=(-r "$prog_id")
  id="$(notify-send "${args[@]}" "Mise à jour du PC" "$body" 2>/dev/null)" || return 0
  [ -n "$id" ] && prog_id="$id"
  return 0
}
notify(){
  local r=()
  if [ -n "$prog_id" ]; then
    r=(-r "$prog_id"); case " $* " in *" critical "*) ;; *) r+=(-h "int:value:100") ;; esac
    prog_id=""; prog_last=""
  fi
  notify-send -a "Mises à jour" -i system-software-update "${r[@]}" "$@" >/dev/null 2>&1 || true
}
open_page(){ qs -p "$QS_PATH" ipc call dynamique-island wifiCardView "" update >/dev/null 2>&1; }
# Notification de fin (réussite ou échec) avec « Voir le détail » : ouvre la fenêtre « Mises à jour en direct » sur l'onglet PC.
# Même rôle que notify() (remplace la notification de progression), mais la réponse est attendue en arrière-plan.
notify_end(){
  local r=()
  if [ -n "$prog_id" ]; then
    r=(-r "$prog_id"); case " $* " in *" critical "*) ;; *) r+=(-h "int:value:100") ;; esac
    prog_id=""; prog_last=""
  fi
  ( a="$(timeout 600 notify-send -a "Mises à jour" -i system-software-update "${r[@]}" -A open="Voir le détail" "$@" 2>/dev/null)"
    [ "$a" = open ] && qs -p "$QS_PATH" ipc call dynamique-island updateLiveOpen pc >/dev/null 2>&1 ) >/dev/null 2>&1 </dev/null 9>&- &
  disown 2>/dev/null || true
}

# "nom ancienne -> nouvelle [...]" -> [{name, old, new}]
arrow_list(){
  jq -R -s -c 'split("\n") | map(select(test(" -> ")) | split(" ")
    | {name: .[0], old: .[1], new: .[3]})'
}
# flatpak : "id<TAB>version" -> [{name, old:"", new}]
flatpak_list(){
  jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t")
    | {name: .[0], old: "", new: (.[1] // "")})'
}
count(){ jq -n --argjson a "$repo" --argjson b "$aur" --argjson c "$fp" '($a|length)+($b|length)+($c|length)'; }
free_bytes(){ df -B1 --output=avail / "$HOME" 2>/dev/null | awk 'NR>1 {s += $1} END {print s + 0}'; }
human(){ numfmt --to=iec --suffix=o --format='%.1f' "$1" 2>/dev/null | sed 's/\./,/; s/\([0-9]\)\([KMGT]\)o/\1 \2o/'; }

# ─── Vérification ─────────────────────────────────────────────────────
do_check(){
  local out rc
  st_state=checking; write_status
  out="$(checkupdates 2>/dev/null)"; rc=$?
  # checkupdates : 0 = mises à jour, 2 = rien, 1 = erreur (réseau, base)
  if [ "$rc" -eq 1 ]; then
    st_state=idle; st_summary="Vérification impossible (pas de réseau ?)"; st_ok=false
    write_status; return 1
  fi
  repo="$(printf '%s\n' "$out" | arrow_list)"
  aur="$(timeout 90 yay -Qua --color never 2>/dev/null | arrow_list)"
  [ -n "$aur" ] || aur='[]'
  # Flatpak : à chaque vérification manuelle et à chaque mise à jour ; une fois par jour seulement pour le minuteur de 3 h.
  # En cas d'échec (réseau), la liste précédente est gardée et la vérification sera retentée la prochaine fois.
  local fp_out now; now="$(date +%s)"
  if [ "${FLATPAK_QUOTIDIEN:-0}" != 1 ] || [ $(( now - $(cat "$FP_TS" 2>/dev/null || echo 0) )) -ge 86400 ]; then
    if fp_out="$(timeout 90 flatpak remote-ls --updates --columns=application,version 2>/dev/null)"; then
      fp="$(printf '%s\n' "$fp_out" | flatpak_list)"; [ -n "$fp" ] || fp='[]'
      printf '%s\n' "$now" >"$FP_TS"
    fi
  fi
  checked_ts="$(date -Iseconds)"
  # La vérification a réussi : l'ancien message d'échec ne doit plus s'afficher.
  st_ok=null; st_summary=""
  st_state=idle
  write_status
}

check(){
  exec 9>"$LOCK"
  flock -n 9 || exit 0          # une mise à jour tourne déjà
  do_check || exit 1
  [ "${1:-}" = "--notify" ] || exit 0

  # Notifie seulement ce qui n'a pas déjà été signalé.
  local cur new n r
  cur="$(jq -rn --argjson a "$repo" --argjson b "$aur" --argjson c "$fp" \
          '($a + $b + $c)[] | "\(.name) \(.new)"' | sort)"
  [ -n "$cur" ] || { : >"$NOTIFIED"; exit 0; }
  new="$(comm -23 <(printf '%s\n' "$cur") <(sort "$NOTIFIED" 2>/dev/null))"
  printf '%s\n' "$cur" >"$NOTIFIED"
  [ -n "$new" ] || exit 0
  # Verrou rendu AVANT d'attendre le clic sur la notification (jusqu'à
  # 10 min) : sinon « Mettre à jour » était refusé pendant tout ce temps.
  flock -u 9; exec 9>&-

  n="$(count)"
  # Titre seul : « 14 paquets », sans détail système / AUR / Flatpak.
  r="$(timeout 600 notify-send -a "Mises à jour" -i system-software-update \
        -A open="Voir" "$n paquet$([ "$n" -gt 1 ] && echo s)" 2>/dev/null)"
  [ "$r" = open ] && open_page
  exit 0
}

# Rappel des paquets (island-update-remind.timer, chaque matin à 9 h) : UNE notification tous les 3 jours, le matin
# seulement. Le timer passe tous les jours (et rattrape un PC éteint à 9 h) ; ici on laisse passer s'il est après 13 h
# ou si le dernier rappel date de moins de 3 jours. Revérifie puis notifie ce qui reste à mettre à jour ; rien à faire :
# pas de notification, et le compteur des 3 jours n'avance pas. `remind --force` ignore ces deux règles.
REMINDED="$STATE/island-update.reminded"
remind(){
  if [ "${1:-}" != "--force" ]; then
    [ "$(date +%-H)" -lt 13 ] || exit 0
    last="$(cat "$REMINDED" 2>/dev/null || echo 0)"
    [ $(( $(date +%s) - ${last:-0} )) -ge $(( 3 * 86400 - 7200 )) ] || exit 0
  fi
  exec 9>"$LOCK"
  flock -n 9 || exit 0
  do_check || exit 1
  local nsys nfp r body
  nsys="$(jq -n --argjson a "$repo" --argjson b "$aur" '($a|length)+($b|length)')"
  nfp="$(jq -n --argjson c "$fp" '$c|length')"
  # Rappel du matin : un nouveau noyau déjà installé attend toujours son redémarrage (la question ne revient qu'après 4 h).
  setsid -f "$(dirname "$(readlink -f "$0")")/reboot-prompt.sh" check 9>&- >/dev/null 2>&1 || true
  [ "$nsys" -gt 0 ] || exit 0
  body="$(jq -n --argjson a "$repo" --argjson b "$aur" '($a|length) as $r | ($b|length) as $u
          | [(if $r > 0 then "\($r) dépôts" else empty end), (if $u > 0 then "\($u) AUR" else empty end)] | join(" · ")' -r)"
  [ "$nfp" -gt 0 ] && body="$body · $nfp Flatpak"
  flock -u 9; exec 9>&-
  date +%s >"$REMINDED"
  r="$(timeout 600 notify-send -a "Mises à jour" -i system-software-update -A open="Voir" \
        "$nsys paquet$([ "$nsys" -gt 1 ] && echo s) Arch à mettre à jour" "$body" 2>/dev/null)"
  [ "$r" = open ] && open_page
  exit 0
}

# ─── Mise à jour ──────────────────────────────────────────────────────
# Lance une commande, journalise la sortie et publie la ligne courante ; les
# lignes pacman "(3/57) mise à jour de foo" donnent la progression.
# pacman tourne dans un pseudo-terminal (voir ROOT_SCRIPT) pour sortir ses
# barres de progression : sans elles, téléchargement et recherche des
# conflits entre fichiers restaient muets plusieurs minutes et l'île
# semblait bloquée sur la dernière ligne. Chaque rafraîchissement (\r)
# devient une ligne ; les codes de curseur sont retirés ; les lignes de
# barre ne vont au journal qu'une fois terminées (100 %).
run_cmd(){
  st_done=0; st_total=0; st_line=""; write_status
  local line last=0 now re='^\( *([0-9]+)/([0-9]+)\) (.*)$'
  local pkg='^(mise à (jour|niveau)|installation|réinstallation|suppression|upgrading|installing|reinstalling|removing)'
  local bar=' *\[[#-]*\] *([0-9]+)%$' tot='^Total \( *([0-9]+)/([0-9]+)\).*' rate='[0-9],?[0-9]* [KMG]?i?B/s' seen_total=0 pct
  while IFS= read -r line; do
    line="${line##*$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"
    pct=""
    if [[ "$line" =~ $bar ]]; then
      pct="${BASH_REMATCH[1]}"
      [ "$pct" = 100 ] && printf '%s\n' "$line" >>"$LOG"
      line="${line%%[*}"; line="${line%"${line##*[![:space:]]}"}"
    else
      printf '%s\n' "$line" >>"$LOG"
    fi
    [ -n "${line// /}" ] || continue
    if [[ "$line" =~ $tot ]]; then
      seen_total=1
      st_done=$((10#${BASH_REMATCH[1]})); st_total=$((10#${BASH_REMATCH[2]}))
      st_line="Téléchargement des paquets${pct:+ · $pct %}"
    elif [ -n "$pct" ] && [[ "$line" =~ $rate ]]; then
      # Barre d'un seul fichier : la ligne « Total » la remplace à l'écran.
      [ "$seen_total" -eq 1 ] || st_line="Téléchargement de ${line%% *}${pct:+ · $pct %}"
    elif [[ "$line" =~ $re ]]; then
      local n="${BASH_REMATCH[1]}" t="${BASH_REMATCH[2]}"
      st_line="${BASH_REMATCH[3]}"
      # (le second =~ écrase BASH_REMATCH : captures copiées avant)
      if [[ "$st_line" =~ $pkg ]]; then
        st_done=$((10#$n)); st_total=$((10#$t))
      fi
      [ -n "$pct" ] && [ "$pct" != 100 ] && st_line+=" · $pct %"
    else
      st_line="$line${pct:+ · $pct %}"
    fi
    now="${EPOCHREALTIME/[.,]/}"; now="${now:0:13}"   # ms
    if (( now - last >= 400 )); then write_status; last=$now; fi
  done < <(set -o pipefail; "$@" 2>&1 | stdbuf -o0 tr '\r' '\n' | sed -u 's/\x1b\[[0-9;?]*[A-Za-z]//g')
  local rc
  wait $!; rc=$?
  write_status          # dernière ligne, même si l'écriture était limitée
  return $rc
}

# Étape avec reprise sur erreur réseau : $1 = nom, $2 = essais, reste = commande.
NET_RE='request failed|connection reset|reset by peer|timed? ?out|could not resolve|temporary failure|tls|network is unreachable|failed to connect|unable to connect|curl'
STEP_NET=0   # 1 si le dernier échec de run_step_retry ressemble à une erreur réseau
run_step_retry(){
  local name="$1" tries="$2" k rc mark; shift 2
  st_step="$name"; set_step "$name" running; STEP_NET=0
  for ((k = 1; k <= tries; k++)); do
    printf '\n━━ %s%s ━━\n' "$name" "$([ "$k" -gt 1 ] && echo " (essai $k/$tries)")" >>"$LOG"
    mark=$(wc -l <"$LOG")
    run_cmd "$@"; rc=$?
    [ "$rc" -eq 0 ] && { set_step "$name" done; return 0; }
    [ "$rc" -eq 126 ] || [ "$rc" -eq 127 ] && return "$rc"      # mot de passe refusé
    # Erreur réseau ? on réessaie après une pause croissante.
    STEP_NET=0
    tail -n +"$((mark + 1))" "$LOG" | grep -qiE "$NET_RE" && STEP_NET=1
    if [ "$STEP_NET" -eq 1 ] && [ "$k" -lt "$tries" ]; then
      st_line="Réseau instable, nouvel essai dans $((k * 15)) s…"; write_status
      sleep $((k * 15))
      continue
    fi
    break
  done
  return "$rc"
}

fail(){  # $1 = code retour de l'étape
  st_state=idle; st_ok=false
  set_step "$st_step" failed
  if [ "$1" -eq 126 ] || [ "$1" -eq 127 ]; then
    st_summary="Annulée : mot de passe refusé ou fenêtre fermée"
  else
    st_summary="Échec à l'étape $st_step : ${st_line:-voir le journal}"
  fi
  st_summary="${st_summary:0:220}"
  st_step=""; st_line=""; st_done=0; st_total=0
  run_ts="$(date -Iseconds)"; write_status
  printf '\n✗ %s\n' "$st_summary" >>"$LOG"
  notify_end -u critical "Mise à jour échouée" "$st_summary"
  exit 1
}

# Partie root : UN pkexec (pacman + nettoyage root de l'alias `clean`).
# script : pseudo-terminal, pour que pacman affiche ses barres de progression (voir run_cmd) ; -e rend le code de sortie
# de pacman. Aucun commentaire DANS la chaîne : elle est lancée en root et la carte pkexec de l'île la résume.
ROOT_SCRIPT='
set -e
script -qefc "pacman -Syu --noconfirm --color never" /dev/null
echo "Nettoyage : cache pacman…"
paccache -rk3; paccache -ruk0
orph="$(pacman -Qtdq 2>/dev/null || true)"
if [ -n "$orph" ]; then echo "Nettoyage : orphelins…"; pacman -Rns --noconfirm $orph || true; fi
echo "Nettoyage : journaux de plus de 7 jours…"
journalctl --vacuum-time=7d >/dev/null 2>&1 || true
for d in /var/cache/man /var/cache/hyprpm /var/cache/swcatalog; do
  [ -d "$d" ] && find "$d" -mindepth 1 -delete 2>/dev/null || true
done
'

# Partie utilisateur de `clean` : cache yay et ~/.cache (sauf exclusions).
user_clean(){
  local c="${XDG_CACHE_HOME:-$HOME/.cache}" e b keep k
  echo "Cache yay…"
  [ -d "$c/yay" ] && find "$c/yay" -mindepth 1 -delete 2>/dev/null
  echo "Cache utilisateur (~/.cache)…"
  shopt -s dotglob nullglob
  for e in "$c"/*; do
    b="${e##*/}"; keep=0
    for k in "${CACHE_KEEP[@]}" yay; do [ "$b" = "$k" ] && keep=1; done
    [ "$keep" -eq 1 ] || rm -rf -- "$e" 2>/dev/null
  done
  shopt -u dotglob nullglob
  return 0
}

run(){
  exec 9>"$LOCK"
  flock -n 9 || { notify "Mise à jour déjà en cours"; exit 0; }
  st_ok=null; st_summary=""; st_reboot=false; st_freed=""
  printf 'Mise à jour du %s\n' "$(date '+%d/%m/%Y %H:%M')" >"$LOG"

  steps='[{"name":"Système","state":"pending"},{"name":"AUR","state":"pending"},{"name":"Flatpak","state":"pending"},{"name":"Nettoyage","state":"pending"}]'
  st_state=running; st_step="Recherche"; write_status
  do_check || { st_state=idle; write_status; notify -u critical "Mise à jour impossible" "$st_summary"; exit 1; }
  # do_check vient de publier « idle » : republier tout de suite « running »,
  # sinon l'île affichait un instant l'état repos (bouton, résumé) en pleine
  # mise à jour.
  st_state=running; write_status

  local nr na nf n rc before warns=()
  nr="$(jq 'length' <<<"$repo")"; na="$(jq 'length' <<<"$aur")"; nf="$(jq 'length' <<<"$fp")"
  n=$((nr + na + nf))
  [ "$na" -gt 0 ] || set_step AUR skip
  [ "$nf" -gt 0 ] || set_step Flatpak skip
  before="$(free_bytes)"

  # Système + nettoyage root : toujours (même sans paquet officiel, le
  # nettoyage de `clean` a besoin de root) → une seule saisie.
  st_step="Système"; set_step "Système" running
  printf '\n━━ Système ━━\n' >>"$LOG"
  run_cmd pkexec /usr/bin/env LANG=fr_FR.UTF-8 LC_ALL=fr_FR.UTF-8 /bin/sh -c "$ROOT_SCRIPT"
  rc=$?; [ "$rc" -eq 0 ] || fail "$rc"
  set_step "Système" done

  if [ "$na" -gt 0 ]; then
    run_step_retry "AUR" 3 yay -Sua --noconfirm --color never --answerdiff None \
      --answerclean None --answeredit None --removemake --sudo pkexec
    rc=$?
    if [ "$rc" -eq 126 ] || [ "$rc" -eq 127 ]; then fail "$rc"
    elif [ "$rc" -ne 0 ]; then
      set_step AUR warn
      if [ "$STEP_NET" -eq 1 ]; then warns+=("AUR reportée (réseau)"); else warns+=("AUR : échec de compilation, voir le journal"); fi
    fi
  fi
  if [ "$nf" -gt 0 ]; then
    run_step_retry "Flatpak" 3 sh -c 'flatpak update -y --noninteractive && flatpak uninstall --unused -y --noninteractive'
    rc=$?
    [ "$rc" -eq 0 ] || { set_step Flatpak warn; if [ "$STEP_NET" -eq 1 ]; then warns+=("Flatpak reporté (réseau)"); else warns+=("Flatpak : échec, voir le journal"); fi; }
  fi

  st_step="Nettoyage"; set_step Nettoyage running
  printf '\n━━ Nettoyage ━━\n' >>"$LOG"
  run_cmd user_clean
  set_step Nettoyage done

  # Noyau remplacé : les modules du noyau courant ont disparu.
  [ -d "/usr/lib/modules/$(uname -r)" ] || st_reboot=true
  local after=$(( $(free_bytes) - before ))
  [ "$after" -gt 0 ] && st_freed="$(human "$after")"

  st_step="Vérification"; st_line=""; st_done=0; st_total=0; write_status
  do_check >/dev/null 2>&1
  : >"$NOTIFIED"
  st_state=idle; st_step=""
  if [ "${#warns[@]}" -gt 0 ]; then
    st_ok=true
    st_summary="$n paquet(s) traités · $(IFS=,; echo "${warns[*]}" | sed 's/,/, /g')"
  else
    st_ok=true; st_summary="$n paquet(s) mis à jour"
  fi
  [ -n "$st_freed" ] && st_summary+=" · $st_freed libérés"
  [ "$st_reboot" = true ] && st_summary+=" · redémarrage conseillé (nouveau noyau)"
  run_ts="$(date -Iseconds)"; write_status
  printf '\n✓ %s\n' "$st_summary" >>"$LOG"
  notify_end "Système à jour" "$st_summary"
  # Nouveau noyau : « Redémarrer maintenant / Plus tard » dans l'île (détaché : la question attend le clic).
  if [ "$st_reboot" = true ]; then
    setsid -f "$(dirname "$(readlink -f "$0")")/reboot-prompt.sh" check 9>&- >/dev/null 2>&1 || true
  fi
}

# ─── Nettoyage à la demande (bouton « Nettoyer » du dock et de Réglages › Maintenance) ───────────────
# Rien d'autre n'est touché : ni journaux, ni ~/.cache, ni téléchargements. Une ligne JSON sur la sortie standard.
CLEAN_ROOT='
paccache -rk3; paccache -ruk0
orph="$(pacman -Qtdq 2>/dev/null || true)"
if [ -n "$orph" ]; then pacman -Rns --noconfirm $orph || true; fi
'
clean(){
  local before rc after notes=() brave_state="" d p freed_txt
  before="$(free_bytes)"
  pkexec /usr/bin/env LANG=fr_FR.UTF-8 LC_ALL=fr_FR.UTF-8 /bin/sh -c "$CLEAN_ROOT" >>"$LOG" 2>&1
  rc=$?
  if [ "$rc" -eq 126 ] || [ "$rc" -eq 127 ]; then jq -cn '{ok:false, msg:"Annulé"}'; return 0; fi
  [ "$rc" -eq 0 ] && notes+=("pacman") || notes+=("pacman (échec)")
  # Flatpak : runtimes inutilisés + cache utilisateur
  timeout 120 flatpak uninstall --unused -y --noninteractive >>"$LOG" 2>&1 && notes+=("Flatpak")
  [ -d "$HOME/.cache/flatpak" ] && find "$HOME/.cache/flatpak" -mindepth 1 -delete 2>/dev/null
  # Brave : fichiers temporaires (caches, stockage temporaire des sites) — seulement navigateur fermé
  if pgrep -x brave >/dev/null 2>&1 || pgrep -f '[B]raveSoftware' >/dev/null 2>&1; then
    brave_state="Brave ouvert : ignoré"
  else
    for d in "$HOME/.config/BraveSoftware"/*/ ; do
      for p in "$d"Default "$d"Profile\ *; do
        [ -d "$p" ] || continue
        for t in Cache "Code Cache" GPUCache "File System" "Service Worker/CacheStorage" DawnCache GraphiteDawnCache; do
          [ -e "$p/$t" ] && rm -rf -- "$p/$t"
        done
      done
      for t in GrShaderCache ShaderCache GraphiteDawnCache component_crx_cache; do [ -e "$d$t" ] && rm -rf -- "$d$t"; done
    done
    [ -d "$HOME/.cache/BraveSoftware" ] && rm -rf -- "$HOME/.cache/BraveSoftware"
    notes+=("Brave")
  fi
  after=$(( $(free_bytes) - before ))
  [ "$after" -lt 0 ] && after=0
  freed_txt="$(human "$after")"
  [ -n "$freed_txt" ] || freed_txt="0 o"
  local msg="$freed_txt libérés · $(IFS=,; echo "${notes[*]}" | sed 's/,/, /g')"
  [ -n "$brave_state" ] && msg+=" · $brave_state"
  printf 'Nettoyage du %s : %s\n' "$(date '+%d/%m/%Y %H:%M')" "$msg" >>"$LOG"
  jq -cn --arg msg "$msg" --arg freed "$freed_txt" '{ok:true, msg:$msg, freed:$freed}'
}

case "${1:-}" in
  clean) clean ;;
  check) check "${2:-}" ;;
  remind) remind "${2:-}" ;;
  run)   run ;;
  open)  open_page ;;
  *) sed -n '2,7p' "$0"; exit 2 ;;
esac
