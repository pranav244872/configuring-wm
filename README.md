# Arch Linux + Hyprland Rice

Minimal Arch Linux + stock Hyprland (`0.57.x` Lua config) setup built around a macOS Tahoe-inspired Quickshell desktop shell, dynamic `matugen` accents, and fast bare-metal tooling.

## Stack

- **OS:** Arch Linux (TTY launch, no display manager, `zram` on 5400 RPM HDD)
- **WM:** Stock `hyprland` + [`hypr-hide-share`](https://github.com/pranav244872/hypr-hide-share) plugin (`no_screen_share` true-hide)
- **Desktop Shell:** `quickshell` (`.config/quickshell`)
  - Top bar, active app label, collapsible system tray, Control Center popover
  - Dynamic Island (workspaces, notification center, toasts, media/fullscreen hiding)
  - App launcher (`SUPER + F`), screenshot capture & markup (`Print`), wallpaper switcher (`SUPER + Shift + W`), OSDs, lock screen (`SUPER + L`), desktop calendar widget
  - Native System Settings window (Wi-Fi, Bluetooth, Displays + Lock/Sleep timers, Sound + per-app mixer, Battery)
  - Instant IPC image viewer & full-res Pillow annotator (`imv`, `.local/bin/imv`)
- **Theming:** `matugen` accent-only dark palette (`quickshell`, `kitty`, `fish`, `gtk-3.0`/`gtk-4.0`, `btop`, `neovim`, `opencode`, `fastfetch`)
- **Terminal & Shell:** `kitty` + `fish` + `zoxide` + `fastfetch` (`.config/fastfetch`)
- **Editor & AI:** `neovim` (`.config/nvim`), `opencode` (`.config/opencode`)
- **Media / Monitor:** `btop` (`.config/btop`), `mpv` (`.config/mpv`, bare + `uosc`), `docker` (manual `systemctl start docker`)

## Rebuild Guide

See [docs/README.md](docs/README.md) for chronological step-by-step setup chapters (`01` through `11`).
