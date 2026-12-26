-- asahi desktop input v3
return {
    layouts = "us",
    overrides = {
    },
    aliases = function(bind)
        bind("SUPER + space", "Next keyboard layout", hl.dsp.exec_cmd("/usr/bin/hyprctl switchxkblayout all next"), { locked = true, description = "Next keyboard layout" })
    end
}
