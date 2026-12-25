-- Speed-first preset: blur OFF, shadows OFF, opaque windows.
hl.config({
    general = {
        gaps_in          = 6,
        gaps_out         = 12,
        border_size      = 2,
        resize_on_border = false,
        allow_tearing    = false,
        layout           = "dwindle",

        col = {
            active_border   = colors.primary,
            inactive_border = colors.surface_container_high,
        },
    },

    decoration = {
        rounding         = 0,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = { enabled = false },
        blur   = { enabled = false },
    },

    animations = { enabled = true },
})

hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })

-- Units: duration_ms = speed * 100 (lower = faster).
hl.animation({ leaf = "global",     enabled = true, speed = 2,   bezier = "default" })
hl.animation({ leaf = "windows",    enabled = true, speed = 2,   bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 1.8, bezier = "easeOutQuint", style = "popin 93%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.5, bezier = "easeOutQuint", style = "popin 93%" })
hl.animation({ leaf = "fadeIn",     enabled = true, speed = 1.5, bezier = "easeOutQuint" })
hl.animation({ leaf = "fadeOut",    enabled = true, speed = 1.5, bezier = "easeOutQuint" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.2, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layers",     enabled = true, speed = 2,   bezier = "easeOutQuint" })
hl.animation({ leaf = "border",     enabled = true, speed = 2,   bezier = "easeOutQuint" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 2,   bezier = "easeOutQuint" })
