# Arch Linux + Hyprland Rice

Minimal Arch Linux + stock Hyprland (`0.57.x` Lua config) setup built around a macOS Tahoe-inspired Quickshell desktop shell, dynamic `matugen` accents, and fast bare-metal tooling.

## Stack

- **OS:** Arch Linux (TTY launch, no display manager, `zram` on 5400 RPM HDD)
- **WM:** Stock `hyprland` + [`hypr-hide-share`](https://github.com/pranav244872/hypr-hide-share) plugin (`no_screen_share` true-hide)
- **Desktop Shell:** `quickshell` (`.config/quickshell`)
  - Top bar, active app label, collapsible system tray, Control Center popover
  - Dynamic Island (workspaces, notification center, toasts, media/fullscreen hiding)
  - App launcher (`SUPER + F`), screenshot capture & markup (`Print`), wallpaper switcher (`SUPER + Shift + W`), OSDs, lock screen (`SUPER + L`), desktop calendar widget
  - Native System Settings window (Wi-Fi, WireGuard VPN, Bluetooth, Displays + Lock/Sleep timers, Sound + per-app mixer, Battery)
  - Floating LocalSend window (`localgo-bin` IPC/SSE, manual start, always ask, clipboard auto-copy)
  - Instant IPC image viewer & full-res Pillow annotator (`imv`, `.local/bin/imv`)
- **Theming:** `matugen` accent-only dark palette (`quickshell`, `kitty`, `fish`, `gtk-3.0`/`gtk-4.0`, `btop`, `neovim`, `opencode`, `fastfetch`)
- **Terminal & Shell:** `kitty` + `fish` + `zoxide` + `fastfetch` (`.config/fastfetch`)
- **Editor & AI:** `neovim` (`.config/nvim`), `opencode` (`.config/opencode`)
- **Media / Monitor:** `btop` (`.config/btop`), `mpv` (`.config/mpv`, bare + `uosc`), `docker` (manual `systemctl start docker`)
- **Gaming:** `lutris` + `umu-launcher` (no system `wine`), `gamemode`, `gamescope`, `intel-media-driver`, `power-profiles-daemon`, `ntsync`, `tcp_bbr`, and Hyprland direct scanout

## Showcase

### Desktop, Control Center & Calendar
![Desktop and Control Center](assets/showcase/01-desktop-controls.webp)

### Code, Terminal & `matugen` Accents (`neovim` + `fastfetch` + `btop`)
![Neovim, Fastfetch, and btop](assets/showcase/02-nvim-fastfetch-btop.webp)

### macOS Tahoe Liquid Glass — Settings, Launcher & Switcher
| System Settings (Displays & Lock/Sleep) | System Settings (Sound & Mic Meter) |
|---|---|
| ![Displays Settings](assets/showcase/03-settings-displays.webp) | ![Sound Settings](assets/showcase/04-settings-sound.webp) |

| Spotlight Launcher | Wallpaper Switcher |
|---|---|
| ![Spotlight Launcher](assets/showcase/05-launcher.webp) | ![Wallpaper Switcher](assets/showcase/06-wallpaper-switcher.webp) |

| Dynamic Island (Notification Hub) | Lock Screen |
|---|---|
| ![Dynamic Island](assets/showcase/07-dynamic-island.webp) | ![Lock Screen](assets/showcase/08-lockscreen.webp) |

## Rebuild Guide

See [docs/README.md](docs/README.md) for chronological step-by-step setup chapters (`01` through `15`).

[WireGuard VPN settings and installation](docs/15-vpn-wireguard.md)
