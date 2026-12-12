# Proton VPN (GUI) and the Keyring

How the Proton VPN desktop client is installed on Arch here, and the secret-service
setup its login depends on. Read before touching `protonvpn-app`, the keyring
daemon, or `/etc/pam.d/login`.

Back to [notes index](README.md) - [docs index](../README.md)

## Why Proton (context, 2026-12-12)

Cloudflare's Indian PoPs (BOM/DEL/BLR/…) went under maintenance around 6–10 Dec
2026 and Airtel began delivering Cloudflare proxy ranges (`104.21.0.0/16`,
`172.67.0.0/16`) to Paris/Marseille (`CDG`/`MRS` in `cf-ray`): ~130 ms instead of
~12 ms, plus 30–60 s stalls on every Cloudflare-fronted site. Airtel also
DNS-poisons some domains (miruro.to) and JioFiber/Airtel IPv6 to Cloudflare stalls
on large packets (path-MTU blackhole). A VPN tunnel sidesteps all three layers.
See the timing evidence in the session log of 2026-12-12.

## Install (AUR, paru)

Proton has no Arch package of its own. What works:

```bash
paru -S proton-vpn-gtk-app-dbus-patch   # 4.21.0-1, provides proton-vpn-gtk-app
```

- The plain `proton-vpn-gtk-app` AUR package is **gone** (deleted); the
  `-dbus-patch` fork (same upstream v4.21.0 + tray fix) replaces it.
- Everything else is in the official repos now: `proton-vpn-daemon`,
  `python-proton-vpn-api-core`, `python-proton-core`, `python-proton-keyring-linux`,
  `networkmanager-openvpn`, `wireguard-tools`, …
- Total footprint is **not small**: ~80 packages, 116 MiB download / ~650 MiB
  installed (llvm/bcc/numpy come along via the daemon's feature deps).
- paru needs a TTY for sudo. Non-TTY workaround that worked: a temporary PATH
  shim `sudo` → `sudo -A` with `SUDO_ASKPASS` pointing at a script printing the
  password (delete both afterwards — never leave an askpass script containing
  the password on disk).
- GUI binary: `protonvpn-app`. It uses NetworkManager (OpenVPN/WireGuard
  plugins) and the `proton-vpn-daemon` D-Bus service.

## Keyring: gnome-keyring, socket-activated

The client stores its session via `python-proton-keyring-linux`, which needs an
`org.freedesktop.secrets` provider. On Hyprland there is no built-in one.

- **chipass was tried and removed**: despite the name it is a 43.89 MiB
  KeePassXC-derived tray GUI app with no D-Bus activation file — the opposite of
  lightweight for this job. paru picks it as provider #1 alphabetically; don't
  accept that default blindly.
- **gnome-keyring kept as the sole provider**: 3.31 MiB installed,
  `gnome-keyring-daemon.socket` is enabled (preset), so the daemon is
  D-Bus/socket-activated — zero idle cost, ~12 MiB RSS when running.
- `libsecret` (already present) is the client library apps use to reach it.
- Alternatives if ever revisited: `oo7` (extra, Rust, socket-activated, the
  direction GNOME 51 itself moved to), KeePassXC secret-service mode,
  pass-secret-service. Avoid `kwallet` (KDE stack).

### The login-collection trap

On a TTY-launched session nothing creates/unlocks the `login` collection, and
the first store fails with:

```
Object does not exist at path “/org/freedesktop/secrets/collection/login”
```

Fix applied 2026-12-12 (backup of the original at `/tmp/opencode/login.pam.bak`
— note `/tmp` is wiped on reboot; the stock file is 7 lines and regenerable):

```bash
printf '<login-password>' | gnome-keyring-daemon --login --components=secrets
```

plus PAM wiring in `/etc/pam.d/login` so it happens at every TTY login:

```
auth       optional                    pam_gnome_keyring.so
session    optional                    pam_gnome_keyring.so auto_start
```

PAM edit takes effect next login; `gnome-keyring-daemon.socket` activation covers
the current session. Verify anytime:

```bash
printf 'x' | secret-tool store --label=t service t account t && \
secret-tool lookup service t account t && secret-tool clear service t account t
```

## Usage notes

- No physical Proton servers in India (CERT-In logging rules); "India" servers are
  virtual (physically Singapore). Free tier includes Singapore — closest free exit.
- Expect `cf-ray` on Cloudflare sites to leave `CDG` once connected.
- AnimePahe sits behind Cloudflare: a WARP exit (BOM) is kindest to its bot check;
  datacenter VPN exits (Proton NL/US) may loop challenges more often.
- **cloudflare-warp** is the alternative (AUR `cloudflare-warp-bin`, `warp-cli
  mode proxy` for browser-only SOCKS5 on 127.0.0.1:40000). It fixes the same
  outage by exiting at BOM. Not installed — Proton was the chosen tool.
