local mp = require "mp"
local options = require "mp.options"

local opts = {
    enabled = true,
    pause_delay = 1.5, -- seconds before pausing on blur
    resume_delay = 0.2, -- short delay before resuming
    show_osd = true,
    osd_duration_pause = 1.2,
    osd_duration_resume = 0.8,
}
options.read_options(opts, "focus_pause")

local enabled = opts.enabled
local pending_timer
local resume_timer
local paused_by_script = false
local internal_pause_change = false
local last_effective_focus = nil

local function cancel_timer(timer)
    if timer then
        timer:kill()
    end
    return nil
end

local function set_pause(state)
    internal_pause_change = true
    mp.set_property_native("pause", state)
    internal_pause_change = false
end

local function osd_message(msg, duration)
    if opts.show_osd then
        mp.osd_message(msg, duration)
    end
end

local function publish_state()
    pcall(mp.set_property_native, "user-data/focuspause-enabled", enabled)
end

local function is_effectively_focused()
    local focused = mp.get_property_native("focused")
    local minimized = mp.get_property_native("window-minimized")
    return focused and not minimized
end

-- Sans son (muet, volume à 0 ou pas de piste audio) : la vidéo continue même sans le focus
local function sans_son()
    if mp.get_property_native("mute") or mp.get_property_native("ao-mute") then return true end
    if (mp.get_property_number("volume") or 100) <= 0 then return true end
    local systeme = mp.get_property_number("ao-volume")
    if systeme and systeme <= 0 then return true end
    return not mp.get_property_native("current-tracks/audio")
end

local function pause_if_needed()
    pending_timer = nil
    if not enabled then
        return
    end
    if mp.get_property_native("idle-active") then
        return
    end
    local focused = is_effectively_focused()
    local pause_state = mp.get_property_native("pause")
    if focused or pause_state or sans_son() then
        return
    end
    set_pause(true)
    paused_by_script = true
    osd_message("Lecture mise en pause (fenetre inactive)", opts.osd_duration_pause)
end

local function resume_if_needed()
    resume_timer = nil
    if not enabled then
        return
    end
    if not paused_by_script then
        return
    end
    if not is_effectively_focused() then
        return
    end
    if not mp.get_property_native("pause") then
        paused_by_script = false
        return
    end
    paused_by_script = false
    set_pause(false)
    osd_message("Reprise automatique", opts.osd_duration_resume)
end

local function update_focus_state()
    if not enabled then
        return
    end
    local focused = is_effectively_focused()
    if last_effective_focus == focused then
        return
    end
    last_effective_focus = focused

    -- cancel timers when focus toggles
    pending_timer = cancel_timer(pending_timer)
    resume_timer = cancel_timer(resume_timer)

    if focused then
        if paused_by_script then
            resume_timer = mp.add_timeout(opts.resume_delay, resume_if_needed)
        end
    else
        pending_timer = mp.add_timeout(opts.pause_delay, pause_if_needed)
    end
end

local function on_pause_change(_, paused)
    if internal_pause_change then
        return
    end
    if not paused then
        paused_by_script = false
    end
end

local function set_enabled(new_value, silent)
    if enabled == new_value then
        publish_state()
        return
    end
    enabled = new_value
    pending_timer = cancel_timer(pending_timer)
    resume_timer = cancel_timer(resume_timer)
    if not enabled and paused_by_script and mp.get_property_native("pause") then
        paused_by_script = false
        set_pause(false)
    end
    if not silent then
        local msg = enabled and "Auto-pause focus activé" or "Auto-pause focus désactivé"
        osd_message(msg, 1.0)
    end
    last_effective_focus = nil
    publish_state()
    update_focus_state()
end

local function toggle()
    set_enabled(not enabled, false)
end

local function set_from_message(state)
    local raw = tostring(state or ""):lower()
    if raw == "1" or raw == "on" or raw == "true" or raw == "yes" or raw == "enable" or raw == "enabled" then
        set_enabled(true, true)
        return
    end
    if raw == "0" or raw == "off" or raw == "false" or raw == "no" or raw == "disable" or raw == "disabled" then
        set_enabled(false, true)
        return
    end
end

mp.observe_property("focused", "bool", update_focus_state)
mp.observe_property("window-minimized", "bool", update_focus_state)
mp.observe_property("pause", "bool", on_pause_change)
mp.add_key_binding(nil, "focuspause-toggle", toggle)
mp.register_script_message("focuspause-toggle", toggle)
mp.register_script_message("focuspause-set", set_from_message)
publish_state()
