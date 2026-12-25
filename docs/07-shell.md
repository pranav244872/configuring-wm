# 07 — Shell (`fish` & `zoxide`)

Minimal interactive shell setup: `fish` as the login shell and `zoxide`
replacing `cd`. Keep shell startup lean — only initialize tools that are
actually installed, and guard interactive setup behind `status is-interactive`.

## Packages

Both are in Arch's official `extra` repo (verify with `pacman -Ss` if package
names ever change):

```sh
sudo pacman -S --needed fish zoxide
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

## Verification

- `fish -n ~/.config/fish/config.fish` exits `0`.
- `fish -ic 'functions -q cd; and zoxide --version'` succeeds.
- `getent passwd "$USER"` ends with `/usr/bin/fish`.
