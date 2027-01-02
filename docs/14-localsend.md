# 14 — LocalSend (`localgo-bin` + Quickshell Window)

Date: 2026-12-31 · LocalSend v2.2 via `localgo-bin` (`0.7.0-1`, zero runtime deps)

## Packages

- **`localgo-bin`** (AUR, prebuilt Go binary, ~12.8 MiB installed, 0 deps):
  ```sh
  paru -S localgo-bin
  ```
- Already installed: `wl-clipboard` (clipboard auto-copy for incoming text),
  `zenity` (multi-file picker), `xdg-utils` (`xdg-open` for Downloads folder).
- Remove `localgo-bin-debug` if `makepkg` creates one.

## Files

| Path | Role |
|---|---|
| `.config/quickshell/modules/localsend/LocalSendService.qml` | Manual `localgo serve --ipc --dir ~/Downloads` controller, REST/SSE IPC client, peer merge, NDJSON sender, history reader |
| `.config/quickshell/modules/localsend/LocalSendWindow.qml` | Floating macOS Tahoe `LocalSend` window (`740×540`), IPC target `localgo`, keyboard shortcuts |
| `.config/quickshell/assets/icons/custom/{folder,send,clipboard,laptop,download,nearby-share}.svg` | Crisp single-color UI icons registered in `StatusIcons.qml` |
| `.local/share/applications/localsend.desktop` | Spotlight Launcher entry (`Exec=qs ipc call localgo open`) |
| `.config/quickshell/assets/icons/custom/nearby-devices.svg` | Offline device illustration |
| `.local/share/icons/hicolor/scalable/apps/localsend-localgo.svg` | Rounded-square app icon |
| `.config/hypr/modules/windowrules.lua` | Centered floating rules for `LocalSend` and `xdg-desktop-portal-gtk` / `zenity` |

## Design & Behavior

- **Manual start/stop:** No systemd user service is enabled on login (`0` idle RAM).
  Clicking **Start Receiving** runs `localgo serve --port 53317 --ipc --dir ~/Downloads`;
  clicking **Stop** terminates it cleanly. If started externally with `--ipc`,
  the UI attaches to `~/.cache/localgo/ipc.sock` automatically.
- **Always asks + clipboard auto-copy:** Neither `--auto-accept` nor
  `--no-clipboard` is passed, so incoming files wait for **Accept** / **Decline**
  and incoming text copies to the Wayland clipboard via `wl-clipboard`.
- **Notifications when hidden:** Incoming `transfer_pending` SSE events post
  directly to `NotificationService` (Dynamic Island, no `notify-send` needed).
- **Shortcuts:** `Ctrl+O` send files, `Ctrl+Shift+V` send clipboard text,
  `Ctrl+R` rescan peers, `Escape` hide IP bar / close window.
- **IPC:** `qs ipc call localgo {open,close,toggle,isOpen,start,stop,sendFile}`.

## Known `localgo` Traps Handled

- Pass `--port 53317` explicitly to `localgo serve` (without it `localgo` bound
  an ephemeral port like `43077`, breaking standard LocalSend discovery).
- Use `localgo discover --timeout 4 --quiet --json` (without `--quiet`, `localgo`
  prints spinner/header lines before the JSON block) and auto-run it on start.
- Use `--to <alias>` by default (never auto-fall back to `--ip`, which posts
  HTTP against HTTPS phone listeners). Direct IP stays an explicit manual input.
- `localgo send` can exit `0` on failure; `LocalSendService` parses NDJSON
  `{"type":"error"}` events on stdout plus stderr.
- `zenity` uses `xdg-desktop-portal-gtk` under GTK 4, so both classes are floated
  and centered in `windowrules.lua`.
