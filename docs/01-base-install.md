# 01 — Minimal Base Install & HDD Tuning

Date: 2026-12-25 · Hostname: `arch` · User: `pranav` · TZ: `Asia/Kolkata`

## Partitions (`/dev/sda`, GPT)

| Part | Size | FS | Mount | Options |
|---|---|---|---|---|
| `sda1` | `1G` | `vfat` (`EFI`) | `/boot` | `fmask=0077,dmask=0077` |
| `sda2` | `930.5G` | `ext4` (`ARCH`, `-m 1`) | `/` | `rw,noatime,commit=60` |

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

Installed from the live host (`bootctl --esp-path=/mnt/boot install`) so the
UEFI NVRAM entry `Linux Boot Manager` is registered first in `BootOrder`.

`/boot/loader/loader.conf`:

```text
default arch.conf
timeout 1
console-mode max
editor no
```

`/boot/loader/entries/arch.conf`:

```text
title   Arch Linux
linux   /vmlinuz-linux
initrd  /initramfs-linux.img
options root=UUID=<sda2-uuid> rw rootfstype=ext4 quiet loglevel=3 nowatchdog
```

- `mkinitcpio` embeds `intel-ucode` via the `microcode` hook and uses `zstd`.
- `MODULES=(i915)` enables early KMS.

## HDD & RAM Optimizations

- **Zram** (`/etc/systemd/zram-generator.conf`): `zram-size = ram / 2`,
  `compression-algorithm = zstd`, `swap-priority = 100` (3.7 GiB active).
- **Sysctl** (`/etc/sysctl.d/99-hdd-perf.conf`):
  ```ini
  vm.swappiness = 180
  vm.watermark_boost_factor = 0
  vm.watermark_scale_factor = 125
  vm.page-cluster = 0
  vm.vfs_cache_pressure = 50
  kernel.nmi_watchdog = 0
  ```
- **I/O scheduler** (`/etc/udev/rules.d/60-ioschedulers.rules`): `bfq` for
  rotational `sd[a-z]` disks.
- **Journal cap** (`/etc/systemd/journald.conf.d/00-journal-size.conf`):
  `SystemMaxUse=100M`, `RuntimeMaxUse=50M`.
- **Shutdown timeout** (`/etc/systemd/system.conf.d/10-timeout.conf`):
  `DefaultTimeoutStopSec=15s`.
- **Pacman** (`/etc/pacman.conf`): `Color`, `ParallelDownloads = 5`.

## Services & First-Boot Tweaks

- Enabled: `NetworkManager`, `sshd`, `thermald`, `systemd-timesyncd`.
- Disabled: `NetworkManager-wait-online` (prevents offline boot stalls).
- Locale: `en_US.UTF-8`, user `pranav` in `wheel` (`/etc/sudoers.d/10-wheel`).
- Installed `terminus-font` and set `/etc/vconsole.conf` to `KEYMAP=us` and
  `FONT=ter-v24b` for readable text on the 15.6" 1080p panel.

## Verified on First Boot

- Kernel `7.3.10-arch1-1`: `1.08s` kernel + `2.59s` initrd + `24.55s` userspace.
- `sda` scheduler `[bfq]`, `/dev/zram0` `3.7G` (`zstd`), ~`678 MiB` RAM used.
