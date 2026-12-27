# 08 — Neovim

Replaces `vim` with `neovim` (`0.12+` required for built-in `vim.pack` and
`vim.lsp.config` / `vim.lsp.enable`). The config lives under `$XDG_CONFIG_HOME/nvim/` (alongside
`$XDG_CONFIG_HOME/ripgrep/config` for `rg` ignore rules, wired via
`RIPGREP_CONFIG_PATH` in Hyprland `env.lua`, Fish `config.fish`, and
`lua/plugins/fzf.lua`).

## Packages

Remove `vim` if nothing requires it (`pacman -Rns vim`), then install `neovim`
and the minimal dependencies the config uses (all official `extra`):

| Package | Why |
|---|---|
| `neovim` | Editor (`vim.pack` + native LSP API) |
| `fzf` | Picker binary used by `fzf-lua` |
| `ripgrep` | Live grep backend for `fzf-lua` (reads `RIPGREP_CONFIG_PATH`) |
| `fd` | File finder backend (`fd_opts` in `fzf-lua`) |
| `tree-sitter-cli` | Compiles `nvim-treesitter` (`main` branch) parsers locally |
| `unzip` | Unpacks `.zip` LSP archives in `mason` (e.g. `clangd`) |
| `wl-clipboard` | Wayland `unnamedplus` clipboard yank/paste |

Already present from earlier steps: `gcc`, `make`, `git`, `curl`, `tar`,
`gzip`, `python`.

```sh
sudo pacman -Rns vim
sudo pacman -S --needed neovim fzf tree-sitter-cli unzip fd ripgrep wl-clipboard
```

## Headless Bootstrap

On a fresh install (especially on a spinning HDD), run the first-time setup
headlessly instead of waiting during the first interactive open:

1. **Plugins (`vim.pack`):**
   ```sh
   nvim --headless "+qa"
   ```
2. **LSP servers (`mason`):**
   ```sh
   nvim --headless -c "MasonToolsInstallSync" -c "qa"
   ```
3. **Treesitter parsers (compiled locally):**
   ```sh
   nvim --headless -c "lua require('nvim-treesitter').install({'c','cpp','markdown','markdown_inline'}):wait(600000)" -c "qa"
   ```

## Known Traps

- **`vim.pack` lockfile vs `vim.pack.add`:** Installing from a lockfile puts
  plugins in `site/pack/core/opt/`, but only `vim.pack.add` places them on the
  runtimepath.
- **`pcall(require, ...)` hides missing plugins:** Quiet startup does not prove
  every plugin loaded — probe modules explicitly after bootstrapping.
- **`nvim-treesitter` `main` API:** Uses `require('nvim-treesitter').install()`
  and `vim.treesitter.start()` (not legacy `nvim-treesitter.configs`), and
  needs `tree-sitter-cli` + a C compiler.
- **`mason` Python packages:** `mason` creates its own venv, so `python-pip` is
  not needed (`python` with `ensurepip` is enough).
- **Static theme:** The config reads `matugen-colors.json` directly, so the
  `matugen` binary is not required.

## Verification

- `nvim --version` confirms `0.12+` (installed: `0.13.x`).
- Probe key modules headlessly:
  ```sh
  nvim --headless -c 'lua for _,m in ipairs({"fzf-lua","mason","blink.cmp","oil","lualine","markview","nvim-treesitter"}) do local ok,err=pcall(require,m) print(m,ok,err) end' -c qa
  ```
- Confirm LSP servers attach on a real buffer (e.g. `clangd` on `.c`, `lua_ls`
  on `.lua`).
