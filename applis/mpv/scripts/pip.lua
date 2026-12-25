local mp = require "mp"
local utils = require "mp.utils"

local pip_active = false
local previous = {}
local focus_pause_previously_enabled = nil

local tracked_props = {
    "ontop",
    "border",
    "window-scale",
    "window-maximized",
    "fullscreen",
    "window-pos"
}

local config = {
    scale = 0.32,      -- utilisé hors Hyprland
    width_ratio = 0.34,
    height_ratio = 0.32,
    resize_step = 1.12,
    min_width = 320,
    min_height = 180,
    margin_right = 24, -- marge depuis le bord droit
    margin_top = 72,   -- marge depuis le haut (évite de chevaucher l'île)
    ontop = "yes",
    border = "yes",    -- bordure active pour redimensionner facilement
    apply_delay = 0.06 -- secondes pour laisser mpv sortir du plein écran
}

local function resolve_position()
    local x = -(config.margin_right or 24)
    local y = config.margin_top or 58
    return string.format("%d:%d", x, y)
end

local function safe_get(prop)
    local ok, value = pcall(mp.get_property_native, prop)
    if ok then
        return value
    end
    return nil
end

local function format_value(value)
    if type(value) == "boolean" then
        return value and "yes" or "no"
    elseif type(value) == "number" then
        return string.format("%0.4f", value)
    end
    return value
end

local function safe_set(prop, value)
    if value == nil then
        return
    end
    local formatted = format_value(value)
    local ok = pcall(mp.commandv, "no-osd", "set", prop, formatted)
    if not ok then
        pcall(mp.set_property_native, prop, value)
    end
end

local function bool_from_value(value)
    if type(value) == "boolean" then
        return value
    end
    if type(value) == "number" then
        return value ~= 0
    end
    if type(value) == "string" then
        local normalized = value:lower()
        if normalized == "yes" or normalized == "on" or normalized == "true" or normalized == "1" then
            return true
        end
        if normalized == "no" or normalized == "off" or normalized == "false" or normalized == "0" then
            return false
        end
    end
    return nil
end

local function has_hyprland()
    local sig = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    return sig ~= nil and sig ~= ""
end

local function run_command(args)
    local result = utils.subprocess({ args = args, cancellable = false })
    if not result then
        return false, ""
    end
    return result.status == 0, result.stdout or ""
end

local function hyprctl_json(topic)
    local ok, out = run_command({ "hyprctl", "-j", topic })
    if not ok then
        return nil
    end
    return utils.parse_json(out)
end

-- Ce Hyprland tourne sur une config Lua (hl.*) : "hyprctl dispatch <nom> <args>"
-- brut echoue silencieusement dessus ("')' expected near ..."), il faut passer
-- par "hyprctl eval 'hl.dispatch(hl.dsp...(...))'". C'etait la vraie cause du
-- PiP qui ne se redimensionnait/positionnait jamais : chaque appel a
-- resizeactive/movewindowpixel/togglefloating echouait sans jamais remonter
-- d'erreur visible cote mpv.
local function hyprctl_eval(expr)
    run_command({ "hyprctl", "eval", "hl.dispatch(" .. expr .. ")" })
end

local function focused_monitor()
    local monitors = hyprctl_json("monitors")
    if type(monitors) ~= "table" then
        return nil
    end
    for _, mon in ipairs(monitors) do
        if mon and mon.focused then
            return mon
        end
    end
    return monitors[1]
end

local function monitor_for_window(active_window)
    if type(active_window) ~= "table" then
        return focused_monitor()
    end
    local mon_id = tonumber(active_window.monitor)
    local monitors = hyprctl_json("monitors")
    if type(monitors) ~= "table" then
        return focused_monitor()
    end
    if mon_id ~= nil then
        for _, mon in ipairs(monitors) do
            if mon and tonumber(mon.id) == mon_id then
                return mon
            end
        end
    end
    for _, mon in ipairs(monitors) do
        if mon and mon.focused then
            return mon
        end
    end
    return monitors[1]
end

local function clamp(value, min_value, max_value)
    if value < min_value then
        return min_value
    end
    if value > max_value then
        return max_value
    end
    return value
end

local function apply_hyprland_pip_layout()
    if not has_hyprland() then
        return
    end

    local active = hyprctl_json("activewindow")
    if type(active) == "table" then
        previous.hypr_floating = active.floating and true or false
    else
        previous.hypr_floating = nil
    end

    if previous.hypr_floating == false then
        hyprctl_eval("hl.dsp.window.float({ action = 'on' })")
    end

    local mon = monitor_for_window(active)
    if type(mon) ~= "table" then
        return
    end

    local mon_w = tonumber(mon.width) or 1280
    local mon_h = tonumber(mon.height) or 720
    local mon_x = tonumber(mon.x) or 0
    local mon_y = tonumber(mon.y) or 0

    local pip_w = math.max(320, math.floor(mon_w * (config.width_ratio or 0.30)))
    local pip_h = math.max(180, math.floor(mon_h * (config.height_ratio or 0.28)))
    local pip_x = mon_x + mon_w - pip_w - (config.margin_right or 24)
    local pip_y = mon_y + (config.margin_top or 72)

    hyprctl_eval(string.format("hl.dsp.window.resize({ x = %d, y = %d, relative = false })", pip_w, pip_h))
    hyprctl_eval(string.format("hl.dsp.window.move({ x = %d, y = %d })", pip_x, pip_y))
end

local function resize_hyprland_pip(multiplier)
    if not pip_active then
        mp.osd_message("Active d'abord le PiP (Alt+p)", 1.0)
        return
    end

    local active = hyprctl_json("activewindow")
    if type(active) ~= "table" or type(active.size) ~= "table" then
        return
    end

    local mon = monitor_for_window(active)
    if type(mon) ~= "table" then
        return
    end

    local cur_w = tonumber(active.size[1]) or 0
    local cur_h = tonumber(active.size[2]) or 0
    if cur_w <= 0 or cur_h <= 0 then
        return
    end

    local mon_w = tonumber(mon.width) or 1280
    local mon_h = tonumber(mon.height) or 720
    local mon_x = tonumber(mon.x) or 0
    local mon_y = tonumber(mon.y) or 0
    local max_w = math.max(config.min_width, mon_w - ((config.margin_right or 24) * 2))
    local max_h = math.max(config.min_height, mon_h - (config.margin_top or 72) - 24)

    local new_w = math.floor(cur_w * multiplier)
    local new_h = math.floor(cur_h * multiplier)
    new_w = clamp(new_w, config.min_width or 320, max_w)
    new_h = clamp(new_h, config.min_height or 180, max_h)

    local new_x = mon_x + mon_w - new_w - (config.margin_right or 24)
    local new_y = mon_y + (config.margin_top or 72)

    hyprctl_eval(string.format("hl.dsp.window.resize({ x = %d, y = %d, relative = false })", new_w, new_h))
    hyprctl_eval(string.format("hl.dsp.window.move({ x = %d, y = %d })", new_x, new_y))
    mp.osd_message(string.format("PiP %dx%d", new_w, new_h), 0.8)
end

local function resize_generic_pip(multiplier)
    if not pip_active then
        mp.osd_message("Active d'abord le PiP (Alt+p)", 1.0)
        return
    end
    local current = mp.get_property_number("window-scale", config.scale or 0.28)
    if not current then
        return
    end
    local target = current * multiplier
    safe_set("window-scale", target)
    safe_set("window-pos", resolve_position())
end

local function pip_grow()
    local step = config.resize_step or 1.12
    if has_hyprland() then
        resize_hyprland_pip(step)
    else
        resize_generic_pip(step)
    end
end

local function pip_shrink()
    local step = config.resize_step or 1.12
    if has_hyprland() then
        resize_hyprland_pip(1.0 / step)
    else
        resize_generic_pip(1.0 / step)
    end
end

local function restore_hyprland_layout()
    if not has_hyprland() then
        return
    end
    if previous.hypr_floating == false then
        hyprctl_eval("hl.dsp.window.float({ action = 'off' })")
    end
    previous.hypr_floating = nil
end

local function disable_focus_pause_for_pip()
    local state = bool_from_value(safe_get("user-data/focuspause-enabled"))
    focus_pause_previously_enabled = state
    if focus_pause_previously_enabled ~= false then
        pcall(mp.commandv, "script-message", "focuspause-set", "off")
    end
end

local function restore_focus_pause_after_pip()
    if focus_pause_previously_enabled then
        pcall(mp.commandv, "script-message", "focuspause-set", "on")
    end
    focus_pause_previously_enabled = nil
end

local function save_state()
    previous = {}
    for _, prop in ipairs(tracked_props) do
        previous[prop] = safe_get(prop)
    end
end

local function restore_state()
    for prop, value in pairs(previous) do
        safe_set(prop, value)
    end
    previous = {}
end

local function enable_pip()
    save_state()
    disable_focus_pause_for_pip()
    safe_set("fullscreen", false)
    safe_set("window-maximized", false)
    safe_set("ontop", config.ontop)
    safe_set("border", config.border)
    local function finalize()
        if has_hyprland() then
            apply_hyprland_pip_layout()
        else
            safe_set("window-scale", config.scale)
            safe_set("window-pos", resolve_position())
        end
        pip_active = true
        mp.osd_message("Picture-in-Picture activé (redim: SUPER+clic droit)", 1.8)
    end
    mp.add_timeout(config.apply_delay or 0.05, finalize)
end

local function disable_pip()
    restore_state()
    restore_hyprland_layout()
    restore_focus_pause_after_pip()
    pip_active = false
    mp.osd_message("Picture-in-Picture désactivé", 1.5)
end

local function toggle_pip()
    if pip_active then
        disable_pip()
    else
        enable_pip()
    end
end

mp.add_key_binding(nil, "toggle-pip", toggle_pip)
mp.register_script_message("toggle-pip", toggle_pip)
mp.add_key_binding(nil, "pip-grow", pip_grow)
mp.add_key_binding(nil, "pip-shrink", pip_shrink)
mp.register_script_message("pip-grow", pip_grow)
mp.register_script_message("pip-shrink", pip_shrink)
