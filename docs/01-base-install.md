# 01 — Minimal Base Install & HDD Tuning

Date: 2026-12-25 · Hostname: `arch` · User: `pranav` · TZ: `Asia/Kolkata`

## Partitions (example GPT layout)

Adjust `<disk>` and partition numbers to match the target machine (`lsblk`).

| Role | Example Size | FS | Mount | Options |
|---|---|---|---|---|
| ESP | `1G` | `vfat` (`EFI`) | `/boot` | `fmask=0077,dmask=0077` |
| Root | remaining | `ext4` (`ARCH`, `-m 1`) | `/` | `rw,noatime,commit=60` |

- `ext4` beats Btrfs on a spinning 5400 RPM HDD (lower random-I/O overhead).
- `-m 1` reduces root reserved space from 5% (~46 GB) to 1% (~9 GB).
- No disk swap partition — avoids HDD thrashing.

## Base Packages

Installed via `pacstrap -K /mnt`:

```text
base linux linux-firmware-intel intel-ucode e2fsprogs dosfstools
networkmanager openssh sudo vim zram-generator thermald
```

- `linux-firmware-intel` covers `i915`, `iwlwifi` AC 9560, and `ibt` BT
  without pulling hundreds of MB of unused AMD/NVIDIA/Broadcom/Realtek blobs.

## Bootloader (`systemd-boot`)

Installed from the live host (`bootctl --esp-path=<mnt>/boot install`) so the
UEFI NVRAM entry `Linux Boot Manager` is registered first in `BootOrder`.

`loader.conf` (typically under `/boot/loader/`):

```text
default arch.conf
timeout 1
console-mode max
editor no
```

`entries/arch.conf`:

```text
title   Arch Linux
linux   /vmlinuz-linux
initrd  /initramfs-linux.img
options root=UUID=<root-uuid> rw rootfstype=ext4 quiet loglevel=3 nowatchdog
```

- `mkinitcpio` embeds `intel-ucode` via the `microcode` hook and uses `zstd`.
- `MODULES=(i915)` enables early KMS.

## HDD & RAM Optimizations

- **Zram** (drop-in under `/etc/systemd/zram-generator.conf` or `.d/`):
  `zram-size = ram / 2`, `compression-algorithm = zstd`, `swap-priority = 100`.
- **Sysctl** (drop-in under `/etc/sysctl.d/`, e.g. `99-hdd-perf.conf`):
  ```ini
  vm.swappiness = 180
  vm.watermark_boost_factor = 0
  vm.watermark_scale_factor = 125
  vm.page-cluster = 0
  vm.vfs_cache_pressure = 50
  kernel.nmi_watchdog = 0
  ```
- **I/O scheduler** (udev rule under `/etc/udev/rules.d/`): set `bfq` for
  rotational `sd[a-z]` disks.
- **Journal cap** (drop-in under `/etc/systemd/journald.conf.d/`):
  `SystemMaxUse=100M`, `RuntimeMaxUse=50M`.
- **Shutdown timeout** (drop-in under `/etc/systemd/system.conf.d/`):
  `DefaultTimeoutStopSec=15s`.
- **Pacman** (`/etc/pacman.conf`): enable `Color` and `ParallelDownloads = 5`.

## Services & First-Boot Tweaks

- Enabled: `NetworkManager`, `sshd`, `thermald`, `systemd-timesyncd`.
- Disabled: `NetworkManager-wait-online` (prevents offline boot stalls).
- Locale: `en_US.UTF-8`, user in `wheel` (via a sudoers drop-in, e.g. `visudo`).
- Console font (`terminus-font`) configured in `/etc/vconsole.conf` (e.g.
  `KEYMAP=us`, `FONT=ter-v24b`) for readable TTY text on 1080p laptop panels.

## First-Boot Sanity Checks

- Confirm `systemd-analyze time` stays fast (example run: ~`1.1s` kernel,
  ~`2.6s` initrd, ~`24.5s` userspace on kernel `7.3.x`).
- Confirm HDD scheduler shows `[bfq]`, `zram` swap is active (`zstd`), and idle
  RAM stays low (~`678 MiB` observed).
