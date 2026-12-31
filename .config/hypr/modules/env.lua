-- Cursors
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- XDG session (TTY launch, no display manager)
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Ripgrep global ignore rules
hl.env("RIPGREP_CONFIG_PATH", os.getenv("HOME") .. "/.config/ripgrep/config")

-- Qt6 theming via qt6ct (matugen palette in ~/.config/qt6ct/colors/matugen.conf)
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Larger Mesa shader cache prevents frequent recompilation stutters on HDD
hl.env("MESA_SHADER_CACHE_MAX_SIZE", "4G")
