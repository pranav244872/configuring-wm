hl.config({
    debug = { vfr = true },
    render = {
        -- Auto direct scanout bypasses compositor copy for fullscreen games on iGPU.
        direct_scanout = 2,
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
    },
})
