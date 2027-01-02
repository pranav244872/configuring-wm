# 10 — Quickshell `imv` Image Viewer & Annotator

Instead of running a separate binary per file, `imv` is a tiny CLI IPC trigger
into the already-running Quickshell instance (`modules/imv/`). Edits stay in
normalized `[0..1]` image coordinates for instant preview and are baked at native
resolution by `python-pillow`.

## Prerequisites

- Quickshell running with `modules/Theme.qml` and `modules/GlassRim.qml`
- `python-pillow` (installed in [03-hyprland-and-plugin.md](03-hyprland-and-plugin.md)):
  ```sh
  sudo pacman -S --needed python-pillow
  ```

## Standalone Install (from this repo)

If you only want the `imv` viewer without copying unrelated dotfiles:

1. **Copy the Quickshell module:**
   ```sh
   mkdir -p ~/.config/quickshell/modules/imv
   cp -r .config/quickshell/modules/imv/* ~/.config/quickshell/modules/imv/
   (cd .config/quickshell && cp --parents modules/{qmldir,WindowCloseButton.qml,topbar/StatusIcons.qml} assets/icons/custom/imv-gallery.svg ~/.config/quickshell/)
   chmod +x ~/.config/quickshell/modules/imv/export_image.py
   ```

2. **Register in `~/.config/quickshell/shell.qml`:**
   Import `modules/imv` and instantiate `ImageViewer {}` inside `ShellRoot`:
   ```qml
   import "modules/imv"

   ShellRoot {
       // ...
       ImageViewer {}
   }
   ```

3. **Install the CLI wrapper and add `~/.local/bin` to `$PATH`:**
   ```sh
   mkdir -p ~/.local/bin
   cp .local/bin/imv ~/.local/bin/imv
   chmod +x ~/.local/bin/imv
   ```
   - **Fish** (`~/.config/fish/config.fish`): `fish_add_path -g ~/.local/bin`
   - **Bash** (`~/.bashrc`):
     ```sh
     [[ ":$PATH:" != *":$HOME/.local/bin:"* ]] && export PATH="$HOME/.local/bin:$PATH"
     ```
   Verify with `command -v imv` (in a new shell) and `qs ipc show` (`target imv`).

4. **Add the Hyprland floating window rule:**
   - **Hyprland 0.57+ Lua** (`.config/hypr/modules/windowrules.lua`):
     ```lua
     hl.window_rule({
         name        = "quickshell-image-viewer",
         match       = { class = "^org\\.quickshell$", title = "^Image Viewer$" },
         float       = true,
         center      = true,
         size        = { 1020, 680 },
         rounding    = 16,
         border_size = 0,
     })
     ```
   - **Classic `hyprland.conf`**:
     ```ini
     windowrule = match:class ^org\.quickshell$, match:title ^(Image Viewer)$, float on, center on, rounding 16, border_size 0, size 1020 680
     ```
   Reload Hyprland with `hyprctl reload`.

## Usage & Shortcuts

- Open current folder: `imv .` (or `imv ~/Pictures/Wallpapers`)
- Open a single file (with folder navigation): `imv screenshot.png`
- Use `←` and `→` or the floating chevrons to change images. In a folder with multiple images, the gallery button opens a thumbnail strip. Save edits before changing images.
- Zoom / Pan: mouse wheel, `+` / `-`, `0` or **Fit**
- Transform: `R` (rotate 90°), **Flip**, **Crop**
- Annotate: **Pen**, **Arrow**, **Rect**, **Text** + color swatches
- Export: `Ctrl+Shift+S` / **Save Copy** (`<stem>_edited.<ext>`), `Ctrl+S` / **Replace**, `Ctrl+Z` / **Undo**, `Delete` / trash button (with confirmation dialog), `Esc`
