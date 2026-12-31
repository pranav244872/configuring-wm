-- System Settings is a real floating macOS-style window launched from Quickshell.
hl.window_rule({
    name        = "quickshell-system-settings",
    match       = { class = "^org\\.quickshell$", title = "^System Settings$" },
    float       = true,
    center      = true,
    size        = { 760, 560 },
    rounding    = 16,
    border_size = 0,
})

-- Quickshell imv image viewer & annotator launched over IPC.
hl.window_rule({
    name        = "quickshell-image-viewer",
    match       = { class = "^org\\.quickshell$", title = "^Image Viewer$" },
    float       = true,
    center      = true,
    size        = { 1020, 680 },
    rounding    = 16,
    border_size = 0,
})

-- Quickshell LocalSend (localgo) floating window.
hl.window_rule({
    name        = "quickshell-localsend",
    match       = { class = "^org\\.quickshell$", title = "^LocalSend$" },
    float       = true,
    center      = true,
    size        = { 740, 540 },
    rounding    = 16,
    border_size = 0,
})

-- Center floating file chooser dialogs (e.g. zenity via xdg-desktop-portal-gtk).
hl.window_rule({
    name   = "file-choosers-float",
    match  = { class = "^(xdg-desktop-portal-gtk|zenity|Zenity)$" },
    float  = true,
    center = true,
})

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

-- Allow low-latency tearing only for fullscreen games & gamescope.
hl.window_rule({
    name       = "gaming-tearing-steam",
    match      = { class = "^steam_app_.*$" },
    immediate  = true,
})
hl.window_rule({
    name       = "gaming-tearing-gamescope",
    match      = { class = "^gamescope$" },
    immediate  = true,
    fullscreen = true,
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

-- Native kawase blur for floating shell overlays; no_anim avoids double-animating QML springs.
hl.layer_rule({
    name         = "glass-session-menu",
    match        = { namespace = "quickshell:session-menu" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})
hl.layer_rule({
    name         = "glass-launcher",
    match        = { namespace = "quickshell:launcher" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})
hl.layer_rule({
    name         = "glass-osd",
    match        = { namespace = "quickshell:osd" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})
hl.layer_rule({
    name         = "glass-tray-menu",
    match        = { namespace = "quickshell:tray-menu" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})
hl.layer_rule({
    name         = "glass-controls-menu",
    match        = { namespace = "quickshell:controls-menu" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})
hl.layer_rule({
    name         = "island-noanim",
    match        = { namespace = "quickshell:island" },
    no_anim      = true,
})
hl.layer_rule({
    name         = "glass-wallpaper",
    match        = { namespace = "quickshell:wallpaper" },
    blur         = true,
    ignore_alpha = 0.5,
})
-- Desktop calendar widget sits on the bottom layer above the wallpaper.
-- hyprland.conf equivalent:
--   layerrule = blur, quickshell:calendar-widget
--   layerrule = ignorealpha 0.2, quickshell:calendar-widget
hl.layer_rule({
    name         = "glass-calendar-widget",
    match        = { namespace = "quickshell:calendar-widget" },
    blur         = true,
    ignore_alpha = 0.2,
})

-- Example: hide a window/layer from screen shares (handled by hypr-hide-share).
-- hl.window_rule({ name = "hide-app", match = { class = "KeePassXC" }, no_screen_share = true })
-- hl.layer_rule({ name = "hide-layer", match = { namespace = "overlay" }, no_screen_share = true })
