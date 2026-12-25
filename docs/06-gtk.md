# 06 — GTK Dark Mode, Icons & Font (Guidelines)

On a minimal Wayland setup without an XSETTINGS daemon (no GNOME/KDE/
`xsettingsd`), GTK reads settings from **two** places depending on the app:

1. **`settings.ini`** (`$XDG_CONFIG_HOME/gtk-3.0/` and `gtk-4.0/`) — the live
   path read directly by GTK3/GTK4 apps.
2. **`gsettings`** (`org.gnome.desktop.interface`, shipped by `glib2`) — read
   by portals, browsers, libadwaita, and any app that queries D-Bus / XSETTINGS.

Keep both in sync so every app agrees on dark mode, icons, and the UI font.

## Packages

- `gsettings` ships with `glib2` (`gsettings-desktop-schemas` provides the
  `org.gnome.desktop.interface` schema).
- GTK theme: `adw-gtk-theme` (official `extra`) — provides `adw-gtk3-dark` so
  GTK3 matches libadwaita's dark look.
- Icon theme: `papirus-icon-theme` (official `extra`) — provides `Papirus` and
  `Papirus-Dark`.
- Verify exact theme/icon names under `/usr/share/themes` and `/usr/share/icons`
  after installing.

## Configuration

### 1. `gsettings`

```sh
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface gtk-theme '<theme-name>'
gsettings set org.gnome.desktop.interface icon-theme '<icon-theme-name>'
gsettings set org.gnome.desktop.interface font-name '<Font Family> <size>'
```

Current setup: `color-scheme='prefer-dark'`, `gtk-theme='adw-gtk3-dark'`,
`icon-theme='Papirus-Dark'`, `font-name='Rubik 11'`.

### 2. GTK3 & GTK4 `settings.ini`

Create `settings.ini` under both `$XDG_CONFIG_HOME/gtk-3.0/` and
`$XDG_CONFIG_HOME/gtk-4.0/`:

```ini
[Settings]
gtk-theme-name=<theme-name>
gtk-icon-theme-name=<icon-theme-name>
gtk-application-prefer-dark-theme=true
gtk-font-name=<Font Family> <size>
```

Current setup: `gtk-theme-name=adw-gtk3-dark`,
`gtk-icon-theme-name=Papirus-Dark`, `gtk-application-prefer-dark-theme=true`,
`gtk-font-name=Rubik 11`.

## Known Traps

- **Pick the dark icon variant on dark themes:** `Papirus-Dark` provides crisp
  light symbolic icons on dark surfaces (matching `prefer-dark`).
- **GTK3 built-in fallback:** If `adw-gtk-theme` is not installed, `libgtk-3`
  only bundles `Adwaita` (dark variant selected via
  `gtk-application-prefer-dark-theme=true`, not a standalone `Adwaita-dark`
  directory).
- **Don't set `GTK_THEME` as a global env var:** It overrides per-app choices
  and portal preference; prefer `settings.ini` + `gsettings`.
- **Silent font fallback:** Verify the font family exists (`fc-match "<Font>"`),
  and for a running GTK app verify `/proc/<pid>/maps` actually maps the font
  file.
- **Avoid referencing uninstalled themes/icons:** Only configure names that
  exist under `/usr/share/themes` and `/usr/share/icons`.

## Verification

```sh
gsettings get org.gnome.desktop.interface color-scheme
gsettings get org.gnome.desktop.interface gtk-theme
gsettings get org.gnome.desktop.interface icon-theme
gsettings get org.gnome.desktop.interface font-name
```

Also inspect both `settings.ini` files and confirm the font resolves via
`fc-match`.
