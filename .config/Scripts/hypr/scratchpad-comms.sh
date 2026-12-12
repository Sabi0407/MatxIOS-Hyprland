#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-}"
TARGET="${2:-}"

if ! command -v hyprctl >/dev/null 2>&1; then
  exit 0
fi

if ! hyprctl -j monitors >/dev/null 2>&1; then
  exit 0
fi

# Un scratchpad ne s'affiche PAS par-dessus une fenêtre en plein écran du bureau actif (film Jellyfin, mpv…) : « il ne s'ouvre pas ».
# Avant de l'afficher, on sort cette fenêtre du plein écran (elle reste ouverte, juste en fenêtre).
leave_fullscreen() {
  command -v jq >/dev/null 2>&1 || return 0
  local ws addr
  ws="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | .activeWorkspace.id' 2>/dev/null)"
  [[ -n "$ws" ]] || return 0
  addr="$(hyprctl -j clients 2>/dev/null | jq -r --argjson w "$ws" '[.[] | select(.workspace.id == $w and .fullscreen != 0)][0].address // empty' 2>/dev/null)"
  [[ -n "$addr" ]] || return 0
  hyprctl eval "hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = 'address:${addr}' }))" >/dev/null 2>&1 || true
}

toggle_special() {
  local workspace_name="$1" shown=""
  if command -v jq >/dev/null 2>&1; then
    shown="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | .specialWorkspace.name' 2>/dev/null)"
  fi
  [[ "$shown" == "special:${workspace_name}" ]] || leave_fullscreen   # on va l'AFFICHER (pas le cacher)
  hyprctl eval "local d = hl.dsp.workspace.toggle_special('${workspace_name}'); hl.dispatch(d)" >/dev/null 2>&1 || true
}

# Affiche le scratchpad seulement s'il est actuellement caché (ne le cache
# jamais) — utilisé par les fenêtres qui apparaissent toutes seules
# (ex. Jellysync) pour se montrer sans risquer de se recacher si l'utilisateur
# les avait déjà rouvertes lui-même.
show_special_if_hidden() {
  local workspace_name="$1"
  local mons
  mons="$(hyprctl -j monitors 2>/dev/null || true)"
  [[ -n "$mons" ]] || return 0
  if command -v jq >/dev/null 2>&1; then
    if printf '%s' "$mons" \
      | jq -e --arg w "special:${workspace_name}" 'any(.[]?; .specialWorkspace.name == $w)' \
      >/dev/null 2>&1; then
      return 0   # déjà affiché : ne rien faire
    fi
  fi
  toggle_special "$workspace_name"
}

has_window_class() {
  local class_regex="$1"
  local clients_json

  clients_json="$(hyprctl -j clients 2>/dev/null || true)"
  [[ -n "$clients_json" ]] || return 1

  if command -v jq >/dev/null 2>&1; then
    if printf '%s\n' "$clients_json" \
      | jq -e --arg re "$class_regex" 'any(.[]?; ((.class // "") | test($re)))' >/dev/null 2>&1; then
      return 0
    fi
    return 1
  fi

  if printf '%s\n' "$clients_json" | grep -Eiq "$class_regex"; then
    return 0
  fi
  return 1
}

launch_telegram() {
  if command -v Telegram >/dev/null 2>&1; then
    Telegram >/dev/null 2>&1 &
    return
  fi

  if command -v telegram-desktop >/dev/null 2>&1; then
    telegram-desktop >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch org.telegram.desktop >/dev/null 2>&1 &
    return
  fi

  if command -v flatpak >/dev/null 2>&1; then
    flatpak run org.telegram.desktop >/dev/null 2>&1 &
  fi

  return 0
}

launch_signal() {
  if command -v signal-desktop >/dev/null 2>&1; then
    signal-desktop >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch org.signal.Signal >/dev/null 2>&1 &
    return
  fi

  if command -v flatpak >/dev/null 2>&1; then
    flatpak run org.signal.Signal >/dev/null 2>&1 &
  fi

  return 0
}

launch_zapfast() {
  if command -v zapfast >/dev/null 2>&1; then
    setsid zapfast >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch zapfast >/dev/null 2>&1 &
  fi

  return 0
}

launch_spotify() {
  if command -v spotify >/dev/null 2>&1; then
    spotify >/dev/null 2>&1 &
    return
  fi

  if [[ -x "/opt/spotify/spotify" ]]; then
    /opt/spotify/spotify >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch spotify >/dev/null 2>&1 &
    return
  fi

  if command -v flatpak >/dev/null 2>&1; then
    flatpak run com.spotify.Client >/dev/null 2>&1 &
  fi

  return 0
}

launch_localsend() {
  if command -v localsend >/dev/null 2>&1; then
    localsend >/dev/null 2>&1 &
    return
  fi

  if [[ -x "/opt/localsend/localsend" ]]; then
    /opt/localsend/localsend >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch localsend >/dev/null 2>&1 &
  fi

  return 0
}

launch_veracrypt() {
  if command -v veracrypt >/dev/null 2>&1; then
    veracrypt >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch veracrypt >/dev/null 2>&1 &
  fi

  return 0
}

# Appelée uniquement quand aucune fenêtre qBittorrent n'existe : un processus
# encore vivant est donc figé (ou coincé dans le tray), et il bloquerait tout
# nouveau lancement via son lockfile/ipc-socket. On le tue puis on nettoie.
kill_stale_qbittorrent() {
  pgrep -x qbittorrent >/dev/null 2>&1 || return 0

  pkill -TERM -x qbittorrent 2>/dev/null
  local i
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    pgrep -x qbittorrent >/dev/null 2>&1 || break
    sleep 0.2
  done
  pkill -KILL -x qbittorrent 2>/dev/null
  sleep 0.3
  rm -f "$HOME/.config/qBittorrent/lockfile" "$HOME/.config/qBittorrent/ipc-socket"
}

