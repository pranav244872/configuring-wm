# 04 — Kitty, Firefox, `paru`, and `paccache`

Date: 2026-12-25

## Official Packages

```sh
sudo pacman -S --needed kitty firefox pacman-contrib
```

- Provides terminal, browser, and pacman cache utilities (installed 2026-12-25:
  `kitty`, `firefox`, `pacman-contrib`).

## Bootstrapping `paru` (AUR)

`paru` is not in the official repos, so build it once from the AUR
(`https://aur.archlinux.org/paru.git`).

### Note on `cargo` → `rust`

Arch merged the standalone `cargo` package into **`extra/rust`**, which ships
both `rustc` and `cargo` (check `pacman -Si rust` if packaging changes later):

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
  git clone --depth 1 https://aur.archlinux.org/paru.git <build-dir>/paru
  cd <build-dir>/paru && CARGO_BUILD_JOBS=3 makepkg --nodeps --noconfirm
  sudo pacman -U --noconfirm ./paru-*.pkg.tar.zst
  cd ~ && rm -rf <build-dir>/paru
  ```

### Cleanup After Build

- Remove `rust` after building (`sudo pacman -Rns rust`) unless you keep Rust
  around — frees ~`600 MiB` (`llvm`, `lld`, `compiler-rt`, etc.).
- Keep `fakeroot` and `debugedit` (marked explicit) because `paru` invokes
  `makepkg` for future AUR builds.
- Verify with `paru --version`.

## `paru` Configuration

Seed a user config (typically `$XDG_CONFIG_HOME/paru/paru.conf`) from
`/etc/paru.conf` and enable the options that keep the system clean (verify
names against `paru.conf(5)` or `paru --help` after updates):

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

`/etc/conf.d/pacman-contrib` (if used by the distro unit):

```sh
PACCACHE_ARGS="-rk1"
```

Systemd drop-in (via `sudo systemctl edit paccache.service` — survives package
upgrades regardless of where the unit lives; `paccache` only allows one
operation per call, so run two):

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
