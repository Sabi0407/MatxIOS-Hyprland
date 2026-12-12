#!/usr/bin/env bash
set -euo pipefail

KEYBIND_FILE="${HYPR_KEYBIND_FILE:-$HOME/.config/hypr/configs/keybindings.lua}"
ENV_FILE="${HYPR_ENV_FILE:-$HOME/.config/hypr/configs/env.lua}"
records_file=""
current_order=0

declare -A VARS=()
declare -A LINE_SECTION=()
declare -A LINE_SUBSECTION=()
declare -A LINE_RAW=()

trim() {
  local value="${1-}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

capitalize_words() {
  local value="${1-}"
  local first=1
  local word=""
  local output=""

  for word in $value; do
    word="${word,,}"
    word="${word^}"
    if (( first )); then
      output="$word"
      first=0
    else
      output+=" $word"
    fi
  done

  printf '%s' "$output"
}

resolve_input_files() {
  if [[ ! -f "$KEYBIND_FILE" ]]; then
    if [[ "$KEYBIND_FILE" == *.lua && -f "${KEYBIND_FILE%.lua}.conf" ]]; then
      KEYBIND_FILE="${KEYBIND_FILE%.lua}.conf"
    elif [[ "$KEYBIND_FILE" == *.conf && -f "${KEYBIND_FILE%.conf}.lua" ]]; then
      KEYBIND_FILE="${KEYBIND_FILE%.conf}.lua"
    fi
  fi

  if [[ ! -f "$ENV_FILE" ]]; then
    if [[ "$ENV_FILE" == *.lua && -f "${ENV_FILE%.lua}.conf" ]]; then
      ENV_FILE="${ENV_FILE%.lua}.conf"
    elif [[ "$ENV_FILE" == *.conf && -f "${ENV_FILE%.conf}.lua" ]]; then
      ENV_FILE="${ENV_FILE%.conf}.lua"
    fi
  fi
}

normalize_section_name() {
  case "${1-}" in
    "Espaces de travail & scratchpad") printf 'Espaces & scratchpad' ;;
    "Captures & enregistrements") printf 'Captures & vidéos' ;;
    "Snap fenêtre (CTRL+SHIFT+Arrow)") printf 'Fenêtres & layout' ;;
    *) printf '%s' "${1-}" ;;
  esac
}

load_vars() {
  local line name value
  [[ -f "$ENV_FILE" ]] || return 0

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^\$([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*(.+)$ ]]; then
      name="${BASH_REMATCH[1]}"
      value="${BASH_REMATCH[2]}"
    elif [[ "$line" =~ ^local[[:space:]]+([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*\"(.*)\"[[:space:]]*$ ]]; then
      name="${BASH_REMATCH[1]}"
      value="${BASH_REMATCH[2]}"
    elif [[ "$line" =~ ^local[[:space:]]+([A-Za-z0-9_]+)[[:space:]]*=[[:space:]]*\'(.*)\'[[:space:]]*$ ]]; then
      name="${BASH_REMATCH[1]}"
      value="${BASH_REMATCH[2]}"
    else
      continue
    fi

    value="${value%%#*}"
    value="$(trim "$value")"
    [[ -n "$name" && -n "$value" ]] || continue
    VARS["$name"]="$value"
  done < "$ENV_FILE"
}

expand_vars() {
  local value="${1-}"
  local name
  for name in "${!VARS[@]}"; do
    value="${value//\$$name/${VARS[$name]}}"
  done
  printf '%s' "$value"
}

direction_label() {
  case "${1-}" in
    l|left) printf 'Gauche' ;;
    r|right) printf 'Droite' ;;
    u|up) printf 'Haut' ;;
    d|down) printf 'Bas' ;;
    b) printf 'Précédent' ;;
    f) printf 'Suivant' ;;
    toggle) printf 'Toggle' ;;
    *) printf '%s' "$1" ;;
  esac
}

kind_label() {
  case "${1-}" in
    bindm) printf 'Souris' ;;
    binde) printf 'Répétition' ;;
    bindel) printf 'Média' ;;
    bindl) printf 'Événement' ;;
    *) printf 'Clavier' ;;
  esac
}

