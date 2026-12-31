# 09 — Dynamic Accents (`matugen`)

Wallpaper-derived **accent** colors only — neutral dark backgrounds and text
stay readable everywhere, while `matugen` updates accent roles (and a subtle
container tint in Quickshell) whenever the wallpaper changes. Wired for
Quickshell, `kitty`, `fish`, GTK (`gtk-3.0`/`gtk-4.0`), Qt 6 (`qt6ct`), `btop`, `neovim`,
`opencode`, and `fastfetch`.

## Package

Install `matugen` from Arch's official `extra` repo (verify current flags with
`matugen --help` and `matugen image --help`, since template/JSON schemas evolve
between major versions):

```sh
sudo pacman -S --needed matugen
```

## Restrained Palette Philosophy

- **Use `primary` / `on_primary` (and `secondary`) for accents**, selections,
  active borders/tabs, cursor, URLs, and command highlights.
- **Keep backgrounds and body text neutral dark** rather than pulling full
  Material-3 text/surface palettes everywhere — high contrast stays intact
  across bright, muted, or monochrome wallpapers.
- **Pair `on_primary` with `primary`:** dark-mode `primary` values are often
  pastel, so hardcoded white text on accent fills becomes unreadable.
- Use `--type scheme-content` to stay faithful to the wallpaper's actual hue
  (the default `scheme-tonal-spot` biases hues more strongly).

## Config & Templates

Keep a single config under `$XDG_CONFIG_HOME/matugen/config.toml` and templates
alongside it under `templates/`. Verify exact template keys against your
installed `matugen` version (v4 nests colors under `colors.<role>.<mode>.hex`
and `.hex_stripped`).

```toml
[config]
mode = "dark"
contrast = 0.0

[templates.kitty]
input_path = "~/.config/matugen/templates/kitty-colors.conf"
output_path = "~/.config/kitty/colors.conf"
post_hook = "pkill -SIGUSR1 -x kitty || true"

[templates.fish]
input_path = "~/.config/matugen/templates/fish-colors.fish"
output_path = "~/.config/fish/conf.d/matugen-colors.fish"

[templates.gtk]
input_path = "~/.config/matugen/templates/gtk-colors.css"
output_path = "~/.config/gtk/gtk.css"

[templates.btop]
input_path = "~/.config/matugen/templates/btop-colors.theme"
output_path = "~/.config/btop/themes/matugen.theme"

[templates.neovim]
input_path = "~/.config/matugen/templates/nvim-colors.json"
output_path = "~/.config/nvim/matugen-colors.json"

[templates.opencode]
input_path = "~/.config/matugen/templates/opencode-colors.json"
output_path = "~/.config/opencode/themes/matugen.json"

[templates.fastfetch]
input_path = "~/.config/matugen/templates/fastfetch-colors.jsonc"
output_path = "~/.config/fastfetch/config.jsonc"

[templates.qtct]
input_path = "~/.config/matugen/templates/qtct-colors.conf"
output_path = "~/.config/qt6ct/colors/matugen.conf"
```

### 1. Kitty

- Generate `~/.config/kitty/colors.conf` with a neutral dark background/
  foreground and `matugen` accents on `cursor`, `cursor_text_color`,
  `selection_*`, `url_color`, `active_border_color`, `active_tab_*`, and
  `color4`/`color12` (leaving semantic red/green/yellow untouched).
- Include it from `kitty.conf` (`include colors.conf`).
- The `SIGUSR1` post-hook reloads open Kitty windows live (`|| true` avoids
  failing when no Kitty window is running).

### 2. Fish

- Generate `~/.config/fish/conf.d/matugen-colors.fish` (`if status is-interactive`)
  driving `command`, `keyword`/`operator`/`escape`, `selection`, `search_match`, and
  pager selection from stripped hex; keep normal/comments/errors neutral/semantic.
- Use `set -g` in `conf.d/` rather than `fish_variables` to reduce HDD writes;
  new shells/tabs pick changes up automatically.

### 3. GTK 3 & GTK 4

