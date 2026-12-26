local options = {
    name = "apple-spi-trackpad",
    sensitivity = 0,
    scroll_factor = 0.3,
    scroll_method = "2fg",
    tap_to_click = true,
    tap_and_drag = true,
    tap_button_map = "lrm",
    natural_scroll = true,
    clickfinger_behavior = true,
    disable_while_typing = true,
}
local accelerated_scroll = false

local config = os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config"
local settings = io.open(config .. "/caelestia/trackpad.conf", "r")
if settings then
    for line in settings:lines() do
        local key, value = line:match("^([a-z_]+)=([%w%.%-]+)$")
        if key == "scroll_acceleration" then
            accelerated_scroll = value == "true"
        elseif type(options[key]) == "boolean" and (value == "true" or value == "false") then
            options[key] = value == "true"
        elseif key == "sensitivity" or key == "scroll_factor" then
            local number = tonumber(value)
            local low, high = -1, 1
            if key == "scroll_factor" then low, high = 0.1, 2 end
            if number and number >= low and number <= high then options[key] = number end
        end
    end
    settings:close()
end

if accelerated_scroll then
    -- libinput custom profiles use separate motion and scroll curves.
    -- Custom motion uses raw device units. Retain the touchpad's deceleration
    -- and scale it with the sensitivity control while using a scroll curve.
    local gain = 0.30 * 2 ^ options.sensitivity
    options.accel_profile = string.format("custom 1 0 %.4f %.4f %.4f", gain, 2 * gain, 3 * gain)
    options.scroll_points = "1 0 0.85 1.90 3.15 4.60 6.10 7.60"
end
hl.device(options)

-- Caelestia already binds horizontal three-finger swipes to workspace.
-- Keep its binding and the independent four/five-finger gestures.
hl.config({
    gestures = {
        workspace_swipe_distance = 320,
        workspace_swipe_cancel_ratio = 0.30,
        workspace_swipe_min_speed_to_force = 12,
        workspace_swipe_direction_lock = true,
        workspace_swipe_direction_lock_threshold = 20,
        workspace_swipe_forever = false,
    },
})