launch_qbittorrent() {
  kill_stale_qbittorrent

  if command -v qbittorrent >/dev/null 2>&1; then
    setsid qbittorrent >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch org.qbittorrent.qBittorrent >/dev/null 2>&1 &
  fi

  return 0
}

launch_proton_pass() {
  if command -v proton-pass >/dev/null 2>&1; then
    proton-pass >/dev/null 2>&1 &
    return
  fi

  if command -v gtk-launch >/dev/null 2>&1; then
    gtk-launch me.proton.Pass >/dev/null 2>&1 &
    return
  fi

  if command -v flatpak >/dev/null 2>&1; then
    flatpak run me.proton.Pass >/dev/null 2>&1 &
  fi

  return 0
}

# Nom affiché dans la notification de redirection (voir redirect_to_normal_workspace).
app_label() {
  case "$1" in
    telegram) echo "Telegram" ;;
    signal) echo "Signal" ;;
    zapfast) echo "ZapFast" ;;
    spotify) echo "Spotify" ;;
    terminal) echo "Terminal" ;;
    proton-pass) echo "Proton Pass" ;;
    localsend) echo "LocalSend" ;;
    qbittorrent) echo "qBittorrent" ;;
    veracrypt) echo "VeraCrypt" ;;
    *) echo "$1" ;;
  esac
}

# Un scratchpad différent de celui demandé est déjà affiché (voir le garde
# dans toggle_or_launch) : plutôt que de remplacer le special affiché — donc
# de perdre de vue celui qu'on est en train de consulter — on ouvre/montre
# l'appli demandée sur le bureau normal courant du moniteur focus, en tuile
# (même logique de retrait du flottant forcé que detach_toggle), et on
# notifie laquelle + où.
redirect_to_normal_workspace() {
  local app="$1" workspace_name="$2" class_regex="$3"
  command -v jq >/dev/null 2>&1 || return 0

  local mon_json target_ws addr i
  mon_json="$(hyprctl -j monitors 2>/dev/null || true)"
  target_ws="$(printf '%s' "$mon_json" | jq -r '(.[] | select(.focused==true) | .activeWorkspace.id) // empty' 2>/dev/null)"
  [[ -n "$target_ws" && "$target_ws" != "null" ]] || target_ws="1"

  if ! has_window_class "$class_regex"; then
    case "$app" in
      telegram) launch_telegram ;;
      signal) launch_signal ;;
      zapfast) launch_zapfast ;;
      spotify) launch_spotify ;;
      terminal) kitty --class="kitty-scratch" --title="Terminal" >/dev/null 2>&1 & ;;
      proton-pass) launch_proton_pass ;;
      localsend) launch_localsend ;;
      qbittorrent) launch_qbittorrent ;;
      veracrypt) launch_veracrypt ;;
    esac
    i=0
    while [[ $i -lt 150 ]]; do
      sleep 0.1
      has_window_class "$class_regex" && break
      i=$((i + 1))
    done
  fi

  addr="$(hyprctl -j clients 2>/dev/null | jq -r --arg re "$class_regex" '[.[] | select((.class // "") | test($re))][0].address // empty' 2>/dev/null)"
  [[ -n "$addr" ]] || return 0

  # follow = false (et PAS de focus() explicite derrière) : le but est que le
  # scratchpad affiché reste affiché. Bouger la fenêtre vers le bureau normal
  # EN y faisant suivre le clavier compte pour Hyprland comme un changement
  # de bureau actif, qui referme le special affiché (binds:hide_special_on_
  # workspace_change) — le symétrique exact du bug qu'on corrige ici.
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = '${target_ws}', window = 'address:${addr}', follow = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'off', window = 'address:${addr}' }))" >/dev/null 2>&1 || true

  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Hyprland" -u low -i window-new \
      "$(app_label "$app")" "Ouvert sur le bureau ${target_ws} (scratchpad déjà occupé)" \
      -t 2500 >/dev/null 2>&1 || true
  fi
}

# Le scratchpad s'ouvre sur l'écran où se trouve le curseur (et non sur celui qui a le focus clavier). Désactivable :
# scratchFollowCursor = false dans flags.json. Donner le focus à un écran fait sauter le curseur au centre : on le remet où il était.
follow_cursor_monitor() {
  command -v jq >/dev/null 2>&1 || return 0
  [[ "$(jq -r '.scratchFollowCursor // true' "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json" 2>/dev/null)" == "false" ]] && return 0
  local pos x y mon
  pos="$(hyprctl cursorpos 2>/dev/null)" || return 0
  x="${pos%%,*}"; y="${pos##*, }"
  [[ "$x" =~ ^-?[0-9]+$ && "$y" =~ ^-?[0-9]+$ ]] || return 0
  mon="$(hyprctl -j monitors 2>/dev/null | jq -r --argjson x "$x" --argjson y "$y" \
    '[.[] | select(.disabled != true and .x <= $x and $x < (.x + (.width / .scale)) and .y <= $y and $y < (.y + (.height / .scale)))][0] | if . == null or .focused then empty else .name end' 2>/dev/null)"
  [[ -n "$mon" ]] || return 0
  hyprctl eval "hl.dispatch(hl.dsp.focus({ monitor = '${mon}' }))" >/dev/null 2>&1 || return 0
  hyprctl eval "hl.dispatch(hl.dsp.cursor.move({ x = ${x}, y = ${y} }))" >/dev/null 2>&1 || true
}