pretty_key() {
  local key
  key="$(expand_vars "${1-}")"

  case "$key" in
    RETURN) printf 'Enter' ;;
    TAB) printf 'Tab' ;;
    SPACE) printf 'Space' ;;
    Escape) printf 'Esc' ;;
    Delete) printf 'Delete' ;;
    Print) printf 'Print' ;;
    apostrophe) printf "'" ;;
    equal) printf '=' ;;
    minus) printf '-' ;;
    left) printf 'Left' ;;
    right) printf 'Right' ;;
    up) printf 'Up' ;;
    down) printf 'Down' ;;
    slash) printf '/' ;;
    comma) printf ',' ;;
    period) printf '.' ;;
    mouse_down) printf 'Wheel Down' ;;
    mouse_up) printf 'Wheel Up' ;;
    mouse:272) printf 'Mouse Left' ;;
    mouse:273) printf 'Mouse Right' ;;
    code:10) printf '1' ;;
    code:11) printf '2' ;;
    code:12) printf '3' ;;
    code:13) printf '4' ;;
    code:14) printf '5' ;;
    code:15) printf '6' ;;
    code:16) printf '7' ;;
    code:17) printf '8' ;;
    code:18) printf '9' ;;
    code:19) printf '0' ;;
    KP_ADD) printf 'Numpad +' ;;
    KP_SUBTRACT) printf 'Numpad -' ;;
    KP_0) printf 'Numpad 0' ;;
    XF86AudioRaiseVolume) printf 'Volume +' ;;
    XF86AudioLowerVolume) printf 'Volume -' ;;
    XF86AudioMute) printf 'Mute' ;;
    XF86AudioMicMute) printf 'Mic Mute' ;;
    XF86AudioNext) printf 'Next Track' ;;
    XF86AudioPause) printf 'Pause' ;;
    XF86AudioPlay)  printf 'Play' ;;
    XF86AudioPrev) printf 'Previous Track' ;;
    XF86MonBrightnessUp) printf 'Brightness +' ;;
    XF86MonBrightnessDown) printf 'Brightness -' ;;
    XF86KbdBrightnessUp) printf 'Keyboard Light +' ;;
    XF86KbdBrightnessDown) printf 'Keyboard Light -' ;;
    XF86KbdLightOnOff) printf 'Keyboard Light Toggle' ;;
    XF86TouchpadToggle) printf 'Touchpad Toggle' ;;
    switch:on:Lid\ Switch) printf 'Lid Close' ;;
    switch:off:Lid\ Switch) printf 'Lid Open' ;;
    *)
      printf '%s' "$key"
      ;;
  esac
}

pretty_mods() {
  local mods token output=""
  mods="$(expand_vars "${1-}")"
  mods="$(trim "$mods")"
  [[ -n "$mods" ]] || return 0

  for token in $mods; do
    case "$token" in
      SUPER) token='Super' ;;
      SHIFT) token='Shift' ;;
      CTRL) token='Ctrl' ;;
      ALT) token='Alt' ;;
      *)
        token="$(capitalize_words "${token//_/ }")"
        ;;
    esac

    if [[ -n "$output" ]]; then
      output+=" + "
    fi
    output+="$token"
  done

  printf '%s' "$output"
}

format_combo() {
  local mods key prettyMods prettyKey
  mods="$(trim "${1-}")"
  key="$(trim "${2-}")"
  prettyMods="$(pretty_mods "$mods")"
  prettyKey="$(pretty_key "$key")"

  if [[ -n "$prettyMods" && -n "$prettyKey" ]]; then
    printf '%s + %s' "$prettyMods" "$prettyKey"
    return 0
  fi

  if [[ -n "$prettyKey" ]]; then
    printf '%s' "$prettyKey"
    return 0
  fi

  printf '%s' "$prettyMods"
}

