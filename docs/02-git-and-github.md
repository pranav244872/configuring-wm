# 02 — Git & GitHub CLI Setup

Date: 2026-12-25

## Packages

- `git` — typically already installed.
- `github-cli` (`gh`) — `sudo pacman -S --needed github-cli`.

## Auth (Device-Code Flow)

```sh
gh auth login --hostname github.com --git-protocol https --web --no-expiring
gh auth setup-git
```

- Opens `https://github.com/login/device` with a one-time code — works over
  SSH with no browser on the laptop.
- Because no desktop keyring is installed in the minimal base, `gh` stores its
  token in its XDG config directory (`$XDG_CONFIG_HOME/gh/hosts.yml`, typically
  `~/.config/gh/hosts.yml`, mode `0600`).
- `gh auth setup-git` registers `gh` as the HTTPS credential helper for GitHub.
- Default scopes cover normal repo workflows (`gist`, `read:org`, `repo`).
  Request extra scopes only when needed (e.g.
  `gh auth refresh -h github.com -s delete_repo`).

## Global Git Identity

```sh
git config --global user.name "<username>"
git config --global user.email "<email>"
git config --global init.defaultBranch main
```

Git has three config scopes:
1. **Local** (`<repo>/.git/config`) — single repo only.
2. **Global** (user config, e.g. `~/.gitconfig` or `$XDG_CONFIG_HOME/git/config`) — default across all repos for the user.
3. **System** (`/etc/gitconfig`) — all users on the machine.

## Local Dotfiles Location

- Keep the clone of `pranav244872/configuring-wm` wherever convenient
  (`<dotfiles-dir>`, currently `~/del/configuring-wm`); avoid hardcoding that
  path in scripts or configs.