toggle_or_launch() {
  local app="$1"
  local workspace_name class_regex
  follow_cursor_monitor

  # Jellysync : rien à lancer, juste montrer/cacher la fenêtre si elle existe
  # déjà (elle apparaît toute seule quand un transfert démarre).
  if [[ "$app" == "jellyfin" ]]; then
    toggle_special "jellyfin"
    exit 0
  fi

  case "$app" in
    telegram)
      workspace_name="telegram"
      class_regex='^(telegram-desktop|telegramdesktop|TelegramDesktop|org\.telegram\.desktop|Telegram)$'
      ;;
    signal)
      workspace_name="signal"
      class_regex='^(signal|Signal|org\.signal\.Signal)$'
      ;;
    zapfast)
      workspace_name="zapfast"
      class_regex='^(zapfast|ZapFast)$'
      ;;
    spotify)
      workspace_name="spotify"
      class_regex='^(spotify|Spotify|com\.spotify\.Client)$'
      ;;
    terminal)
      workspace_name="terminal"
      class_regex='^kitty-scratch$'
      ;;
    proton-pass)
      workspace_name="protonpass"
      class_regex='^(Proton Pass|proton-pass|protonpass|ProtonPass|me\.proton\.Pass)$'
      ;;
    localsend)
      workspace_name="localsend"
      # StartupWMClass reel (cf. localsend.desktop) : org.localsend.localsend_app.
      class_regex='^(localsend|LocalSend|org\.localsend\.localsend_app)$'
      ;;
    qbittorrent)
      workspace_name="qbittorrent"
      class_regex='^(org\.qbittorrent\.qBittorrent|qBittorrent|qbittorrent)$'
      ;;
    veracrypt)
      workspace_name="veracrypt"
      class_regex='^(veracrypt|VeraCrypt)$'
      ;;
    *)
      exit 1
      ;;
  esac

  # Un AUTRE scratchpad est actuellement AFFICHÉ (pas juste focus clavier :
  # togglespecialworkspace peut laisser le focus sur une fenêtre du bureau
  # normal pendant qu'un special reste visible à l'écran — activewindow ne
  # suffit donc pas ici, il faut le specialWorkspace du moniteur, comme
  # show_special_if_hidden) : rediriger vers le bureau normal plutôt que de
  # remplacer le scratchpad affiché. Rappuyer sur la MÊME touche que celui
  # déjà affiché passe ici en dessous comme avant (bascule normale, donc le
  # cache).
  local cur_special=""
  if command -v jq >/dev/null 2>&1; then
    cur_special="$(hyprctl -j monitors 2>/dev/null | jq -r '(.[] | select(.focused==true) | .specialWorkspace.name) // empty' 2>/dev/null)"
  fi
  if [[ "$cur_special" == special:* && "$cur_special" != "special:${workspace_name}" ]]; then
    redirect_to_normal_workspace "$app" "$workspace_name" "$class_regex"
    exit 0
  fi

  return_from_beside "$app" "$workspace_name" && exit 0

  if has_window_class "$class_regex"; then
    toggle_special "$workspace_name"
    exit 0
  fi

  case "$app" in
    telegram) launch_telegram ;;
    signal) launch_signal ;;
    zapfast) launch_zapfast ;;
    spotify) launch_spotify ;;
    terminal) kitty --class="kitty-scratch" --title="Terminal" >/dev/null 2>&1 & ;;
    proton-pass) launch_proton_pass ;;
    localsend) launch_localsend ;;
    qbittorrent) launch_qbittorrent ;;
    veracrypt) launch_veracrypt ;;
  esac

  # Attendre que la fenêtre apparaisse (max 15s) puis toggler. Certaines
  # apps (VeraCrypt notamment) ignorent la regle de fenetre a la creation
  # (classe posee trop tard, ou geometrie imposee par l'app elle-meme) : la
  # fenetre apparait flottante sur le bureau normal au lieu du scratchpad,
  # ce qui rend « cacher » impossible ensuite (le special workspace est
  # vide, il n'y a rien a cacher). On force donc sa place explicitement
  # (comme detach_toggle le fait deja pour le sens retour) avant d'afficher
  # le special — redondant et inoffensif pour les apps dont la regle a deja
  # bien fonctionne.
  local i=0
  while [[ $i -lt 150 ]]; do
    sleep 0.1
    if has_window_class "$class_regex"; then
      settle_into_scratchpad "$app" "$workspace_name" "$class_regex"
      toggle_special "$workspace_name"
      if [[ "$app" == zapfast ]]; then
        # ZapFast se réactive de lui-même ~0,2 s après son ouverture et sort alors du scratchpad vers un bureau normal :
        # on le remet à sa place et on réaffiche le scratchpad une fois qu'il s'est calmé.
        sleep 2
        settle_into_scratchpad "$app" "$workspace_name" "$class_regex"
        show_special_if_hidden "$workspace_name"
      fi
      break
    fi
    i=$((i + 1))
  done
}

# Replace de force une fenetre tout juste lancee dans son special workspace,
# avec la taille par defaut du scratchpad, au cas ou sa window rule n'ait
# pas pris (voir le commentaire ci-dessus). Ne fait rien si elle y est deja.
settle_into_scratchpad() {
  local app="$1" workspace_name="$2" class_regex="$3"
  command -v jq >/dev/null 2>&1 || return 0
  local win ws addr
  win="$(hyprctl -j clients 2>/dev/null | jq -r --arg re "$class_regex" '[.[] | select((.class // "") | test($re))][0] // empty')"
  [[ -n "$win" ]] || return 0
  ws="$(jq -r '.workspace.name // empty' <<<"$win")"
  [[ "$ws" == "special:${workspace_name}" ]] && return 0
  addr="$(jq -r '.address // empty' <<<"$win")"
  [[ -n "$addr" ]] || return 0
  local w h
  read -r w h <<<"$(app_wh "$app")"
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = 'special:${workspace_name}', window = 'address:${addr}', follow = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on', window = 'address:${addr}' }))" >/dev/null 2>&1 || true
  sleep 0.2
  hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${addr}', x = ${w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.center({ window = 'address:${addr}' }))" >/dev/null 2>&1 || true
}

