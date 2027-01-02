# 12 — Quickshell SVG Icons & Anti-Aliasing

Notes on how Quickshell renders crisp small UI icons (`14–20px`) on `1×` and
HiDPI displays, why chopping/pixelation happened, and the Quickintosh-style
`ShaderEffect` pipeline used in `modules/topbar/StatusIcons.qml` and
`modules/topbar/PowerIcon.qml`.

## Why SVGs Looked Chopped or Pixelated

1. **`VectorImage` defaults to `NoResize`:** Placing a `16×16` or `24×24` SVG
   (for example `notch/log-out.svg` or `dropdown/*.svg`) inside a `14×14`
   `VectorImage` without `PreserveAspectFit` clips the right and bottom edges.
2. **`layer.samples: 16` falls back to `0×` MSAA:** Most Linux Mesa/Intel FBOs
   cap MSAA at `4` or `8` samples; requesting `16` causes Qt to fall back to `0`
   samples (hard stair-stepping).
3. **Supersampling without mipmaps:** Downsampling a `2×–4×` offscreen texture
   without `layer.mipmap: true` skips texels via bilinear filtering, making
   thin strokes shimmer or break apart.
4. **Why `MultiEffect` tinting degrades small icons:**
   - **Direct `colorization: 1.0`** preserves `#ffffff` luminance (`L = 1.0`),
     so dark (`#141416`) or amber (`#FF9F0A`) `colorizationColor` stays white;
     `brightness: 1.0` washes out dark inks and blooms edge alpha.
   - **Alpha masking (`maskThresholdMin` / `maskSpreadAtMin`)** distorts the
     anti-aliased edge ramp: `0.0` turns faint pixels into blocky edges, and
     `0.45–0.5` clips `< 45%` edge opacity and inner `opacity="0.35"` strokes.

## Verified Quickintosh Pipeline (`StatusIcons.qml` + `icon-tint`)

Rasterize SVGs at `256×256` with `mipmap: true` into a `4×` DPR mipmapped
layer, and tint solely via alpha (`vec4(tint.rgb * a, a)`) in
`icon-tint.vert.qsb` + `icon-tint.frag.qsb`:

```qml
Image {
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    sourceSize: Qt.size(256, 256)
    smooth: true
    mipmap: true
    layer.enabled: visible
    layer.smooth: true
    layer.mipmap: true
    layer.textureSize: Qt.size(
        Math.max(48, Math.ceil(icon.width * Math.max(1, Screen.devicePixelRatio) * 4)),
        Math.max(48, Math.ceil(icon.height * Math.max(1, Screen.devicePixelRatio) * 4))
    )
    layer.effect: ShaderEffect {
        property var source
        property color tint: icon.strokeColor
        vertexShader: Qt.resolvedUrl("icon-tint.vert.qsb")
        fragmentShader: Qt.resolvedUrl("icon-tint.frag.qsb")
    }
}
```

- `PowerIcon.qml` wraps `StatusIcons` so TopBar, Control Center, Session Menu,
  and Lock Screen share one path.
- Custom `24×24` SVGs in `assets/icons/custom/` (`night-light.svg`, `focus.svg`,
  `power-*.svg`) use explicit `viewBox="0 0 24 24"`, ≥2px inset padding, and
  explicit `#fff` fills/strokes.
- Recompiling `.frag`/`.vert` shaders uses `/usr/lib/qt6/bin/qsb` from
  `qt6-shadertools` (`--glsl "100 es,120,150" --hlsl 50 --msl 12`); precompiled
  `.qsb` files are committed so `qt6-shadertools` is not needed at runtime.
  Always pair `vertexShader` + `fragmentShader` on `layer.effect` so
  `qt_TexCoord0` interface locations match on desktop OpenGL.

## Known Traps

- **`pkill -x qs` misses `/usr/bin/quickshell`:** `qs` spawns `quickshell` as
  a child; restart cleanly or kill `quickshell` when reloading newly added
  `.qsb` assets.
- **`quickshell` Qt version mismatch:** Rebuilding `quickshell` after `qt6-base`
  minor upgrades avoids teardown crashes on `qs kill`.

## Battery and VPN indicators

The top bar and Battery pane share `BatteryGauge.qml`. It uses the existing
BatteryWatch singleton and UPower display device. A 24-unit shell, cap and
status marks use the same tint shaders as the other icons. The bar uses the same black or white ink as its neighboring icons.
For a full battery at 95% or above, the check is cut out of a single solid
SVG and centered on the body, excluding the terminal. Other levels use a
proportional fill. A bolt indicates charging, a plug indicates paused charging
and an exclamation mark indicates critical charge. The icon stays hidden
until UPower reports a present battery. Hover for the level, state and
time estimate when available. Click to open Battery settings.

The 15px VPN shield uses a transparent padlock cutout for contrast against
light and dark backgrounds. See [VPN settings](15-vpn-wireguard.md).


Control Center uses the native Quickshell PowerProfiles service. Its power
mode selector shares the leaf, scales and speedometer SVGs with Battery settings.
Performance appears when the system reports support for that mode.
