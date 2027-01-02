# Arch Linux + Hyprland Rebuild Notes (v2)

Clean, chronological guidelines recorded during the 2026-12-25 reinstall. One
chapter per phase, kept concise (≤ 150 lines each).

> **Note:** Treat exact paths, versions, and device names here as **examples**,
> not rigid rules. Upstream updates move files and change flags, and local
> clones can live anywhere — verify against `--help`, `man`, or current docs
> before running commands verbatim.

## Machine

- **Laptop:** Lenovo IdeaPad 3 15IML05 (`81WB`), 64-bit UEFI, 1920×1080 eDP
- **CPU:** Intel Core i3-10110U (2C/4T, up to 4.1 GHz)
- **RAM:** 8 GB (7.5 GiB usable) + 3.7 GiB `zram` (`zstd`)
- **GPU:** Intel UHD Graphics (CometLake-U GT2, `i915`)
- **Wi-Fi / BT:** Intel Wireless-AC 9560 (`iwlwifi`, `ibt-19-0-1`)
- **Storage:** 931.5 GB 5400 RPM SATA HDD (`ST1000LM035-1RK172`, `ROTA=1`)

> **Main bottleneck:** the 5400 RPM spinning HDD. Almost every tuning choice
> avoids unnecessary disk writes/seeks and keeps hot data in RAM.

## Philosophy

- Minimal, fast, and direct — TTY launch, no display manager, no `uwsm`.
- Official repos first; AUR only via `paru` when genuinely needed.
- Build only what is asked; avoid maintaining forks when a tiny plugin works.
- Document only what is actually added — no "deferred", "planned", or future
  lists; add things when they are added.
- Document patterns and intent, not fragile hardcoded paths or pinned versions.
- Feel free to **temporarily clone** any upstream or reference repo (into a temp
  or scratch dir) to inspect code, verify APIs, or understand how something
  works — delete it once done.
- Verify real behavior before moving on.

## Chapters (in order)

1. [01-base-install.md](01-base-install.md) — bare Arch install, HDD/zram tuning, `systemd-boot`, TTY font
2. [02-git-and-github.md](02-git-and-github.md) — `git`, `gh` CLI device auth, global config
3. [03-hyprland-and-plugin.md](03-hyprland-and-plugin.md) — stock `hyprland`, `multilib`, `kitty`, `xdg-desktop-portal-hyprland`, audio/backlight essentials, and `hypr-hide-share`
4. [04-packages-and-paru.md](04-packages-and-paru.md) — `firefox`, `paru`, `paru.conf`, `paccache.timer`
5. [05-fonts.md](05-fonts.md) — role-based font guidelines, lookup habits, and known traps
6. [06-gtk.md](06-gtk.md) — GTK dark mode, UI font, `gsettings` + `settings.ini`
7. [07-shell.md](07-shell.md) — `fish` login shell and `zoxide` navigation
8. [08-neovim.md](08-neovim.md) — `neovim` (replacing `vim`), config deps, headless bootstrap
9. [09-matugen.md](09-matugen.md) — `matugen` accent-only colors for Quickshell, `kitty`, `fish`, and GTK
10. [10-image-viewer.md](10-image-viewer.md) — Quickshell `imv` image viewer & full-res Pillow annotator
11. [11-docker.md](11-docker.md) — `docker`, `docker-compose`, `docker-buildx`, log rotation, manual start
12. [12-quickshell-icons.md](12-quickshell-icons.md) — custom SVGs, `StatusIcons`/`PowerIcon` anti-aliasing, `MultiEffect` & Qt traps
13. [13-gaming-and-tuning.md](13-gaming-and-tuning.md) — lightweight gaming stack (`lutris`, `umu-launcher`, `gamemode`, `gamescope`, `intel-media-driver`, PPD), Bazzite/Nobara tuning & Hyprland scanout
14. [14-localsend.md](14-localsend.md) — `localgo-bin` + floating Quickshell `LocalSend` window (manual start, always ask, clipboard auto-copy, launcher entry)
15. [WireGuard VPN settings](15-vpn-wireguard.md)
