-- macOS-inspired window chrome & motion: 12px rounded corners, hairline glass
-- rim borders, soft elevation shadow, scoped kawase blur, and smooth slides.
hl.config({
    general = {
        gaps_in          = 5,
        gaps_out         = 10,
        border_size      = 1,
        resize_on_border = true,
        allow_tearing    = false,
        layout           = "dwindle",

        col = {
            active_border   = "0x38ffffff",
            inactive_border = "0x18ffffff",
        },
    },

    decoration = {
        rounding         = 12,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled        = true,
            range          = 28,
            render_power   = 3,
            color          = "rgba(00000060)",
            color_inactive = "rgba(00000032)",
            offset         = { 0, 4 },
        },

        blur = {
            enabled           = true,
            variant           = "kawase",
            size              = 8,
            passes            = 3,
            new_optimizations = true,
            xray              = false,
            noise             = 0.006,
            contrast          = 1.0,
            brightness        = 0.90,
            vibrancy          = 0.35,
            vibrancy_darkness = 0.25,
            popups            = true,
            popups_ignorealpha = 0.5,
        },
    },

    animations = { enabled = true },
})

hl.curve("macDecel",        { type = "bezier", points = { {0.16, 1.0}, {0.30, 1.0}  } })
hl.curve("emphasizedDecel", { type = "bezier", points = { {0.05, 0.7}, {0.10, 1.0}  } })
hl.curve("emphasizedAccel", { type = "bezier", points = { {0.30, 0.0}, {0.80, 0.15} } })

-- Units: duration_ms = speed * 100 (lower = faster).
hl.animation({ leaf = "global",              enabled = true, speed = 2.2, bezier = "macDecel" })
hl.animation({ leaf = "windows",             enabled = true, speed = 2.4, bezier = "macDecel" })
hl.animation({ leaf = "windowsIn",           enabled = true, speed = 2.4, bezier = "macDecel", style = "popin 88%" })
hl.animation({ leaf = "windowsOut",          enabled = true, speed = 2.0, bezier = "macDecel", style = "popin 88%" })
hl.animation({ leaf = "windowsMove",         enabled = true, speed = 2.8, bezier = "macDecel" })
hl.animation({ leaf = "fadeIn",              enabled = true, speed = 2.0, bezier = "macDecel" })
hl.animation({ leaf = "fadeOut",             enabled = true, speed = 1.8, bezier = "macDecel" })
hl.animation({ leaf = "fadeSwitch",          enabled = true, speed = 2.0, bezier = "macDecel" })
hl.animation({ leaf = "workspaces",          enabled = true, speed = 3.2, bezier = "emphasizedDecel", style = "slide" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 2.6, bezier = "emphasizedDecel", style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 1.8, bezier = "emphasizedAccel", style = "slidevert" })
hl.animation({ leaf = "layers",              enabled = true, speed = 1.8, bezier = "macDecel" })
hl.animation({ leaf = "border",              enabled = true, speed = 2.4, bezier = "macDecel" })
hl.animation({ leaf = "zoomFactor",          enabled = true, speed = 2.0, bezier = "macDecel" })
