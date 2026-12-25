# 06 — GTK Dark Mode & Font (Guidelines)

On a minimal Wayland setup without an XSETTINGS daemon (no GNOME/KDE/
`xsettingsd`), GTK reads settings from **two** places depending on the app:

1. **`settings.ini`** (`$XDG_CONFIG_HOME/gtk-3.0/` and `gtk-4.0/`) — the live
   path read directly by GTK3/GTK4 apps.
2. **`gsettings`** (`org.gnome.desktop.interface`, shipped by `glib2`) — read
   by portals, browsers, libadwaita, and any app that queries D-Bus / XSETTINGS.

Keep both in sync so every app agrees on dark mode and the UI font.

## Packages

- `gsettings` is part of `glib2` (usually already installed; verify with
  `command -v gsettings` and `pacman -Qo`).
- `gsettings-desktop-schemas` supplies the `org.gnome.desktop.interface` schema.
- Check what themes are actually installed (`/usr/share/themes` or built-in
  `Adwaita` inside `libgtk-3`) before referencing a theme name.

## Configuration

### 1. `gsettings`

```sh
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface gtk-theme '<theme-name>'
gsettings set org.gnome.desktop.interface font-name '<Font Family> <size>'
```

Current setup uses `color-scheme='prefer-dark'`, `gtk-theme='Adwaita'`, and
`font-name='Rubik 11'`.

### 2. GTK3 & GTK4 `settings.ini`

Create `settings.ini` under both `$XDG_CONFIG_HOME/gtk-3.0/` and
`$XDG_CONFIG_HOME/gtk-4.0/`:

```ini
[Settings]
gtk-theme-name=<theme-name>
gtk-application-prefer-dark-theme=true
gtk-font-name=<Font Family> <size>
```

Current setup uses `gtk-theme-name=Adwaita`,
`gtk-application-prefer-dark-theme=true`, and `gtk-font-name=Rubik 11`.

## Known Traps

- **`Adwaita-dark` isn't a standalone theme file in GTK3:** `libgtk-3` ships
  `Adwaita` with a built-in `gtk-dark.css` variant, selected by
  `gtk-application-prefer-dark-theme=true` (not a separate `Adwaita-dark`
  directory in `/usr/share/themes`).
- **Don't set `GTK_THEME` as a global env var:** It overrides per-app choices
  and portal preference; prefer `settings.ini` + `gsettings`.
- **Silent font fallback:** Verify the font family exists (`fc-match "<Font>"`),
  and for a running GTK app verify `/proc/<pid>/maps` actually maps the font
  file.
- **Avoid referencing uninstalled icon/GTK themes:** Only set
  `gtk-icon-theme-name` or third-party GTK theme names (e.g. `adw-gtk3-dark`)
  if the package is actually installed.

## Verification

```sh
gsettings get org.gnome.desktop.interface color-scheme
gsettings get org.gnome.desktop.interface gtk-theme
gsettings get org.gnome.desktop.interface font-name
```

Also inspect both `settings.ini` files and confirm the chosen font resolves
via `fc-match`.
