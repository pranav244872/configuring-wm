# 03 — Stock Hyprland & `hypr-hide-share` Plugin

Date: 2026-12-25 · Hyprland: `0.57.2-5` (official repo)

## Why We Dropped the Custom Fork

The old fork (`pranav244872/Hyprland @ feat/screenshare`) carried only one
commit (`2ea16976`, `+13 / -115` in `src/managers/screenshare/ScreenshareFrame.cpp`)
above upstream `v0.57.2`.

- Hot corners / hot edges were **already absent** from the fork (moved to
  quickshell earlier; only leftover `.config/hypr/modules/hotzones.lua` remained
  in `configuring-wm`).
- Upstream `0.57+` already implements `CRenderContext::shouldRenderContent()`
  and `ctx.m_renderingCapture`, so `SHARE_WORKSPACE` already hides
  `no_screen_share` content with no black boxes.
- Only `SHARE_MONITOR` and `SHARE_REGION` still blit the mirror texture and
  draw black boxes inside `CScreenshareFrame::renderMonitor()`.
- Compiling all of Hyprland takes 15–25+ min on an i3-10110U + 5400 RPM HDD;
  a ~95-line plugin hooking `CScreenshareFrame::renderMonitor()` compiles in
  **~9 seconds** on stock `pacman -S hyprland`.

Both local `~/del/Hyprland` and remote `pranav244872/Hyprland` were deleted.

## Packages

```sh
sudo pacman -S --needed hyprland gcc make pkgconf binutils
```

- Unused source-build deps (`cmake`, `python`, `hyprwayland-scanner`,
  `hyprland-protocols`, extra `base-devel` tools) were removed (**315.95 MiB
  freed**). Only `gcc`, `make`, `pkgconf`, and `binutils` remain to rebuild
  the plugin after updates.

## Plugin Repo

- Source & README: **https://github.com/pranav244872/hypr-hide-share**
- Local checkout + built library: `~/del/hypr-hide-share/hypr-hide-share.so`
- Load in `~/.config/hypr/hyprland.lua`:
  ```lua
  hl.plugin.load("/home/pranav/del/hypr-hide-share/hypr-hide-share.so")
  ```

## Verified End-to-End (Real DRM on Intel UHD 620)

Red background (`rgb(ff0000)`) + centered `no_screen_share` `hyprland-dialog`,
captured with `grim`:

| Stage | Pixel over dialog | Result |
|---|---|---|
| Stock (before load) | `(0, 0, 0)` | Black box |
| Plugin loaded | `(255, 0, 0)` | Hidden — background shows through |
| After unload | `no plugins loaded` | Clean unhook, dialog still visible |

## Maintenance After Hyprland Updates

1. `sudo pacman -Syu`
2. Restart Hyprland (so running binary matches new headers/libs).
3. `make -C ~/del/hypr-hide-share clean all` (~9s).
4. Reload (`hyprctl plugin unload/load`) or log back in.

Do **not** rebuild inside a root `pacman` hook — the still-running compositor
would mismatch the newly installed headers.
