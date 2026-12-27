# 12 — Quickshell SVG Icons & Anti-Aliasing

Notes on how Quickshell renders crisp small UI icons (`14–20px`) on `1×` and
HiDPI displays, why chopping/pixelation happened, and the working fix in
`modules/topbar/StatusIcons.qml` and `modules/topbar/PowerIcon.qml`.

## Why SVGs Look Chopped or Pixelated

1. **`VectorImage` defaults to `NoResize`:** Placing a `16×16` or `24×24` SVG
   (for example `notch/log-out.svg` or `dropdown/*.svg`) inside a `14×14`
   `VectorImage` without `PreserveAspectFit` clips the right and bottom edges.
2. **`layer.samples: 16` falls back to `0×` MSAA:** Most Linux Mesa/Intel FBOs
   cap MSAA at `4` or `8` samples; requesting `16` causes Qt to fall back to `0`
   samples (jagged stair-stepping).
3. **Supersampling without mipmaps:** Rendering an offscreen `layer.textureSize`
   at `2×–3×` without `layer.mipmap: true` drops texels during bilinear
   downsampling, making thin strokes shimmer or break apart.
4. **`MultiEffect` tinting traps:**
   - **Direct `colorization: 1.0`** preserves `#ffffff` luminance (`L = 1.0`),
     so dark (`#141416`) or amber (`#FF9F0A`) `colorizationColor` stays white;
     `brightness: 1.0` adds white on top and bloats semi-transparent edges.
   - **Hidden `Image` as `maskSource` without `layer.enabled: true`** supplies
     no valid texture, rendering solid color squares.
   - **Mask threshold extremes:** `maskThresholdMin: 0.0` + `maskSpreadAtMin: 0.0`
     turns every `alpha > 0` pixel opaque (chunky blocks); `(0.0, 1.0)` pulls
     `alpha = 0` inside the ramp (solid squares); `(0.15, 0.14)` expands thin
     strokes outward.

## Verified Working Pipeline (`StatusIcons.qml`)

Rasterize with Qt's SVG `Image` at `2×` DPR with mipmaps enabled, then mask a
solid color `Rectangle`:

```qml
Image {
    id: svgImg
    visible: false
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    asynchronous: false
    sourceSize: Qt.size(
        Math.max(32, Math.ceil(icon.width * 2 * Math.max(1, Screen.devicePixelRatio))),
        Math.max(32, Math.ceil(icon.height * 2 * Math.max(1, Screen.devicePixelRatio)))
    )
    layer.enabled: true
    layer.smooth: true
    layer.mipmap: true
    layer.textureSize: svgImg.sourceSize
}

MultiEffect {
    anchors.fill: svgImg
    source: tintSrc          // Rectangle { color: icon.strokeColor; layer.enabled: true }
    maskEnabled: true
    maskSource: svgImg
    maskThresholdMin: 0.45
    maskSpreadAtMin: 0.45
}
```

- `PowerIcon.qml` wraps `StatusIcons` directly so TopBar, Control Center,
  Session Menu, and Lock Screen share one path.
- Custom icons under `assets/icons/custom/` (`night-light.svg`, `focus.svg`,
  `power-*.svg`) use explicit `viewBox="0 0 24 24"`, ≥2px inset padding, and
  explicit `#fff` strokes/fills (avoiding CSS `currentColor` quirks in
  `QSvgRenderer`).

## Known Trap: `quickshell` Qt Version Mismatch

- If `qt6-base` updates (e.g. `6.12.0` -> `6.12.1`) without rebuilding
  `quickshell` (`pacman -Qi quickshell`), IPC restarts/teardown (`qs kill`) can
  trigger Qt ABI crash dialogs. Rebuild `quickshell` against the current Qt6
  when upgrading Qt.
