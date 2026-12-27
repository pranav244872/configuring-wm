# 09 — Dynamic Accents (`matugen`)

Wallpaper-derived **accent** colors only — neutral dark backgrounds and text
stay readable everywhere, while `matugen` updates accent roles (and a subtle
container tint in Quickshell) whenever the wallpaper changes. Currently wired for
Quickshell, `kitty`, `fish`, GTK (`gtk-3.0`/`gtk-4.0`), and `btop`.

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

- Generate `~/.config/fish/conf.d/matugen-colors.fish` wrapped in
  `if status is-interactive` so non-interactive invocations stay fast.
- Keep `fish_color_normal`, params, comments, autosuggestions, quotes, and
  errors neutral/semantic; drive `fish_color_command`, `fish_color_keyword`/
  `operator`/`escape`, `fish_color_selection`, `fish_color_search_match`, and
  pager selection roles from `matugen`'s stripped hex values.
- Using `set -g` in `conf.d/` avoids rewriting `fish_variables` on every
  wallpaper change (fewer disk writes on HDD); new shells/tabs pick it up
  automatically.

### 3. GTK 3 & GTK 4

- Generate **one** canonical CSS file (e.g., `~/.config/gtk/gtk.css`) and
  symlink it into both `~/.config/gtk-3.0/gtk.css` and
  `~/.config/gtk-4.0/gtk.css`:

  ```sh
  mkdir -p ~/.config/gtk
  ln -sfn ~/.config/gtk/gtk.css ~/.config/gtk-3.0/gtk.css
  ln -sfn ~/.config/gtk/gtk.css ~/.config/gtk-4.0/gtk.css
  ```

- Override only accent named colors (`accent_color`, `accent_bg_color`,
  `accent_fg_color`, `theme_selected_bg_color`, `theme_selected_fg_color`) so
  `adw-gtk3-dark` keeps its dark neutral chrome and text.
- Applies on next app launch. Plain libadwaita apps stay dark via `gsettings`
  (see [06-gtk.md](06-gtk.md)) and ignore simple `@define-color` overrides.

### 4. `btop`

- Generate `~/.config/btop/themes/matugen.theme` using `.dark.hex` accent roles
  (`primary`, `secondary`, `tertiary`, `on_primary`) on neutral dark boxes and
  dividers (`main_bg=""` inherits Kitty's background).
- Pin `color_theme = "matugen"` in `~/.config/btop/btop.conf`; `btop` reads the
  updated theme on next launch.

## Triggering on Wallpaper Change

Run a single `matugen` call whenever the wallpaper changes:

```sh
matugen image <wallpaper> --mode dark --type scheme-content --source-color-index 0 --quiet --json hex
```

- `--source-color-index 0` runs non-interactively (picks the dominant seed).
- `--json hex` emits the full palette on stdout, so the shell can update its
  own accent/tint **and** write app templates + run hooks in one pass.
- Cache the last processed wallpaper path so startup skips regenerating when
  nothing changed.

## Known Traps

- **Hardcoded white on `primary`:** Always use `on_primary` for foregrounds
  sitting on `primary` fills (selection, cursor text, buttons, tab bars).
- **`post_hook` exit status:** Guard `pkill -SIGUSR1 -x kitty` with `|| true`
  so headless or closed-terminal runs don't report an error.
- **Fish hex format:** Fish color vars take bare hex (`hex_stripped`), not `#rrggbb`.
- **QML `onAccent` property name collision:** Don't pair `property color accent`
  with `property color onAccent` in the same QML object — `onAccent` shadows
  as a signal handler and resolves to `#000000`. Name the foreground property
  something like `accentInk`.
- **Top bar legibility:** Keep top-bar ink sampling separate from dark
  containers so bar text flips dark over light wallpaper strips while menus,
  terminal, shell, and GTK remain dark.

## Verification

- Run `matugen image <wallpaper> --mode dark --type scheme-content --source-color-index 0 --json hex`
  and confirm it exits `0` and writes all three outputs.
- Check `fish -n ~/.config/fish/conf.d/matugen-colors.fish` and
  `fish -ic 'echo $fish_color_command $fish_color_selection'`.
- Confirm `~/.config/gtk-3.0/gtk.css` and `~/.config/gtk-4.0/gtk.css` both
  resolve to `~/.config/gtk/gtk.css`.
- Confirm open Kitty windows update on wallpaper change via `SIGUSR1`.
