# 02 — Git & GitHub CLI Setup

Date: 2026-12-25

## Packages

- `git` (`2.98.0-1`) — already installed.
- `github-cli` (`2.108.0-1`) — `sudo pacman -S --needed github-cli`.

## Auth (Device-Code Flow)

```sh
gh auth login --hostname github.com --git-protocol https --web --no-expiring
gh auth setup-git
```

- Opens `https://github.com/login/device` with a one-time code — works over
  SSH with no browser on the laptop.
- Because no desktop keyring is installed yet, the token is stored in
  `~/.config/gh/hosts.yml` (mode `0600`).
- `gh auth setup-git` registers `!/usr/bin/gh auth git-credential` as the
  HTTPS credential helper for `github.com` and `gist.github.com`.
- Scopes initially: `gist`, `read:org`, `repo`. Added `delete_repo` via
  `gh auth refresh -h github.com -s delete_repo` to remove the retired
  `pranav244872/Hyprland` fork.

## Global Git Identity (`~/.gitconfig`)

```sh
git config --global user.name "pranav244872"
git config --global user.email "aekbotepranav25@gmail.com"
git config --global init.defaultBranch main
```

Git has three config scopes:
1. **Local** (`<repo>/.git/config`) — single repo only.
2. **Global** (`~/.gitconfig`) — default across all repos for `pranav`.
3. **System** (`/etc/gitconfig`) — all users on the machine.

## Local Dotfiles Location

- Cloned `pranav244872/configuring-wm` into `~/del/configuring-wm`.