- Generate one canonical CSS file (`~/.config/gtk/gtk.css`) and symlink it:

  ```sh
  mkdir -p ~/.config/gtk
  ln -sfn ~/.config/gtk/gtk.css ~/.config/gtk-3.0/gtk.css
  ln -sfn ~/.config/gtk/gtk.css ~/.config/gtk-4.0/gtk.css
  ```

- Override only accent named colors (`accent_*`, `theme_selected_*`) so
  `adw-gtk3-dark` keeps dark chrome (`gsettings` handles plain libadwaita;
  see [06-gtk.md](06-gtk.md)). Applies on next app launch.

### 4. `btop`

- Generate `~/.config/btop/themes/matugen.theme` using `.dark.hex` accent roles
  (`primary`, `secondary`, `tertiary`, `on_primary`) on neutral dark boxes and
  dividers (`main_bg=""` inherits Kitty's background). Pin `color_theme = "matugen"`.

### 5. `neovim`, `opencode` & `fastfetch`

- **Neovim:** `nvim-colors.json` writes `~/.config/nvim/matugen-colors.json` (`watch = true` hot-reloads open sessions).
- **OpenCode:** `opencode-colors.json` writes `~/.config/opencode/themes/matugen.json`, enabled via `"theme": "matugen"` in `tui.json` (never commit `cli.json`/`service.json`).
- **Fastfetch:** `fastfetch-colors.jsonc` writes `~/.config/fastfetch/config.jsonc` using `.dark.hex` keys/titles/separators on `kitty-direct` `~/.config/fastfetch/logo.png`.

### 6. Qt 6 (`qt6ct`)

- Install `qt6ct` (`sudo pacman -S --needed qt6ct`).
- `qtct-colors.conf` writes `~/.config/qt6ct/colors/matugen.conf` with neutral
  dark graphite surfaces (`#1c1c1e`/`#161618`/`#242426`/`#2c2c2e`) and `matugen`
  accents on `Highlight`, `HighlightedText`, `Link`, and `LinkVisited`
  (21 `QPalette` roles matching `/usr/share/qt6ct/colors/darker.conf`).
- `~/.config/qt6ct/qt6ct.conf` pins `style=Fusion`, `icon_theme=Papirus-Dark`,
  `custom_palette=true`, `color_scheme_path=/home/pranav/.config/qt6ct/colors/matugen.conf`,
  `Rubik` (`11`), and `JetBrainsMono Nerd Font` (`11`).
- Export `hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")` in `.config/hypr/modules/env.lua`
  (takes effect on next login; applies to newly launched Qt 6 apps).

## Triggering on Wallpaper Change

Run once per wallpaper switch (`--source-color-index 0` picks the dominant seed;
`--json hex` lets Quickshell update its own accent/tint in the same pass):

```sh
matugen image <wallpaper> --mode dark --type scheme-content --source-color-index 0 --quiet --json hex
```

## Known Traps

- **Hardcoded white on `primary`:** Always use `on_primary` for foregrounds
  sitting on `primary` fills (selection, cursor text, buttons, tab bars).
- **`post_hook` exit status:** Guard `pkill -SIGUSR1 -x kitty` with `|| true`.
- **Fish hex format:** Fish color vars take bare hex (`hex_stripped`), not `#rrggbb`.
- **QML `onAccent` collision:** Never pair `property color accent` and `onAccent`
  (`onAccent` acts as a signal handler -> `#000000`); name it `accentInk` instead.
- **Top bar legibility:** Keep top-bar ink sampling separate from dark
  containers so bar text flips dark over light wallpaper strips while menus,
  terminal, shell, and GTK remain dark.

## Verification

- Run `matugen image <wallpaper> --mode dark --type scheme-content --source-color-index 0 --json hex`
  and confirm it exits `0` and writes all eight template outputs (including
  `~/.config/qt6ct/colors/matugen.conf`).
- Check `fish -n ~/.config/fish/conf.d/matugen-colors.fish`,
  `nvim --headless "+colorscheme matugen" +qa`, and valid JSON in
  `~/.config/nvim/matugen-colors.json` and `~/.config/opencode/themes/matugen.json`.
- Confirm `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css` resolve to
  `~/.config/gtk/gtk.css`, and open Kitty windows reload via `SIGUSR1`.
