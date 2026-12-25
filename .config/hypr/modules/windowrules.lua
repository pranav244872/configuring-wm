-- Ignore maximize requests from apps.
hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

-- Inhibit idle/sleep while fullscreen.
hl.window_rule({
    name         = "idle-inhibit-fullscreen",
    match        = { class = ".*" },
    idle_inhibit = "fullscreen",
})

-- Fix XWayland drag focus issues.
hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

-- Example: hide a window/layer from screen shares (handled by hypr-hide-share).
-- hl.window_rule({ name = "hide-app", match = { class = "KeePassXC" }, no_screen_share = true })
-- hl.layer_rule({ name = "hide-layer", match = { namespace = "overlay" }, no_screen_share = true })
