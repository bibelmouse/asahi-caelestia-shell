local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local bits = { SHIFT = 1, CTRL = 4, ALT = 8, SUPER = 64 }
local right = { SHIFT_R = 1, CONTROL_R = 4, ALT_R = 8, SUPER_R = 64 }
local builtin = {}
local additional = {}
local layers = { overrides = {} }
local registered_layouts
local native_bind = hl.bind

local function identity(chord)
    local parts = {}
    local mask = 0
    for part in chord:gmatch("[^+]+") do
        parts[#parts + 1] = part:match("^%s*(.-)%s*$")
    end
    local key = table.remove(parts) or ""
    for _, name in ipairs(parts) do
        local bit = bits[name:upper()] or right[name:upper()]
        if not bit then return nil end
        mask = mask | bit
    end
    return (mask | (right[key:upper()] or 0)) .. ":" .. key:lower()
end

local function bind(chord, callback, options)
    if right[chord:upper()] then
        local flags = {}
        for key, value in pairs(options or {}) do flags[key] = value end
        flags.release = true
        flags.repeating = nil
        options = flags
    end
    return native_bind(chord, callback, options)
end

local function settings(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local source = file:read("*a")
    file:close()
    local load_config = assert(load(source, "@" .. path))
    if source:find("-- asahi desktop input v3", 1, true) then
        return load_config(), nil
    end
    local overrides = source:find("-- asahi desktop input v2", 1, true) and load_config("overrides") or {}
    return { overrides = overrides }, load_config
end

local function apply_layout(layouts)
    if layouts and layouts ~= registered_layouts then
        hl.config({ input = { kb_layout = layouts } })
        registered_layouts = layouts
    end
end

local function add(chord, action, callback, options)
    local target = action == "Next keyboard layout" and (layers.overrides[identity(chord)] or chord) or chord
    additional[chord] = { target = target, action = action }
    bind(target, callback, options)
end

function asahi_update_shortcuts(path)
    local next_settings = assert(settings(path))
    local next_aliases = {}
    next_settings.aliases(function(chord, action, callback, options)
        local target = action == "Next keyboard layout" and (next_settings.overrides[identity(chord)] or chord) or chord
        next_aliases[chord] = { target = target, action = action, callback = callback, options = options }
    end)
    local function unchanged(old, new)
        return old and new and old.target == new.target and old.action == new.action
    end

    for id, entries in pairs(builtin) do
        local old, new = layers.overrides[id], next_settings.overrides[id]
        if old ~= new then
            hl.unbind(old or entries[1].chord)
        end
    end
    for chord, old in pairs(additional) do
        if not unchanged(old, next_aliases[chord]) then
            hl.unbind(old.target)
        end
    end
    for id, entries in pairs(builtin) do
        local old, new = layers.overrides[id], next_settings.overrides[id]
        if old ~= new then
            for _, entry in ipairs(entries) do
                bind(new or entry.chord, entry.callback, entry.options)
            end
        end
    end
    for chord, entry in pairs(next_aliases) do
        if not unchanged(additional[chord], entry) then
            bind(entry.target, entry.callback, entry.options)
        end
    end
    additional = next_aliases
    layers = next_settings
end

return function(register)
    local defaults, legacy = settings(config .. "/caelestia/desktop-input.lua")
    layers = defaults or layers
    local define_submap = hl.define_submap
    hl.bind = function(chord, callback, options)
        local id = identity(chord)
        if id then
            if not builtin[id] then builtin[id] = {} end
            table.insert(builtin[id], { chord = chord, callback = callback, options = options })
            chord = layers.overrides[id] or chord
        end
        return bind(chord, callback, options)
    end
    hl.define_submap = function(name, callback, ...)
        local remap = hl.bind
        hl.bind = native_bind
        local ok, result = pcall(define_submap, name, callback, ...)
        hl.bind = remap
        if not ok then error(result) end
        return result
    end
    local ok, err = pcall(register)
    hl.bind = native_bind
    hl.define_submap = define_submap
    if not ok then error(err) end

    if legacy then
        local function legacy_bind(chord, callback, options)
            local action = options and options.description or ""
            return add(chord, action, callback, options)
        end
        hl.bind = legacy_bind
        asahi_bind_alias = legacy_bind
        local loaded, issue = pcall(legacy)
        hl.bind = native_bind
        asahi_bind_alias = nil
        if not loaded then error(issue) end
    elseif defaults then
        apply_layout(layers.layouts)
        layers.aliases(add)
    end
end
