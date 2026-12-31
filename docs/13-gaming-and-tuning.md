# 13 — Lightweight Gaming & Tuning (Bazzite / Nobara Inspired)

Date: 2026-12-31 · Tested on Intel Core i3-10110U (`2C/4T`), Intel UHD (`i915`), 7.5 GiB RAM + `zram`, 5400 RPM HDD

## Packages (No Bloat)

Official repos only (`[multilib]`, `mesa`, `lib32-mesa`, `vulkan-intel`,
`lib32-vulkan-intel`, `steam`, `steam-devices`, and `thermald` from earlier
chapters):

```sh
sudo pacman -S --needed lutris umu-launcher intel-media-driver \
  gamemode lib32-gamemode power-profiles-daemon gamescope \
  lib32-gnutls innoextract
```

- **`lutris` + `umu-launcher`**: Lightweight game manager that downloads and
  manages Proton / GE-Proton runners per-game without installing the ~600 MiB
  system `wine-staging` package. (`umu-launcher` is the ~1.2 MiB Proton/Steam
  Runtime wrapper modern Lutris uses natively.)
- **`intel-media-driver`**: Enables `iHD` VA-API hardware video decode/encode
  on CometLake-U GT2 (`i915`) to keep cutscenes and video off the 2 CPU cores.
- **`gamemode` + `lib32-gamemode`**: D-Bus-activated on demand (zero idle
  daemon). Switches CPU governor to `performance`, raises `ioprio`, and applies
  `renice` while a game runs.
- **`power-profiles-daemon`**: Powers the `powerprofilesctl` backend used by
  Quickshell System Settings → Battery (`Low Power` / `Balanced` / `Performance`).
- **`gamescope`**: Optional micro-compositor for upscaling lower internal
  resolutions (e.g., 720p → 1080p) cleanly on Intel UHD Graphics.
- **`lib32-gnutls` + `innoextract`**: 32-bit TLS and offline installer support
  for Lutris.

**Intentionally skipped:** `mangohud` / `lib32-mangohud` (no overlay needed),
`wine-staging` (Lutris + `umu-launcher` manage Proton/Wine), `scx-scheds`
(~155 MiB, stock kernel `EEVDF` + `gamemode` suffices on 2C/4T), `dmemcg-booster`
(discrete-VRAM target, pulls `cargo`/`rust` from AUR), and `tuned`.

## Kernel Modules & Udev Rules

Adopted from Bazzite and Nobara so Proton/Wine uses kernel-level `ntsync`
instead of heavier userspace sync, and `tcp_bbr` loads before `systemd-sysctl`:

`/etc/modules-load.d/gaming.conf`:

```ini
ntsync
tcp_bbr
```

`/etc/udev/rules.d/99-ntsync.rules`:

```udev
KERNEL=="ntsync", MODE="0644"
```

`/etc/udev/rules.d/40-hpet-permissions.rules`:

```udev
KERNEL=="rtc0", GROUP="audio"
KERNEL=="hpet", GROUP="audio"
```

*(Note: on Arch, `50-udev-default.rules` runs after `40-`, so `/dev/hpet` gets
`root:audio` while `/dev/rtc0` stays `root:clock`.)*

Load immediately and reload udev:

```sh
sudo modprobe ntsync tcp_bbr
sudo udevadm control --reload
sudo udevadm trigger --name-match=ntsync --name-match=rtc0 --name-match=hpet
```

## Sysctl Tuning

`/etc/sysctl.d/99-gaming-perf.conf` (complements `99-hdd-perf.conf` with no
overlapping keys):

```ini
kernel.split_lock_mitigate = 0
vm.max_map_count = 2147483642
vm.dirty_bytes = 268435456
vm.dirty_background_bytes = 134217728
net.ipv4.tcp_congestion_control = bbr
net.ipv4.tcp_mtu_probing = 1
fs.inotify.max_user_instances = 8192
fs.inotify.max_user_watches = 524288
```

- `split_lock_mitigate = 0`: avoids throttling game threads on split-lock atomics.
- `vm.max_map_count = 2147483642`: prevents memory-mapping crashes in Proton games.
- `vm.dirty_bytes = 256M` / `dirty_background_bytes = 128M`: bounds writeback
  spikes on the 5400 RPM HDD.
- `tcp_congestion_control = bbr` + `tcp_mtu_probing = 1`: steadier downloads
  and online connections.
- `inotify` limits: avoids watcher exhaustion across Steam/Lutris prefixes.

Apply with `sudo sysctl --system`.

## Memory Limit, PipeWire & WirePlumber

`/etc/security/limits.d/99-memlock.conf`:

```ini
* hard memlock 2147484
* soft memlock 2147484
```

`/etc/pipewire/pipewire-pulse.conf.d/wine_gaming.conf` (prevents crackling under
heavy CPU load):

```text
pulse.rules = [
    {
        matches = [ { application.process.binary = "wine64-preloader" } ]
        actions = {
            update-props = {
                pulse.min.quantum = 1024/48000
            }
        }
    }
]
```

`/etc/wireplumber/wireplumber.conf.d/51-disable-suspension.conf` (keeps HDMI
sinks awake without waking onboard laptop speakers):

```text
monitor.alsa.rules = [
  {
    matches = [
      {
        node.name = "~alsa_output\\..*([Hh][Dd][Mm][Ii]).*"
      }
    ]
    actions = {
      update-props = {
        session.suspend-timeout-seconds = 0
      }
    }
  }
]
```

Restart user audio services:
`systemctl --user restart pipewire-pulse.service wireplumber.service`.

## GameMode & Power Profiles

`/etc/gamemode.ini`:

```ini
[general]
renice=10
ioprio=0
inhibit_screensaver=0
desiredgov=performance
```

```sh
sudo usermod -aG gamemode "$USER"
sudo systemctl enable --now power-profiles-daemon.service
```

*(Re-login once so PAM picks up `99-memlock.conf` and the `gamemode` group's
`nice -10` limit from `10-gamemode.conf`.)*

## Hyprland Gaming Config

- `.config/hypr/modules/misc.lua`: `render = { direct_scanout = 2 }` (`auto`)
  to bypass compositor copies for fullscreen games.
- `.config/hypr/modules/decorations.lua`: `allow_tearing = true` (paired with
  per-window rules so desktop stays tear-free).
- `.config/hypr/modules/windowrules.lua`: `immediate = true` for
  `^steam_app_.*$` and `^gamescope$` (`fullscreen = true`).
- `.config/hypr/modules/env.lua`: `MESA_SHADER_CACHE_MAX_SIZE = "4G"` to avoid
  early shader eviction and recompilation stutters on HDD.

## Verification

- `/dev/ntsync` present (`0644`), `/dev/hpet` owned by `root:audio`, `ntsync`
  and `tcp_bbr` modules loaded.
- `sysctl` reports all 8 values above active.
- `power-profiles-daemon.service` is `enabled` and `active`; `powerprofilesctl list`
  shows `performance`, `balanced`, and `power-saver`.
- `gamemoded -t`: basic, dual-client, reaper, supervisor, CPU governor, and
  `ioprio` tests pass (`renice` activates after next login picks up the
  `gamemode` group).
- `hyprctl reload` → `ok`; `render:direct_scanout = 2`, `general:allow_tearing = true`.
