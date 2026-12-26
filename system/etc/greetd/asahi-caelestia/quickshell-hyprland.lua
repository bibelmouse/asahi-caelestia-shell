local retina_scale = 2
local scale_file = io.open("/var/lib/asahi-caelestia-greeter/display/scale", "r")
if scale_file then
    local scale = scale_file:read(16)
    scale_file:close()
    local allowed = { ["1.6"] = 1.6, ["1.6666667"] = 5 / 3, ["2"] = 2 }
    retina_scale = allowed[scale and scale:match("^([%d%.]+)\n$")] or 2
end
hl.monitor({ output = "@PANEL@", mode = "preferred", position = "0x0", scale = retina_scale })
hl.monitor({ output = "@STRIP@", disabled = true })

hl.config({
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        disable_hyprland_guiutils_check = true,
        background_color = "rgb(000000)",
    },
})

local cursor_command = ""
local cursor_file = io.open("/var/lib/asahi-caelestia-greeter/display/cursor-theme", "r")
if cursor_file then
    local selection = cursor_file:read(48) or ""
    cursor_file:close()
    local style, colour, digits = selection:match("^Asahi%-Bibata%-(%a+)%-(%a+) (%d%d)\n$")
    local valid_styles = { Modern = true, Original = true }
    local valid_colours = { Classic = true, Ice = true, Amber = true }
    local size = tonumber(digits)
    if valid_styles[style] and valid_colours[colour] and size and size >= 16 and size <= 48 then
        local theme = "Asahi-Bibata-" .. style .. "-" .. colour
        local icons = "/etc/greetd/asahi-caelestia/cursor-themes"
        local arrow = io.open(icons .. "/" .. theme .. "/cursors/left_ptr", "rb")
        if arrow then
            arrow:close()
            hl.env("XCURSOR_PATH", icons .. ":/usr/share/icons")
            hl.env("XCURSOR_THEME", theme)
            hl.env("XCURSOR_SIZE", tostring(size))
            cursor_command = "/usr/bin/hyprctl setcursor " .. theme .. " " .. size .. " >/dev/null 2>&1; "
        end
    end
end

hl.on("hyprland.start", function()
    hl.exec_cmd(cursor_command .. "/usr/bin/env QT_QPA_PLATFORM=wayland QT_LOGGING_RULES=quickshell.service.greetd.debug=false /usr/bin/quickshell --no-duplicate -p /etc/greetd/asahi-caelestia/quickshell/shell.qml; /usr/bin/hyprctl dispatch 'hl.dsp.exit()'")
end)