# ── Placement à la sortie du scratchpad (Super+M) ─────────────────────────────────────────────────────────
# Réglages par appli (Réglages › Scratchpad › Chaque scratchpad, clé scratchApps de flags.json) :
#   size  = small | normal | large | xl   taille de la fenêtre sortie ET du retour dans le scratchpad
#   place = left | center | right          où la fenêtre se pose sur l'écran
#   companion = none | thunar | terminal | obsidian | codium   ouvre cette appli à côté (fermée au retour, sauf si elle
#               était déjà ouverte avant : dans ce cas elle est seulement placée à côté, jamais fermée)
# Par défaut : Telegram à gauche avec Thunar (Téléchargements), Terminal en grand, les autres au centre en 900×600. Un Thunar déjà ouvert
# avant n'est jamais déplacé ni fermé. L'état d'un compagnon (adresses) est dans $XDG_RUNTIME_DIR/scratch-compagnon-<appli>.
FLAGS_JSON="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
CP_DIR="${XDG_RUNTIME_DIR:-/tmp}"
CP_GAP=16; CP_MARGIN=20
TG_CLASS_RE='^(telegram-desktop|telegramdesktop|TelegramDesktop|org\.telegram\.desktop|Telegram)$'

# Valeur d'un réglage d'appli : app_opt <appli> <clé> <défaut>
app_opt() {
  local v
  v="$(jq -r --arg a "$1" --arg k "$2" '(.scratchApps // "{}") | (fromjson? // {}) | (.[$a] // {}) | if has($k) then .[$k] else empty end' "$FLAGS_JSON" 2>/dev/null || true)"
  printf '%s' "${v:-$3}"
}
app_default() {   # <appli> <clé>
  case "$1:$2" in
    telegram:place) echo left ;;
    telegram:companion) echo thunar ;;
    terminal:size) echo large ;;
    *:size) echo normal ;;
    *:place) echo center ;;
    *:companion) echo none ;;
  esac
}
# Largeur et hauteur de la fenêtre d'une appli : "w h"
app_wh() {
  case "$(app_opt "$1" size "$(app_default "$1" size)")" in
    small) echo "700 450" ;;
    large) echo "1100 650" ;;
    xl)    echo "1300 780" ;;
    *)     echo "900 600" ;;
  esac
}
# Classe de fenêtre -> nom d'appli scratchpad (vide si ce n'en est pas une).
class_app() {
  case "$1" in
    telegram-desktop|telegramdesktop|TelegramDesktop|org.telegram.desktop|Telegram) echo telegram ;;
    signal|Signal|org.signal.Signal) echo signal ;;
    zapfast|ZapFast) echo zapfast ;;
    spotify|Spotify|com.spotify.Client) echo spotify ;;
    kitty-scratch) echo terminal ;;
    "Proton Pass"|proton-pass|protonpass|ProtonPass|me.proton.Pass) echo proton-pass ;;
    localsend|LocalSend|org.localsend.localsend_app) echo localsend ;;
    org.qbittorrent.qBittorrent|qBittorrent|qbittorrent) echo qbittorrent ;;
    veracrypt|VeraCrypt) echo veracrypt ;;
  esac
}

# Origine et hauteur utile du moniteur focus (sous la zone réservée de l'île) : "x y largeur hauteur_utile".
focused_area() {
  hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | "\(.x) \(.y + .reserved[1]) \(.width) \(.height - .reserved[1] - .reserved[3])"' | head -n1
}

# Compagnons possibles : "commande|regex de classe". Thunar s'ouvre sur Téléchargements, le terminal a sa propre classe.
companion_spec() {
  local dl
  case "$1" in
    thunar)
      dl="$(xdg-user-dir DOWNLOAD 2>/dev/null || true)"; [[ -d "$dl" ]] || dl="$HOME/Téléchargements"
      echo "thunar $dl|^(Thunar|thunar)\$" ;;
    terminal) echo 'kitty --class=kitty-compagnon --title=Terminal|^kitty-compagnon$' ;;
    obsidian) echo 'obsidian|^(obsidian|Obsidian)$' ;;
    codium)   echo 'codium|^(codium|VSCodium)$' ;;
  esac
}

# Ferme la fenêtre compagnon d'une appli (si elle existe encore et si on l'a ouverte nous-mêmes) et oublie l'état.
# Fichier d'état : ligne 1 = fenêtre de l'appli, ligne 2 = compagnon, ligne 3 = mode :
#   (vide)   compagnon ouvert pour l'occasion -> fermé au retour
#   adopted  appli à instance unique déjà ouverte -> laissée telle quelle
#   restore  Thunar déjà ouvert avant -> remis à sa place d'avant (ligne 4 = « bureau flottant x y l h »)
companion_close() {
  local st="$CP_DIR/scratch-compagnon-$1" th adopted geo ws fl x y w h
  [[ -r "$st" ]] || return 0
  th="$(sed -n 2p "$st" 2>/dev/null)"; adopted="$(sed -n 3p "$st" 2>/dev/null)"; geo="$(sed -n 4p "$st" 2>/dev/null)"
  pair_tag - "$(sed -n 1p "$st" 2>/dev/null)" "$th"
  rm -f "$st"
  [[ -n "$th" && "$adopted" != adopted ]] || return 0
  hyprctl -j clients 2>/dev/null | jq -e --arg a "$th" '.[] | select(.address==$a)' >/dev/null 2>&1 || return 0
  if [[ "$adopted" == restore ]]; then
    read -r ws fl x y w h <<<"$geo"
    [[ -n "${h:-}" ]] || return 0
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = '${ws}', window = 'address:${th}', follow = false }))" >/dev/null 2>&1 || true
    if [[ "$fl" == true ]]; then
      hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${th}', x = ${w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
      hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = ${x}, y = ${y}, window = 'address:${th}' }))" >/dev/null 2>&1 || true
    else
      hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'off', window = 'address:${th}' }))" >/dev/null 2>&1 || true
    fi
    return 0
  fi
  hyprctl eval "hl.dispatch(hl.dsp.window.close({ window = 'address:${th}' }))" >/dev/null 2>&1 || true
}

