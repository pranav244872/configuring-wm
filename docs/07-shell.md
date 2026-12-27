# 07 — Shell (`fish`, `zoxide` & `fastfetch`)

Minimal interactive shell setup: `fish` as the login shell, `zoxide` replacing
`cd`, and `fastfetch` (`.config/fastfetch/config.jsonc` + `logo.png`) rendered
with `matugen` colors and Kitty's `kitty-direct` image protocol.

## Packages

Official `extra` repo packages:

```sh
sudo pacman -S --needed fish zoxide fastfetch
```

## Setup

### 1. Switch login shell

Confirm `fish`'s path is listed in `/etc/shells`, then set it as the user's
login shell:

```sh
command -v fish
grep -x "$(command -v fish)" /etc/shells
chsh -s "$(command -v fish)"
```

Changes take effect on the next login / TTY session (`getent passwd "$USER"`
shows the configured shell).

### 2. Config (`$XDG_CONFIG_HOME/fish/config.fish`)

```fish
if status is-interactive
    set -g fish_greeting
    zoxide init fish --cmd cd | source
end
```

- `set -g fish_greeting` disables the startup banner.
- `zoxide init fish --cmd cd | source` replaces `cd` with fuzzy jumping while
  falling back to normal paths (`cdi` opens interactive selection when a fuzzy
  finder is present).

## Known Traps

- **Non-POSIX syntax:** `fish` is not POSIX-compatible. Scripts or copy-pasted
  `export FOO=bar` / `$(...)` snippets meant for `sh`/`bash` should be run
  with `bash` (or translated to `set -gx`).
- **Profile files:** `fish` does not source `~/.bash_profile` or `/etc/profile`
  as bash does; put compositor/session env vars in the compositor config or
  systemd user environment rather than shell profiles.
- **Interactive guard:** Keep prompt/tool init inside `if status is-interactive`
  so non-interactive `fish -c` invocations stay fast and predictable.
- **Config check:** Validate syntax with `fish -n <config.fish>` after edits.
- **Fastfetch logo:** `kitty-direct` prints transparent PNGs natively in Kitty
  without `imagemagick` (requires `zlib`, already pulled in by base tools).

## Verification

- `fish -n ~/.config/fish/config.fish` exits `0`.
- `fish -ic 'functions -q cd; and zoxide --version'` succeeds.
- `getent passwd "$USER"` ends with `/usr/bin/fish`.
- `fastfetch` renders without errors inside Kitty.
