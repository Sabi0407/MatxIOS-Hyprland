-- hypr-keybinds-faux-hl.lua — secours de hypr-keybinds-data.py (sans index de Hyprland) : exécute keybindings.lua (arg[1])
-- avec un faux « hl » qui note chaque hl.bind et écrit une ligne par raccourci (champs séparés par \31). Repris tel quel
-- de l'ancien hypr-keybinds-data.sh (25/12/2026).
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