# Appli sortie avec un Thunar à côté (thunar_beside) : son raccourci la renvoie dans son scratchpad, caché,
# et Thunar est remis à sa place ou fermé. Renvoie 1 si l'appli n'est pas dans ce cas.
return_from_beside() {
  local app="$1" ws_name="$2" st="$CP_DIR/scratch-compagnon-$1" win w h
  [[ -r "$st" ]] || return 1
  win="$(sed -n 1p "$st")"
  hyprctl -j clients 2>/dev/null | jq -e --arg a "$win" '.[] | select(.address==$a) | select((.workspace.name // "") | startswith("special:") | not)' >/dev/null 2>&1 || return 1
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = 'special:${ws_name}', window = 'address:${win}', follow = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on', window = 'address:${win}' }))" >/dev/null 2>&1 || true
  read -r w h <<<"$(app_wh "$app")"
  sleep 0.2
  hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${win}', x = ${w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.center({ window = 'address:${win}' }))" >/dev/null 2>&1 || true
  companion_close "$app"
  return 0
}

# $1 = appli, $2 = adresse de sa fenêtre (déjà flottante, redimensionnée). La pose selon `place`, avec ou sans compagnon à côté.
place_window() {
  local app="$1" win="$2" place comp spec cmd re w h ox oy ow oh x_win x_th th_w y before addr="" adopted="" i
  place="$(app_opt "$app" place "$(app_default "$app" place)")"
  comp="$(app_opt "$app" companion "$(app_default "$app" companion)")"
  read -r w h <<<"$(app_wh "$app")"
  read -r ox oy ow oh <<<"$(focused_area)"
  [[ -n "${ox:-}" ]] || return 0
  y=$((oy + (oh - h) / 2))
  companion_close "$app"
  spec="$(companion_spec "$comp")"
  cmd="${spec%%|*}"; re="${spec#*|}"
  if [[ -z "$spec" ]] || ! command -v "${cmd%% *}" >/dev/null 2>&1; then
    case "$place" in
      left)  x_win=$((ox + CP_MARGIN)) ;;
      right) x_win=$((ox + ow - CP_MARGIN - w)) ;;
      *)     x_win=$((ox + (ow - w) / 2)) ;;
    esac
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = ${x_win}, y = ${y}, window = 'address:${win}' }))" >/dev/null 2>&1 || true
    return 0
  fi
  # Avec compagnon : la paire occupe la largeur de la fenêtre + celle du compagnon (même largeur, réduite sur un écran étroit, jamais < 400).
  th_w=$w
  (( w + CP_GAP + th_w + 2 * CP_MARGIN > ow )) && th_w=$(( ow - 2 * CP_MARGIN - CP_GAP - w ))
  (( th_w < 400 )) && th_w=400
  case "$place" in
    left)  x_win=$((ox + CP_MARGIN)); x_th=$((x_win + w + CP_GAP)) ;;
    right) x_th=$((ox + ow - CP_MARGIN - th_w)); x_win=$((x_th - CP_GAP - w)) ;;
    *)     x_win=$((ox + (ow - (w + CP_GAP + th_w)) / 2)); x_th=$((x_win + w + CP_GAP)) ;;
  esac
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = ${x_win}, y = ${y}, window = 'address:${win}' }))" >/dev/null 2>&1 || true

  before="$(hyprctl -j clients 2>/dev/null | jq -r --arg re "$re" '[.[] | select((.class // "") | test($re)) | .address] | join(" ")')"
  # shellcheck disable=SC2086
  setsid $cmd >/dev/null 2>&1 &
  for i in $(seq 1 50); do
    sleep 0.1
    addr="$(hyprctl -j clients 2>/dev/null | jq -r --arg b "$before" --arg re "$re" '[.[] | select((.class // "") | test($re)) | .address as $a | select((($b | split(" ")) | index($a)) == null) | $a][0] // empty')"
    [[ -n "$addr" ]] && break
  done
  if [[ -z "$addr" ]]; then
    # Appli à instance unique déjà ouverte (ex. Obsidian) : on la place à côté sans jamais la fermer au retour.
    addr="${before%% *}"
    [[ -n "$addr" ]] || return 0
    adopted=adopted
    local cur_ws
    cur_ws="$(hyprctl -j activeworkspace 2>/dev/null | jq -r '.id // empty')"
    [[ -n "$cur_ws" ]] && hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = '${cur_ws}', window = 'address:${addr}', follow = false }))" >/dev/null 2>&1 || true
  fi
  hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on', window = 'address:${addr}' }))" >/dev/null 2>&1 || true
  sleep 0.2
  hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${addr}', x = ${th_w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = ${x_th}, y = ${y}, window = 'address:${addr}' }))" >/dev/null 2>&1 || true
  printf '%s\n%s\n%s\n' "$win" "$addr" "$adopted" >"$CP_DIR/scratch-compagnon-$app"
  # Le compagnon reprend le focus un instant après son affichage : on rend la main à la fenêtre de l'appli.
  sleep 0.4
  hyprctl eval "hl.dispatch(hl.dsp.focus({ window = 'address:${win}' }))" >/dev/null 2>&1 || true
}

