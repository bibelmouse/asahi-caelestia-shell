hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE DISPLAY")
    hl.exec_cmd("mpris-proxy")
    local runner = os.getenv("ASAHI_CAELESTIA_SHELL_RUNNER")
    if runner then
        local config = os.getenv("XDG_CONFIG_HOME")
        local entry = config and (config .. "/quickshell/caelestia/DesktopEntry.qml")
        local file = entry and io.open(entry, "r")
        if file then
            file:close()
            hl.exec_cmd("/usr/bin/env QT_QPA_PLATFORM=wayland /usr/bin/qs --no-duplicate -p '" .. entry:gsub("'", "'\\''") .. "'")
        end
        -- A previous compositor can leave the transient unit in the failed state.
        local stop = "/usr/bin/systemctl --user stop asahi-caelestia-shell.service 2>/dev/null || :"
        local reset = "/usr/bin/systemctl --user reset-failed asahi-caelestia-shell.service 2>/dev/null || :"
        local start = "/usr/bin/systemd-cat --identifier=asahi-caelestia-shell-start -- /usr/bin/bash '"
            .. runner:gsub("'", "'\\''") .. "'"
        hl.exec_cmd(stop .. "; " .. reset .. "; " .. start)
    end
end)

local fn = require("utils.functions")

-- Resizer listeners
local function apply_resizer_rules(win)
    local match_str = function(pattern, field, exact)
        return function(w)
            return w[field] and string.find(w[field], pattern, 1, exact)
        end
    end
    local match_title = function(pattern, exact) return match_str(pattern, "title", exact) end
    local match_class = function(pattern, exact) return match_str(pattern, "class", exact) end

    local match_tag = function(tag)
        return function(w)
            for _, t in ipairs(w.tags) do
                if t == tag or t == tag .. "*" then
                    return true
                end
            end
            return false
        end
    end

    local float_center = {
        hl.dsp.window.float({ action = "on", window = win }),
        hl.dsp.window.center({ window = win }),
    }
    local pip_actions = fn.move_actions(win) or {}

    -- Bitwarden
    fn.resizer(win, match_class("Bitwarden", true), 20, 54, float_center)                                                -- Native app
    fn.resizer(win, match_title("^Extension: %(Bitwarden Password Manager%) %- Bitwarden", false), 20, 54, float_center) -- Firefox
    fn.resizer(win, match_class("nngceckbapebfimnlniiiahkandclblb", true), 20, 54, float_center)                         -- Chromium

    -- Picture in picture
    fn.resizer(win, match_title("^Picture[- ]in[- ][Pp]icture$", false), 0, 0, pip_actions)

    -- Tags, because window rules are unreliable
    fn.resizer(win, match_tag("float_60_70"), 60, 70, float_center)
    fn.resizer(win, match_tag("float_70_80"), 70, 80, float_center)
    fn.resizer(win, match_tag("float_50_60"), 50, 60, float_center)
end

hl.on("window.class", apply_resizer_rules)
hl.on("window.title", apply_resizer_rules)
hl.on("window.open", apply_resizer_rules)


-- Tag shenanigans, there is no way to only detect when a window's tags change
local lastTags = {}

local function tag_key(tags)
    local copy = {}
    for _, tag in ipairs(tags) do
        copy[#copy + 1] = tag:gsub("%*$", "")
    end
    table.sort(copy)
    return table.concat(copy, "\0")
end

hl.on("window.update_rules", function(win)
    local id = win.stable_id
    local key = tag_key(win.tags)
    if lastTags[id] == key then
        return
    end
    lastTags[id] = key
    apply_resizer_rules(win)
end)

hl.on("window.close", function(win)
    lastTags[win.stable_id] = nil
end)
