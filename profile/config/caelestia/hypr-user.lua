hl.env("GTK_USE_PORTAL", "1")

-- greetd can start Hyprland without PATH. XWayland discovery needs it.
local path = os.getenv("PATH")
if not path or path == "" then
    hl.env("PATH", "/usr/local/sbin:/usr/local/bin:/usr/bin")
end

local retina_scale = 2
local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local scale_file = io.open("/var/lib/asahi-caelestia-greeter/display/scale", "r")
    or io.open(config .. "/caelestia/retina-scale", "r")
if scale_file then
    local scale = scale_file:read(16)
    scale_file:close()
    local allowed = { ["1.6"] = 1.6, ["1.6666667"] = 5 / 3, ["2"] = 2 }
    retina_scale = allowed[scale and scale:match("^([%d%.]+)\n$")] or 2
end
hl.monitor({ output = "@PANEL@", mode = "preferred", position = "auto", scale = retina_scale })
hl.monitor({ output = "@STRIP@", disabled = true })
hl.config({
    misc = {
        animate_mouse_windowdragging = false,
        animate_manual_resizes = false,
    },
    input = {
        touchpad = {
            tap_to_click = true,
            natural_scroll = true,
        },
    },
})

local trackpad = io.open(config .. "/caelestia/trackpad.lua", "r")
if trackpad then
    trackpad:close()
    dofile(config .. "/caelestia/trackpad.lua")
    hl.on("hyprland.start", function()
        hl.exec_cmd('/usr/bin/python "$XDG_CONFIG_HOME/caelestia/trackpad.py" --restore')
    end)
end

hl.workspace_rule({ workspace = "f[1]s[false]", gaps_out = 0, float_gaps = 0 })
hl.window_rule({
    match = { fullscreen_state_internal = 1 },
    border_size = 0,
    rounding = 0,
    no_shadow = true,
})

local windowOpacity = tostring(require("variables").windowOpacity) .. " override"
local expandedOpacity = table.concat({ windowOpacity, windowOpacity, windowOpacity }, " ")
local maximizedTransparent = hl.window_rule({
    name = "asahi-maximized-transparency",
    match = { fullscreen_state_internal = 1 },
    opacity = expandedOpacity,
})
hl.window_rule({
    name = "asahi-kitty-fullscreen-transparency",
    match = { class = "kitty", fullscreen_state_internal = 2 },
    opacity = expandedOpacity,
})
local maximizedOpaque = hl.window_rule({
    name = "asahi-maximized-opaque",
    match = { fullscreen_state_internal = 1 },
    opaque = true,
    force_rgbx = true,
})

function asahi_set_maximized_transparency(enabled)
    maximizedTransparent:set_enabled(enabled)
    maximizedOpaque:set_enabled(not enabled)
end

local transparency = io.open(config .. "/caelestia/maximized-transparency", "r")
asahi_set_maximized_transparency(not transparency or transparency:read("*l") ~= "off")
if transparency then
    transparency:close()
end

hl.bind("SUPER + SHIFT + Q", hl.dsp.exit())

local keyboard_backlight = "'" .. (config .. "/caelestia/keyboard-backlight.sh"):gsub("'", "'\\''") .. "'"
local backlight_options = { repeating = true, locked = true }
hl.bind("XF86KbdBrightnessUp", hl.dsp.exec_cmd(keyboard_backlight .. " up"), backlight_options)
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd(keyboard_backlight .. " down"), backlight_options)

if os.getenv("XDG_CONFIG_HOME") then
    local power = io.open(config .. "/caelestia/panel-power.sh", "r")
    if power then
        power:close()
        local event = "/usr/bin/qs -c caelestia ipc call asahiPower "
        hl.bind("XF86PowerOff", hl.dsp.exec_cmd(event .. "key"), { locked = true, release = true })
        hl.bind("switch:on:Apple SMC power/lid events", hl.dsp.exec_cmd(event .. "lid true"), { locked = true })
        hl.bind("switch:off:Apple SMC power/lid events", hl.dsp.exec_cmd(event .. "lid false"), { locked = true })
    end
end

local minimized = "asahi-minimized"
local minimized_workspace = "special:" .. minimized
hl.bind("SUPER + ALT + M", hl.dsp.workspace.toggle_special(minimized))
hl.bind("SUPER + ALT + SHIFT + M", function()
    local window = hl.get_active_window()
    local workspace = hl.get_active_workspace()
    if window and window.workspace and window.workspace.name == minimized_workspace
        and workspace and workspace.id > 0 then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = workspace.id, follow = false }))
    elseif window and window.workspace and window.workspace.id > 0 then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = minimized_workspace, follow = false }))
    end
end)

local input = io.open(config .. "/caelestia/desktop-input.lua", "r")
if input then
    input:close()
    if not asahi_update_shortcuts then
        dofile(config .. "/caelestia/desktop-input.lua")
    end
end

local localePath = config .. "/caelestia/desktop-locale.lua"
local localeFile = io.open(localePath, "r")
if localeFile then
    localeFile:close()
    dofile(localePath)
end