# Sort la fenêtre active de son scratchpad vers le workspace normal courant ;
# si elle est déjà sortie (fenêtre d'une app scratchpad sur un workspace
# normal), la remet dans son scratchpad. Même touche pour les deux sens.
detach_toggle() {
  command -v jq >/dev/null 2>&1 || exit 0
  local win class ws_name cur_ws target addr
  win="$(hyprctl -j activewindow 2>/dev/null || true)"
  [[ -n "$win" ]] || exit 0
  # Un Thunar compagnon a le focus : Super+M doit quand même renvoyer la fenêtre de L'APPLI dans son scratchpad.
  local st cur
  cur="$(jq -r '.address // empty' <<<"$win")"
  for st in "$CP_DIR"/scratch-compagnon-*; do
    [[ -r "$st" && "$cur" == "$(sed -n 2p "$st")" ]] || continue
    local app_win
    app_win="$(hyprctl -j clients 2>/dev/null | jq -c --arg a "$(sed -n 1p "$st")" '.[] | select(.address==$a)')"
    [[ -n "$app_win" ]] && win="$app_win"
    break
  done
  class="$(jq -r '.class // empty' <<<"$win")"
  ws_name="$(jq -r '.workspace.name // empty' <<<"$win")"
  addr="$(jq -r '.address // empty' <<<"$win")"
  [[ -n "$class" ]] || exit 0

  if [[ "$ws_name" == special:* ]]; then
    # Paire rangée par Échap (appli + Thunar dans le scratchpad) : elle ressort ensemble, côte à côte.
    local pst="$CP_DIR/scratch-compagnon-$(class_app "$class")" pth
    if [[ -r "$pst" ]]; then
      pth="$(sed -n 2p "$pst")"
      if hyprctl -j clients 2>/dev/null | jq -e --arg a "$pth" --arg w "$ws_name" '.[] | select(.address==$a and .workspace.name==$w)' >/dev/null 2>&1; then
        thunar_beside "$pth"
        return
      fi
    fi
    # Scratchpad -> workspace normal courant (le scratchpad se referme).
    cur_ws="$(hyprctl -j activeworkspace 2>/dev/null | jq -r '.id // empty')"
    [[ -n "$cur_ws" && "$cur_ws" -gt 0 ]] 2>/dev/null || cur_ws="1"
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = '${cur_ws}' }))" >/dev/null 2>&1 || true
    # Sortie du scratchpad : la fenetre reste FLOTTANTE sur le bureau courant
    # (demande du 13/10/2026, au lieu du retour en tuile), centree, a sa
    # taille par defaut — pas a une geometrie aleatoire.
    if [[ -n "$addr" ]]; then
      hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on', window = 'address:${addr}' }))" >/dev/null 2>&1 || true
      local fw fh app_out
      app_out="$(class_app "$class")"
      read -r fw fh <<<"$(app_wh "${app_out:-x}")"
      sleep 0.2
      hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${addr}', x = ${fw}, y = ${fh}, relative = false }))" >/dev/null 2>&1 || true
      if [[ -n "$app_out" ]]; then
        place_window "$app_out" "$addr"
      else
        hyprctl eval "hl.dispatch(hl.dsp.window.center({ window = 'address:${addr}' }))" >/dev/null 2>&1 || true
      fi
    fi
    return
  fi

  # Workspace normal -> retour au scratchpad de l'app, si c'en est une.
  target="$(class_app "$class")"
  [[ "$target" == "proton-pass" ]] && target="protonpass"
  [[ -n "$target" ]] || exit 0
  # follow = true (et non false) : sans ca, Hyprland redonne le focus a une
  # AUTRE fenetre du bureau normal des que celle-ci le quitte pour le
  # scratchpad. Un second Super+M agissait alors sur cette autre fenetre
  # par erreur au lieu de rebasculer la bonne — elle restait cachee dans
  # son scratchpad, comme disparue pour de bon.
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = 'special:${target}', follow = true, window = 'address:${addr}' }))" >/dev/null 2>&1 || true
  companion_close "$(class_app "$class")"
  # Symetrique du detach : une fois retiree de la tuile (juste au-dessus),
  # la regle de fenetre "floating" par classe ne se reapplique pas toute
  # seule sur un simple retour dans le special workspace (elle ne joue qu'a
  # la creation de la fenetre) — sans ca l'app revenait en scratchpad mais
  # restait tuilee dedans.
  if [[ -n "$addr" ]]; then
    hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on', window = 'address:${addr}' }))" >/dev/null 2>&1 || true
    # Taille par défaut du scratchpad (la même que dans windowrules.lua),
    # pas la dernière géométrie flottante connue (« taille aléatoire »).
    # Le petit sleep est
    # nécessaire : envoyé juste après le float toggle, une app Electron
    # (Proton Pass, Signal…) ignore le resize pendant sa transition.
    local w h
    read -r w h <<<"$(app_wh "$(class_app "$class")")"
    if (( w > 0 )); then
      sleep 0.2
      hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${addr}', x = ${w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
    fi
    # Hyprland restaure la derniere geometrie flottante connue, qui date de
    # juste avant le passage en tuile (n'importe ou dans le pavage) : sans
    # recentrage explicite la fenetre reapparaissait decalee/hors-cadre dans
    # le scratchpad, comme si elle avait disparu.
    hyprctl eval "hl.dispatch(hl.dsp.window.center({ window = 'address:${addr}' }))" >/dev/null 2>&1 || true
  fi
}

