# 04 — Kitty, Firefox, `paru`, and `paccache`

Date: 2026-12-25

## Official Packages

```sh
sudo pacman -S --needed kitty firefox pacman-contrib
```

- Installed: `kitty 0.51.1`, `firefox 162.0.2`, `pacman-contrib 1.13.1`.

## Bootstrapping `paru` (AUR)

`paru` (`2.2.1-1`) is not in the official repos, so it is built once from the
AUR (`https://aur.archlinux.org/paru.git`).

### Note on `cargo` → `rust`

Arch merged the standalone `cargo` package into **`extra/rust`**, which ships
both `rustc` and `cargo` and declares:

```text
Provides        : cargo  rustfmt
Conflicts With  : cargo  rust-docs<1:1.56.1-3  rustfmt
Replaces        : cargo  cargo-tree  rust-docs<1:1.56.1-3  rustfmt
```

`paru`'s `PKGBUILD` still says `makedepends=('cargo')`, which is fine:
- **Interactive terminal:** `makepkg -si` resolves `cargo` → `extra/rust`
  automatically (or prompts between `rust` and `rustup`).
- **Non-interactive (no TTY for `sudo`):** pre-install deps first and pass
  `--nodeps`:
  ```sh
  sudo pacman -S --needed --asdeps rust fakeroot debugedit
  git clone --depth 1 https://aur.archlinux.org/paru.git ~/del/paru
  cd ~/del/paru && CARGO_BUILD_JOBS=3 makepkg --nodeps --noconfirm
  sudo pacman -U --noconfirm ./paru-*.pkg.tar.zst
  cd ~ && rm -rf ~/del/paru
  ```

### Cleanup After Build

- Removed `rust` (+ `llvm`, `lld`, `compiler-rt`, `libgit2`, etc.) — **596.83
  MiB freed**.
- Kept `fakeroot` and `debugedit` (marked explicit) because `paru` invokes
  `makepkg` for future AUR builds.
- Verified: `paru v2.2.1 - libalpm v16.0.1`.

## `paru` Configuration (`~/.config/paru/paru.conf`)

Seeded from `/etc/paru.conf` with 8 options enabled:

| Option | Effect |
|---|---|
| `CleanAfter` | Delete AUR sources/build dir after install |
| `RemoveMake` | Drop build-only `makedepends` after install |
| `UseAsk` | Resolve conflicts via pacman's ask flag (unattended) |
| `CombinedUpgrade` | Refresh and upgrade repo + AUR in one transaction |
| `SudoLoop` | Keep `sudo` alive during long upgrades |
| `UpgradeMenu` | Interactive menu to skip packages on upgrade |
| `NewsOnUpgrade` | Show Arch news before upgrading |
| `BottomUp` | Display search results bottom-up |

Defaults also active: `PgpFetch`, `Devel`, `Provides`. Left off:
`KeepRepoCache`, `Chroot`, `Sign`, `AurOnly`.

## Why `pacman-contrib` & `paccache.timer`

`pacman` keeps every downloaded `.pkg.tar.zst` in `/var/cache/pacman/pkg/`
forever. `pacman-contrib` provides `paccache` and a weekly calendar timer
(`Persistent=yes`, zero boot cost — ~21 ms scan).

`/etc/conf.d/pacman-contrib`:

```sh
PACCACHE_ARGS="-rk1"
```

`/etc/systemd/system/paccache.service.d/paccache.conf` (drop-in survives
upgrades; `paccache` only allows one operation per call, so we run two):

```ini
[Service]
ExecStart=
ExecStart=/usr/bin/paccache -rk1
ExecStart=/usr/bin/paccache -ruk0
```

- `-rk1`: keep only the **1 latest** version of installed packages (rollback safety).
- `-ruk0`: delete **all** cached versions of uninstalled packages.

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now paccache.timer
```

Verified: `systemctl start paccache.service` → `Result=success` (both exited `0`),
`pacman -Qdt` → `No orphans`.
