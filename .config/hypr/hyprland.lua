-- ~/.config/hypr/hyprland.lua
-- Minimal modular Hyprland config (Lua 5.5).
-- Order: colors first (used by decorations), then the rest.

colors = require("modules.colors")

-- True-hide no_screen_share plugin (replaces black boxes on monitor/region capture).
hl.plugin.load("/home/pranav/del/hypr-hide-share/hypr-hide-share.so")

require("modules.monitors")
require("modules.env")
require("modules.input")
require("modules.keybinds")
require("modules.decorations")
require("modules.layouts")
require("modules.misc")
require("modules.windowrules")
require("modules.autostart")