close_on_escape() {
  local active_ws=""

  if command -v jq >/dev/null 2>&1; then
    if active_ws="$(
      hyprctl -j activewindow 2>/dev/null \
        | jq -r '.workspace.name // empty' 2>/dev/null
    )"; then
      :
    else
      active_ws=""
    fi
  fi

  case "$active_ws" in
    special:telegram) toggle_special "telegram" ;;
    special:signal) toggle_special "signal" ;;
    special:zapfast) toggle_special "zapfast" ;;
    special:spotify) toggle_special "spotify" ;;
    special:terminal) toggle_special "terminal" ;;
    special:protonpass) toggle_special "protonpass" ;;
    special:jellyfin) toggle_special "jellyfin" ;;
    special:localsend) toggle_special "localsend" ;;
    special:qbittorrent) toggle_special "qbittorrent" ;;
    special:veracrypt) toggle_special "veracrypt" ;;
  esac
}

restore_last_closed() {
  local f="$HOME/.local/state/dynamique-island-last-closed-scratchpad" app
  local nf="$HOME/.local/state/dynamique-island-last-closed-window"
  # Seule la fermeture la plus récente compte (fichier modifié en dernier,
  # même déjà consommé/vidé) : une vieille entrée de scratchpad ne ressort
  # pas derrière une fenêtre normale fermée ou déjà rouverte depuis.
  if [[ -e "$nf" && ( ! -e "$f" || "$nf" -nt "$f" ) ]]; then
    restore_last_window "$nf"
    return 0
  fi
  if [[ -s "$f" ]]; then
    app="$(cat "$f")"
    : > "$f"
    if [[ -n "$app" ]]; then
      toggle_or_launch "$app"
      return 0
    fi
  fi
  # Repli fenetre normale (pas scratchpad) : window-events-daemon.py y a
  # deja ecrit la ligne de commande reelle (/proc/PID/cmdline au moment de
  # l'ouverture) NUL-separee, voir son commentaire — on la relit telle
  # quelle et on relance, Hyprland n'ayant aucune notion de "rouvrir" une
  # fenetre fermee, seulement de relancer la meme commande.
  restore_last_window "$nf"
}

restore_last_window() {
  local nf="$1"
  [[ -s "$nf" ]] || return 0
  local cmd=()
  mapfile -d '' -t cmd < "$nf"
  : > "$nf"
  [[ "${#cmd[@]}" -gt 0 ]] && setsid nohup "${cmd[@]}" >/dev/null 2>&1 &
}

# Préchargement à l'ouverture de session (Réglages › Scratchpad) : lance
# cachées les applis de scratchPreload (flags.json de l'île), sans les
# afficher — leur règle de fenêtre les range déjà « silent » dans leur
# special, le premier appel de raccourci est donc instantané.
preload_all() {
  command -v jq >/dev/null 2>&1 || return 0
  local flags="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
  local list app
  list="$(jq -r '(.scratchPreload // "[\"signal\",\"proton-pass\"]") | fromjson | .[]' "$flags" 2>/dev/null \
    || printf 'signal\nproton-pass\n')"
  for app in $list; do
    case "$app" in
      signal) pgrep -f signal-desktop >/dev/null 2>&1 || signal-desktop --start-in-tray >/dev/null 2>&1 & ;;
      telegram) pgrep -if telegram >/dev/null 2>&1 || { command -v Telegram >/dev/null 2>&1 && Telegram -startintray >/dev/null 2>&1 & } || launch_telegram ;;
      zapfast) pgrep -x zapfast >/dev/null 2>&1 || launch_zapfast ;;
      spotify) pgrep -x spotify >/dev/null 2>&1 || launch_spotify ;;
      # proton-pass) pgrep -f proton-pass >/dev/null 2>&1 || launch_proton_pass ;;
      localsend) pgrep -f localsend >/dev/null 2>&1 || { [[ -x /opt/localsend/localsend ]] && /opt/localsend/localsend --hidden >/dev/null 2>&1 & } ;;
      qbittorrent) pgrep -x qbittorrent >/dev/null 2>&1 || launch_qbittorrent ;;
      terminal) has_window_class '^kitty-scratch$' || kitty --class="kitty-scratch" --title="Terminal" >/dev/null 2>&1 & ;;
    esac
  done
}

# Étiquette « scratchpaire » sur l'appli et son Thunar côte à côte : Échap (keybindings.lua) la reconnaît.
pair_tag() {   # <+|-> <adresse>...
  local sign="$1" a; shift
  for a in "$@"; do
    [[ -n "$a" ]] && hyprctl eval "hl.dispatch(hl.dsp.window.tag({ tag = '${sign}scratchpaire', window = 'address:${a}' }))" >/dev/null 2>&1 || true
  done
}

# Échap sur l'appli ou son Thunar côte à côte : les deux rentrent ensemble dans le scratchpad (cachés, à leur place),
# et ressortent ensemble au prochain affichage. Super+M ou le raccourci de l'appli défont la paire (Thunar remis
# à sa place d'avant, ou fermé s'il a été ouvert pour l'occasion).
pair_stash() {
  local cur="$1" st win th app wsn a
  for st in "$CP_DIR"/scratch-compagnon-*; do
    [[ -r "$st" ]] || continue
    win="$(sed -n 1p "$st")"; th="$(sed -n 2p "$st")"
    [[ "$cur" == "$win" || "$cur" == "$th" ]] || continue
    app="${st##*/scratch-compagnon-}"; wsn="$app"; [[ "$app" == proton-pass ]] && wsn=protonpass
    for a in "$th" "$win"; do
      hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = 'special:${wsn}', window = 'address:${a}', follow = false }))" >/dev/null 2>&1 || true
    done
    return 0
  done
  pair_tag - "$cur"   # étiquette orpheline : plus de paire
}