format_combo_string() {
  local combo normalized mods="" key=""
  local -a parts=()
  local idx=0

  combo="$(expand_vars "${1-}")"
  combo="$(trim "$combo")"
  [[ -n "$combo" ]] || return 0

  if [[ "$combo" != *" + "* ]]; then
    format_combo "" "$combo"
    return 0
  fi

  normalized="${combo// + /$'\n'}"
  mapfile -t parts < <(printf '%s\n' "$normalized")
  if ((${#parts[@]} == 0)); then
    printf '%s' "$combo"
    return 0
  fi

  key="${parts[${#parts[@]}-1]}"
  for ((idx=0; idx<${#parts[@]}-1; idx++)); do
    if [[ -n "$mods" ]]; then
      mods+=" "
    fi
    mods+="${parts[$idx]}"
  done

  format_combo "$mods" "$key"
}

humanize_command() {
  local command token
  command="$(expand_vars "${1-}")"
  token="${command%% *}"
  token="${token##*/}"
  token="${token%.sh}"
  token="${token//-/ }"
  token="${token//_/ }"
  token="$(capitalize_words "$token")"
  printf '%s' "$token"
}

describe_exec() {
  local command
  command="$(expand_vars "${1-}")"

  case "$command" in
    *dynamique-island\ modeNext*) printf 'Mode suivant (Normal, Travail, Film, Nuit)' ;;
    firefox\ --private-window*) printf 'Firefox privé' ;;
    firefox*) printf 'Firefox' ;;
    kitty) printf 'Terminal Kitty' ;;
    thunar) printf 'Gestionnaire de fichiers' ;;
    obsidian\ */Documents/Cours/*) printf 'Obsidian Cours' ;;
    obsidian\ */Documents/Perso/*) printf 'Obsidian Perso' ;;
    copyq\ menu*) printf 'Historique presse-papiers (CopyQ)' ;;
    copyq\ eval*) printf 'Effacer historique presse-papiers' ;;
    proton-pass*) printf 'Proton Pass' ;;
    pavucontrol*) printf 'Panneau audio' ;;
    zathura*) printf 'Zathura' ;;
    *scratchpad-comms.sh\ toggle\ spotify*) printf 'Scratchpad Spotify' ;;
    *scratchpad-comms.sh\ toggle\ signal*) printf 'Scratchpad Signal' ;;
    *scratchpad-comms.sh\ toggle\ telegram*) printf 'Scratchpad Telegram' ;;
    *scratchpad-comms.sh\ toggle\ notes*) printf 'Scratchpad Notes (micro)' ;;
    *scratchpad-comms.sh\ toggle\ terminal*) printf 'Scratchpad Terminal' ;;
    *scratchpad-comms.sh\ escape*) printf 'Fermer scratchpad actif' ;;
    *snap-window.sh\ left*) printf 'Snap gauche (½ écran)' ;;
    *snap-window.sh\ right*) printf 'Snap droite (½ écran)' ;;
    *snap-window.sh\ up*) printf 'Snap haut (½ écran)' ;;
    *snap-window.sh\ down*) printf 'Snap bas (½ écran)' ;;
    *wal-backend-selector.sh*) printf 'Backend Pywal' ;;
    *toggle-layout.sh*) printf 'Changer le layout' ;;
    *lock-start.sh*) printf 'Verrouiller la session' ;;
    *reload-all.sh*) printf 'Recharger Hyprland' ;;
    *change-catppuccin-theme.sh*) printf 'Changer le thème Catppuccin' ;;
    *uv\ run\ hyprmod*) printf 'HyprMod' ;;
    *espace-travail-hyprland.sh*) printf 'Espace de travail Hyprland' ;;
    *gestion-capot-ecrans.sh\ fermer*) printf 'Mode capot fermé' ;;
    *gestion-capot-ecrans.sh\ ouvrir*) printf 'Mode capot ouvert' ;;
    *island-shot.sh\ ocr*) printf 'Lire le texte d\x27une zone' ;;
    *hyprquickshot-launch.sh*) printf 'Capture rapide' ;;
    *quickshell\ -p\ *HyprQuickShot.qml*) printf 'Capture rapide' ;;
    *ipc\ call\ dynamique-island\ quickRecord*) printf 'Enregistrer l'"'"'écran' ;;
    *ipc\ call\ dynamique-island\ recordStop*) printf "Arrêter l'enregistrement" ;;
    *liens-rapides.sh*) printf 'Liens rapides web' ;;
    *backup-usb.sh*) printf 'Sauvegarde USB' ;;
    *toggle_output_mute.sh*) printf 'Couper ou remettre le son' ;;
    playerctl\ next*) printf 'Titre suivant' ;;
    playerctl\ previous*) printf 'Titre précédent' ;;
    playerctl\ play-pause*) printf 'Lecture ou pause' ;;
    *auto-backlight.sh\ cycle*) printf 'Cycle rétroéclairage clavier' ;;
    *auto-backlight.sh\ up*) printf 'Augmenter rétroéclairage clavier' ;;
    *auto-backlight.sh\ down*) printf 'Baisser rétroéclairage clavier' ;;
    *toggle-touchpad.sh*) printf 'Basculer le touchpad' ;;
    hyprctl\ -q\ keyword\ cursor:zoom_factor\ 1*) printf 'Réinitialiser zoom curseur' ;;
    hyprctl\ -q\ keyword\ cursor:zoom_factor*) printf 'Ajuster zoom curseur' ;;
    *)
      humanize_command "$command"
      ;;
  esac
}

describe_dispatch() {
  local dispatcher="${1-}"
  local args detail action
  args="$(expand_vars "${2-}")"
  args="$(trim "$args")"

  case "$dispatcher" in
    exec)
      action="$(describe_exec "$args")"
      detail="$args"
      ;;
    killactive)
      action='Fermer fenêtre active'
      detail='Ferme la fenêtre courante'
      ;;
    togglefloating)
      action='Basculer fenêtre flottante'
      detail="${args:+Mode $args}"
      ;;
    fullscreen)
      action='Basculer plein écran'
      detail="${args:+Mode $args}"
      ;;
    togglegroup)
      action='Basculer groupe'
      detail='Ouvre ou ferme le groupage'
      ;;
    lockactivegroup)
      action='Verrouiller groupe actif'
      detail="${args:-Toggle}"
      ;;
    moveoutofgroup)
      action='Sortir du groupe'
      detail='Retire la fenêtre du groupe'
      ;;
    moveintogroup)
      action='Entrer dans un groupe'
      detail="$(direction_label "$args")"
      ;;
    changegroupactive)
      action="Changer d'onglet"
      detail="$(direction_label "$args")"
      ;;
    togglesplit)
      action='Basculer split'
      detail="Change l'orientation du split"
      ;;
    layoutmsg)
      action='Commande layout'
      detail="$args"
      ;;
    movefocus)
      action='Déplacer le focus'
      detail="$(direction_label "$args")"
      ;;
    movewindoworgroup)
      action='Déplacer fenêtre ou groupe'
      detail="$(direction_label "$args")"
      ;;
    movewindow)
      action='Déplacer fenêtre'
      detail="$(direction_label "$args")"
      ;;
    resizeactive)
      action='Redimensionner la fenêtre'
      detail="$args"
      ;;
    workspace)
      case "$args" in
        e+1) action='Workspace suivant'; detail='Défilement avant' ;;
        e-1) action='Workspace précédent'; detail='Défilement arrière' ;;
        *) action="Aller au workspace $args"; detail='Navigation workspace' ;;
      esac
      ;;
    movetoworkspace)
      if [[ "$args" == "special" ]]; then
        action='Envoyer au scratchpad'
        detail='Workspace spécial'
      else
        action="Envoyer vers workspace $args"
        detail='Déplacement de fenêtre'
      fi
      ;;
    togglespecialworkspace)
      action='Afficher ou masquer scratchpad'
      detail="${args:-special}"
      ;;
    exit)
      action='Quitter Hyprland'
      detail='Fermer la session graphique'
      ;;
    *)
      action="$(capitalize_words "${dispatcher//_/ }")"
      detail="$args"
      ;;
  esac

  printf '%s\x1f%s' "$action" "$detail"
}

emit_json() {
  local output_file="$1"
  jq -Rs '
    split("\n")
    | map(select(length > 0))
    | map(
        split("\u001f") as $row
        | {
            order: ($row[0] | tonumber),
            line: ($row[1] | tonumber),
            kind: $row[2],
            kindLabel: $row[3],
            section: $row[4],
            subsection: $row[5],
            combo: $row[6],
            action: $row[7],
            detail: $row[8],
            raw: $row[9]
          }
      )
  ' < "$output_file"
}

load_line_context() {
  local raw line payload
  local line_number=0
  local section=""
  local subsection=""
  local after_separator=0

  [[ -f "$KEYBIND_FILE" ]] || return 0

  while IFS= read -r raw || [[ -n "$raw" ]]; do
    line_number=$((line_number + 1))
    line="$(trim "$raw")"

    if [[ "$KEYBIND_FILE" == *.lua ]]; then
      if [[ "$line" == --\ ─* ]]; then
        after_separator=1
      elif [[ "$line" == --* ]]; then
        payload="${line#--}"
        payload="$(trim "$payload")"
        if [[ -n "$payload" ]]; then
          if (( after_separator )); then
            section="$(normalize_section_name "$payload")"
            subsection=""
          else
            subsection="$payload"
          fi
        fi
        after_separator=0
      elif [[ -n "$line" ]]; then
        after_separator=0
      fi
    else
      if [[ "$line" == '###'*'###' ]]; then
        payload="${line#\#\#\#}"
        payload="${payload%\#\#\#}"
        payload="$(trim "$payload")"
        if [[ "$payload" == *[[:alnum:]]* ]]; then
          section="$(normalize_section_name "$payload")"
          subsection=""
        fi
      elif [[ "$line" == '#'* ]]; then
        payload="${line#\#}"
        payload="$(trim "$payload")"
        if [[ "$payload" == *[[:alnum:]]* ]] && [[ "$payload" != Documentation* ]]; then
          subsection="$payload"
        fi
      fi
    fi

    LINE_SECTION["$line_number"]="$section"
    LINE_SUBSECTION["$line_number"]="$subsection"
    LINE_RAW["$line_number"]="$(trim "$raw")"
  done < "$KEYBIND_FILE"
}

emit_record() {
  local order="$1"
  local line_number="$2"
  local kind="$3"
  local section="$4"
  local subsection="$5"
  local combo="$6"
  local action="$7"
  local detail="$8"
  local raw="$9"

  printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \
    "$order" \
    "$line_number" \
    "$kind" \
    "$(kind_label "$kind")" \
    "$section" \
    "$subsection" \
    "$combo" \
    "$action" \
    "$detail" \
    "$raw" >> "$records_file"
}

process_binding_record() {
  local line_number="$1"
  local kind="$2"
  local combo_raw="$3"
  local action_type="$4"
  local payload1="${5-}"
  local payload2="${6-}"
  local combo action detail desc section subsection raw expanded_payload

  combo="$(format_combo_string "$combo_raw")"
  section="${LINE_SECTION[$line_number]:-}"
  subsection="${LINE_SUBSECTION[$line_number]:-}"
  raw="${LINE_RAW[$line_number]:-}"

  case "$action_type" in
    exec)
      expanded_payload="$(expand_vars "$payload1")"
      action="$(describe_exec "$payload1")"
      detail="$expanded_payload"
      ;;
    dispatch)
      desc="$(describe_dispatch "$payload1" "$payload2")"
      action="${desc%%$'\x1f'*}"
      detail="${desc#*$'\x1f'}"
      expanded_payload=""
      ;;
    *)
      expanded_payload="$(expand_vars "$payload1")"
      action="$(capitalize_words "${action_type//-/ }")"
      detail="$expanded_payload"
      ;;
  esac

  current_order=$((current_order + 1))
  emit_record \
    "$current_order" \
    "$line_number" \
    "$kind" \
    "$section" \
    "$subsection" \
    "$combo" \
    "$action" \
    "$detail" \
    "$raw"

}

parse_conf_bindings() {
  local line raw file_line_number=0
  local kind payload mods key dispatcher args combo desc action detail expanded_args

  while IFS= read -r raw || [[ -n "$raw" ]]; do
    file_line_number=$((file_line_number + 1))
    line="$(trim "$raw")"
    [[ -n "$line" ]] || continue
    [[ "$line" == '#'* ]] && continue

    line="${line%%#*}"
    line="$(trim "$line")"
    [[ -n "$line" ]] || continue

    if [[ "$line" =~ ^(bind[a-zm]*)[[:space:]]*=[[:space:]]*(.+)$ ]]; then
      kind="${BASH_REMATCH[1]}"
      payload="${BASH_REMATCH[2]}"

      mods=""
      key=""
      dispatcher=""
      args=""
      IFS=',' read -r mods key dispatcher args <<< "$payload"

      mods="$(trim "$mods")"
      key="$(trim "$key")"
      dispatcher="$(trim "$dispatcher")"
      args="$(trim "$args")"

      combo="$(format_combo "$mods" "$key")"
      desc="$(describe_dispatch "$dispatcher" "$args")"
      action="${desc%%$'\x1f'*}"
      detail="${desc#*$'\x1f'}"

      current_order=$((current_order + 1))
      emit_record \
        "$current_order" \
        "$file_line_number" \
        "$kind" \
        "${LINE_SECTION[$file_line_number]:-}" \
        "${LINE_SUBSECTION[$file_line_number]:-}" \
        "$combo" \
        "$action" \
        "$detail" \
        "${LINE_RAW[$file_line_number]:-}"

      expanded_args="$(expand_vars "$args")"
    fi
  done < "$KEYBIND_FILE"
}

resolve_lua_bin() {
  command -v lua5.4 >/dev/null 2>&1 && { printf 'lua5.4\n'; return 0; }
  command -v lua >/dev/null 2>&1 && { printf 'lua\n'; return 0; }
  command -v luajit >/dev/null 2>&1 && { printf 'luajit\n'; return 0; }
  return 1
}

parse_lua_bindings() {
  local lua_bin line_number kind combo action_type payload1 payload2

  lua_bin="$(resolve_lua_bin)" || return 1

  while IFS=$'\x1f' read -r line_number kind combo action_type payload1 payload2; do
    [[ -n "$line_number" ]] || continue
    process_binding_record "$line_number" "$kind" "$combo" "$action_type" "$payload1" "$payload2"
  done < <(
    "$lua_bin" - "$KEYBIND_FILE" <<'LUA'
local keybind_file = arg[1]
local binds = {}

local function dirname(path)
  return (path:gsub("[/\\][^/\\]+$", ""))
end

local config_root = dirname(dirname(keybind_file))
package.path = config_root .. "/?.lua;" .. config_root .. "/?/init.lua;" .. package.path

local function stringify(value)
  if value == nil then
    return ""
  end
  return tostring(value)
end

local function exec(command)
  return { __kind = "exec", command = stringify(command) }
end

local function dispatch(dispatcher, args)
  return { __kind = "dispatch", dispatcher = stringify(dispatcher), args = stringify(args) }
end

local function table_args(tbl)
  if type(tbl) ~= "table" then
    return ""
  end

  local keys = {}
  for key in pairs(tbl) do
    keys[#keys + 1] = key
  end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)

  local parts = {}
  for _, key in ipairs(keys) do
    parts[#parts + 1] = tostring(key) .. "=" .. tostring(tbl[key])
  end

  return table.concat(parts, " ")
end

local function kind_from_options(options)
  if type(options) ~= "table" then
    return "bind"
  end
  if options.mouse then
    return "bindm"
  end
  if options.locked and options.repeating then
    return "bindel"
  end
  if options.repeating then
    return "binde"
  end
  if options.locked then
    return "bindl"
  end
  return "bind"
end

local function capture_function_action(fn)
  local captured = nil
  local captured_dispatch = nil
  local original_execute = os.execute
  local original_dispatch = hl.dispatch

  os.execute = function(command)
    captured = command
    return true
  end
  hl.dispatch = function(action)
    if type(action) == "table" and action.__kind == "dispatch" then
      captured_dispatch = action
    end
    return true
  end

  pcall(fn)
  os.execute = original_execute
  hl.dispatch = original_dispatch

  if captured_dispatch then
    return captured_dispatch
  end

  if captured then
    local dispatcher, args = captured:match("^hyprctl%s+dispatch%s+([%w_]+)%s*(.-)%s*$")
    if dispatcher then
      return dispatch(dispatcher, args)
    end
    return exec(captured)
  end

  return { __kind = "function", command = "" }
end

hl = {
  env = function() end,
  config = function() end,
  monitor = function() end,
  dsp = {
    exec_cmd = function(command)
      return exec(command)
    end,
    layout = function(message)
      if message == "togglesplit" then
        return dispatch("togglesplit", "")
      end
      return dispatch("layoutmsg", message)
    end,
    focus = function(options)
      options = options or {}
      if options.direction ~= nil then
        return dispatch("movefocus", options.direction)
      end
      if options.workspace ~= nil then
        return dispatch("workspace", options.workspace)
      end
      return dispatch("movefocus", "")
    end,
    exit = function()
      return dispatch("exit", "")
    end,
    workspace = {
      toggle_special = function(name)
        return dispatch("togglespecialworkspace", name or "special")
      end,
    },
    group = {
      toggle = function()
        return dispatch("togglegroup", "")
      end,
      lock = function(mode)
        return dispatch("lockactivegroup", mode or "toggle")
      end,
      prev = function()
        return dispatch("changegroupactive", "b")
      end,
      next = function()
        return dispatch("changegroupactive", "f")
      end,
      move_window = function(direction)
        return dispatch("movewindoworgroup", direction or "")
      end,
    },
    window = {
      close = function()
        return dispatch("killactive", "")
      end,
      float = function(options)
        options = options or {}
        return dispatch("togglefloating", options.action or "")
      end,
      fullscreen = function(options)
        options = options or {}
        return dispatch("fullscreen", options.mode or "")
      end,
      move = function(options)
        options = options or {}
        if options.workspace ~= nil then
          return dispatch("movetoworkspace", options.workspace)
        end
        return dispatch("movewindow", options.direction or "")
      end,
      resize = function(options)
        return dispatch("resizeactive", table_args(options))
      end,
      drag = function()
        return dispatch("movewindow", "drag")
      end,
    },
  },
}

-- Certains binds sont des closures qui interrogent l'état d'Hyprland puis
-- appellent hl.dispatch(...). On fournit des stubs : hl.dispatch est
-- intercepté par capture_function_action, et hl.get_active_window renvoie une
-- fenêtre factice sur un workspace spécial pour que la closure Escape aille
-- jusqu'à son dispatch (fermeture du scratchpad focalisé).
hl.dispatch = function() end

function hl.get_active_window()
  return { workspace = { special = true, name = "special:scratchpad" } }
end

-- Tolérance aux évolutions de la config : tout nouveau dispatcher hl.dsp.*
-- (ou hl.dsp.<catégorie>.*) non encore implémenté ici renvoie un enregistrement
-- générique au lieu de planter dofile() — le raccourci apparaît alors dans le
-- panneau avec un libellé dérivé du nom du dispatcher. Idem pour tout hl.<x>
-- inconnu, neutralisé en no-op.
local function generic_dispatch(key)
  return function(a)
    if type(a) == "table" then
      return dispatch(key, table_args(a))
    end
    if a ~= nil then
      return dispatch(key, tostring(a))
    end
    return dispatch(key, "")
  end
end

local dsp_mt = { __index = function(_, key) return generic_dispatch(key) end }
setmetatable(hl.dsp, dsp_mt)
setmetatable(hl.dsp.window, dsp_mt)
setmetatable(hl.dsp.group, dsp_mt)
setmetatable(hl.dsp.workspace, dsp_mt)
setmetatable(hl, { __index = function(_, _key) return function() end end })

function hl.bind(combo, action, options)
  local info = debug.getinfo(2, "Sl")
  local entry = {
    line = info and info.currentline or 0,
    kind = kind_from_options(options),
    combo = stringify(combo),
    action = { __kind = "unknown", command = "" },
  }

  if type(action) == "function" then
    entry.action = capture_function_action(action)
  elseif type(action) == "table" then
    entry.action = action
  else
    entry.action = { __kind = "unknown", command = stringify(action) }
  end

  binds[#binds + 1] = entry
end

local ok, err = pcall(dofile, keybind_file)
if not ok then
  io.stderr:write(err, "\n")
  os.exit(1)
end

for _, entry in ipairs(binds) do
  local action = entry.action or {}
  local payload1 = ""
  local payload2 = ""

  if action.__kind == "exec" then
    payload1 = action.command or ""
  elseif action.__kind == "dispatch" then
    payload1 = action.dispatcher or ""
    payload2 = action.args or ""
  else
    payload1 = action.command or ""
  end

  io.write(
    tostring(entry.line or 0), "\31",
    tostring(entry.kind or "bind"), "\31",
    tostring(entry.combo or ""), "\31",
    tostring(action.__kind or "unknown"), "\31",
    tostring(payload1), "\31",
    tostring(payload2), "\n"
  )
end
LUA
  )
}

main() {
  resolve_input_files
  load_vars
  load_line_context

  records_file="$(mktemp)"
  trap '[[ -n ${records_file:-} ]] && rm -f "$records_file"' EXIT

  [[ -f "$KEYBIND_FILE" ]] || {
    printf '[]\n'
    exit 0
  }

  current_order=0

  if [[ "$KEYBIND_FILE" == *.lua ]]; then
    parse_lua_bindings || parse_conf_bindings
  else
    parse_conf_bindings
  fi

  emit_json "$records_file"
}

main "$@"
