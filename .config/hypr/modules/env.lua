-- Cursors
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- XDG session (TTY launch, no display manager)
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Ripgrep global ignore rules
hl.env("RIPGREP_CONFIG_PATH", os.getenv("HOME") .. "/.config/ripgrep/config")