# Thunar ouvert (ou rappelé par Mod+E) pendant qu'un scratchpad est affiché : il partait dessous / dans le scratchpad.
# On sort l'appli du scratchpad (comme Super+M) et on pose les deux côte à côte selon son réglage `place` (Telegram
# à gauche). Au retour de l'appli (Super+M ou son raccourci), un Thunar ouvert pour l'occasion est fermé ; un
# Thunar déjà ouvert avant ($2 = restore, passé par thunar-ici.sh) est remis à sa place d'avant.
# $1 = adresse de la fenêtre Thunar. Appelé par le crochet window.open (windowrules.lua) et par thunar-ici.sh.
thunar_beside() {
  command -v jq >/dev/null 2>&1 || return 0
  local th="$1" mode="${2:-}" geo="" sp clients win app cur_ws w h th_w ox oy ow oh y place x_win x_th i sz a c st
  sp="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | .specialWorkspace.name // empty' | head -n1)"
  [[ -n "$sp" ]] || return 0
  # Fenêtre principale seulement (pas les boîtes de copie) : la taille n'est connue qu'un instant après l'ouverture.
  for i in $(seq 1 10); do
    sz="$(hyprctl -j clients 2>/dev/null | jq -r --arg a "$th" '.[] | select(.address==$a) | .size[0]')"
    [[ -n "$sz" && "$sz" -gt 0 ]] 2>/dev/null && break
    sleep 0.05
  done
  [[ -n "$sz" && "$sz" -ge 500 ]] 2>/dev/null || return 0
  clients="$(hyprctl -j clients 2>/dev/null)"
  win=""; app=""
  while IFS=$'\t' read -r a c; do
    app="$(class_app "$c")"
    [[ -n "$app" ]] && { win="$a"; break; }
  done < <(jq -r --arg s "$sp" '.[] | select(.workspace.name==$s) | select(.title != "Media viewer" and (.fullscreen // 0) == 0)
             | "\(.address)\t\(.class)"' <<<"$clients")
  [[ -n "$win" ]] || return 0

  cur_ws="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused==true) | .activeWorkspace.id' | head -n1)"
  [[ -n "$cur_ws" && "$cur_ws" -gt 0 ]] 2>/dev/null || cur_ws=1
  read -r w h <<<"$(app_wh "$app")"
  read -r ox oy ow oh <<<"$(focused_area)"
  [[ -n "${ox:-}" ]] || return 0
  y=$((oy + (oh - h) / 2))
  th_w=$w
  (( w + CP_GAP + th_w + 2 * CP_MARGIN > ow )) && th_w=$(( ow - 2 * CP_MARGIN - CP_GAP - w ))
  (( th_w < 400 )) && th_w=400
  place="$(app_opt "$app" place "$(app_default "$app" place)")"
  case "$place" in
    left)  x_win=$((ox + CP_MARGIN)); x_th=$((x_win + w + CP_GAP)) ;;
    right) x_th=$((ox + CP_MARGIN)); x_win=$((x_th + th_w + CP_GAP)) ;;
    *)     x_win=$((ox + (ow - (w + CP_GAP + th_w)) / 2)); x_th=$((x_win + w + CP_GAP)) ;;
  esac

  # Position d'avant du Thunar déjà ouvert : « bureau flottant x y l h ».
  [[ "$mode" == restore ]] && geo="$(jq -r --arg a "$th" '.[] | select(.address==$a) | "\(.workspace.name) \(.floating) \(.at[0]) \(.at[1]) \(.size[0]) \(.size[1])"' <<<"$clients")"
  st="$CP_DIR/scratch-compagnon-$app"
  if [[ -r "$st" && "$(sed -n 2p "$st")" == "$th" ]]; then
    mode="$(sed -n 3p "$st")"; geo="$(sed -n 4p "$st")"   # même Thunar qu'avant : on garde son état d'origine
    rm -f "$st"
  else
    companion_close "$app"
  fi

  for a in "$win" "$th"; do
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = '${cur_ws}', window = 'address:${a}', follow = false }))" >/dev/null 2>&1 || true
    hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on', window = 'address:${a}' }))" >/dev/null 2>&1 || true
  done
  sleep 0.15
  hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${win}', x = ${w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.resize({ window = 'address:${th}', x = ${th_w}, y = ${h}, relative = false }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = ${x_win}, y = ${y}, window = 'address:${win}' }))" >/dev/null 2>&1 || true
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = ${x_th}, y = ${y}, window = 'address:${th}' }))" >/dev/null 2>&1 || true
  # Le scratchpad vidé reste parfois affiché (vide) : on le referme.
  hyprctl -j monitors 2>/dev/null | jq -e --arg s "$sp" '.[] | select(.focused==true) | select(.specialWorkspace.name==$s)' >/dev/null 2>&1 \
    && hyprctl eval "hl.dispatch(hl.dsp.workspace.toggle_special('${sp#special:}'))" >/dev/null 2>&1 || true
  printf '%s\n%s\n%s\n%s\n' "$win" "$th" "$mode" "$geo" >"$st"
  pair_tag + "$win" "$th"
  hyprctl eval "hl.dispatch(hl.dsp.focus({ window = 'address:${th}' }))" >/dev/null 2>&1 || true
}

case "$ACTION" in
  toggle) toggle_or_launch "$TARGET" ;;
  cote) thunar_beside "$TARGET" "${3:-}" ;;
  ranger) pair_stash "$TARGET" ;;
  preload) preload_all ;;
  escape) close_on_escape ;;
  detach) detach_toggle ;;
  reveal) show_special_if_hidden "$TARGET" ;;
  restore) restore_last_closed ;;
  *) exit 1 ;;
esac
