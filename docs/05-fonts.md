# 05 — Fonts (Role-Based Guidelines)

Keep fonts minimal: install by **role**, prefer official repos, and avoid
duplicate packages exposing the same family name. Package names and splits
change over time — always look up what currently exists before installing.

## How to Look Up Current Packages

- Search official repos first (`pacman -Ss <family>`, `pacman -Si <pkg>`), or
  check the Arch package search / wiki if a name looks missing or renamed.
- Search AUR (`paru -Ss <family>`) only when no official package exists, and
  confirm before installing.
- Check what is already installed as a dependency before adding overlap
  (`pacman -Q` filtered for fonts, or `fc-list` / `fc-match "<Family>"`).
- Inspect `Provides` / `Conflicts` / `Replaces` when packages merge or split.

## Installed Roles

| Role | What to look for | Example package (2026-12) | Why |
|---|---|---|---|
| TTY console | High-DPI bitmap console font | `terminus-font` | Readable text on 1080p laptop TTY |
| Terminal monospace + glyphs | Patched JetBrains Mono Nerd Font | `ttf-jetbrains-mono-nerd` | Terminal text plus icon glyphs |
| GTK UI sans | Rubik (variable build preferred over static) | `ttf-rubik-vf` (AUR) | GTK font; don't install static Rubik alongside it |
| Broad Unicode / CJK / emoji | Noto font family | `noto-fonts`, `noto-fonts-cjk`, `noto-fonts-emoji` | Multilingual, CJK, and color emoji coverage |
| Office / web compatibility | Core MS web fonts (small package) | `ttf-ms-fonts` (AUR) | Real Arial, Times New Roman, Courier New, etc., including for apps that bypass fontconfig |
| Shell UI sans | Apple San Francisco (SF Pro Text / Display) | `otf-apple-sf-pro` (AUR) | Desktop shell typography (prefer current Apple `SF-Pro.dmg` package over stale zips) |

Browsers and GTK usually pull in a baseline `ttf-font` (`gnu-free-fonts` or
`ttf-liberation`) and `adwaita-fonts` automatically — no need to add a second
baseline family unless needed.

## Known Traps

- **GTK without XSETTINGS:** When no XSETTINGS daemon runs, GTK3/4 read
  `gtk-font-name` from their `settings.ini` files — keep `gsettings` in sync if
  set, or it looks applied while falling back silently.
- **Verify actual loaded font:** `fc-match` only proves fontconfig knows the
  family; check `/proc/<pid>/maps` for a running app to prove the file loaded.
- **Apps without fontconfig:** Some apps scan font dirs directly and ignore
  fontconfig aliases. Keep MS fonts small — avoid `ttf-ms-win11-auto` (falls
  back to downloading a multi-GB Windows ISO).
- **`ttf-vista-fonts` skipped:** `archive.org` throttled/dropped the TLS
  connection for `PowerPointViewer.exe` (~3.7 KB/s, `curl: (56)`), so it was
  skipped. When a build fails under `paru` with `RemoveMake`, build deps
  (`fontforge`/`cabextract`) get removed and re-fetched on each retry.
- **Duplicate families:** Don't install two variants of the same family (e.g.
  static + variable Rubik). Check with `fc-list --format '%{family}|%{style}\n' | sort | uniq -d`.

## Verified Installed (2026-12-26)

- Official `extra`: `terminus-font`, `ttf-jetbrains-mono-nerd`, `noto-fonts`,
  `noto-fonts-cjk`, `noto-fonts-emoji` (+ auto deps `adwaita-fonts`,
  `gnu-free-fonts`).
- AUR: `ttf-rubik-vf`, `ttf-ms-fonts`, `otf-apple-sf-pro`.
- Verified `fc-match`: `Rubik` → `Rubik%5Bwght%5D.ttf`, `Arial` → `Arial.TTF`,
  `JetBrainsMono Nerd Font` → `JetBrainsMonoNerdFont-Regular.ttf`,
  `SF Pro Text` → `SF-Pro-Text-Regular.otf`,
  `SF Pro Display` → `SF-Pro-Display-Regular.otf`.
- Orphan check: `pacman -Qdt` → none.
