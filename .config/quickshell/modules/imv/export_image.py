#!/usr/bin/env python3
import json
import math
import os
import subprocess
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps


def load_font(size_px: int):
    candidates = [
        "/usr/share/fonts/TTF/SF-Pro-Text-Semibold.otf",
        "/usr/share/fonts/OTF/SF-Pro-Text-Semibold.otf",
        "/usr/share/fonts/TTF/Inter-SemiBold.ttf",
        "/usr/share/fonts/TTF/Rubik-SemiBold.ttf",
        "/usr/share/fonts/noto/NotoSans-SemiBold.ttf",
        "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
    ]
    for pattern in ("SF Pro Text:weight=demibold", "Rubik:weight=demibold", "sans-serif:weight=bold"):
        try:
            out = subprocess.run(
                ["fc-match", "-f", "%{file}", pattern],
                capture_output=True, text=True, check=False, timeout=1.5
            ).stdout.strip()
            if out and os.path.exists(out):
                candidates.insert(0, out)
                break
        except Exception:
            pass

    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, max(12, size_px))
            except OSError:
                pass
    return ImageFont.load_default()


def draw_arrow(draw: ImageDraw.ImageDraw, x1, y1, x2, y2, color, width):
    draw.line([(x1, y1), (x2, y2)], fill=color, width=width)
    angle = math.atan2(y2 - y1, x2 - x1)
    head = max(14, width * 4.2)
    a1 = angle + math.pi * 0.82
    a2 = angle - math.pi * 0.82
    p1 = (x2 + head * math.cos(a1), y2 + head * math.sin(a1))
    p2 = (x2 + head * math.cos(a2), y2 + head * math.sin(a2))
    draw.polygon([(x2, y2), p1, p2], fill=color)


def main():
    if len(sys.argv) < 2:
        print("missing payload", file=sys.stderr)
        sys.exit(1)

    payload = json.loads(sys.argv[1])
    src = Path(payload["source"])
    mode = payload.get("mode", "copy")  # "copy" | "replace"
    rot = int(payload.get("rotation", 0)) % 360
    flip_h = bool(payload.get("flipH", False))
    crop = payload.get("crop")  # None or {x, y, w, h} in [0..1]
    strokes = payload.get("strokes", [])
    texts = payload.get("texts", [])

    if src.suffix.lower() == ".svg":
        print("Vector SVG export is not supported; annotate a PNG/JPEG copy.", file=sys.stderr)
        sys.exit(2)

    img = Image.open(src)
    img = ImageOps.exif_transpose(img)
    orig_format = img.format or "PNG"
    has_alpha = img.mode in ("RGBA", "LA", "P")
    base = img.convert("RGBA")

    # 1. Rotate (PIL rotates CCW, UI rotation is CW)
    if rot:
        base = base.rotate(-rot, expand=True)
    if flip_h:
        base = ImageOps.mirror(base)

    # 2. Draw annotations in current rotated/flipped full-res coordinate space
    w, h = base.size
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    scale_ref = max(w, h)

    for s in strokes:
        tool = s.get("tool", "pen")
        color = s.get("color", "#FF375F")
        lw = max(2, int(round(s.get("width", 0.004) * scale_ref)))
        pts = [(p["x"] * w, p["y"] * h) for p in s.get("points", [])]
        if len(pts) < 2:
            continue
        if tool == "pen":
            draw.line(pts, fill=color, width=lw, joint="curve")
        elif tool == "rect":
            x0, y0 = pts[0]
            x1, y1 = pts[-1]
            draw.rectangle([min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)], outline=color, width=lw)
        elif tool == "arrow":
            x0, y0 = pts[0]
            x1, y1 = pts[-1]
            draw_arrow(draw, x0, y0, x1, y1, color, lw)

    for t in texts:
        txt = t.get("text", "").strip()
        if not txt:
            continue
        tx = t["x"] * w
        ty = t["y"] * h
        color = t.get("color", "#FFFFFF")
        fsize = max(14, int(round(t.get("size", 0.032) * scale_ref)))
        font = load_font(fsize)
        bbox = draw.textbbox((tx, ty), txt, font=font)
        pad = max(6, fsize // 4)
        draw.rounded_rectangle(
            [bbox[0] - pad, bbox[1] - pad // 2, bbox[2] + pad, bbox[3] + pad // 2],
            radius=max(6, fsize // 3),
            fill=(18, 18, 22, 185),
        )
        draw.text((tx, ty), txt, fill=color, font=font)

    out = Image.alpha_composite(base, overlay)

    # 3. Apply crop last (matches UI crop rectangle over current view)
    if crop and crop.get("w", 0) > 0.01 and crop.get("h", 0) > 0.01:
        cx0 = max(0, min(w - 1, int(round(crop["x"] * w))))
        cy0 = max(0, min(h - 1, int(round(crop["y"] * h))))
        cx1 = max(cx0 + 1, min(w, int(round((crop["x"] + crop["w"]) * w))))
        cy1 = max(cy0 + 1, min(h, int(round((crop["y"] + crop["h"]) * h))))
        out = out.crop((cx0, cy0, cx1, cy1))

    # 4. Determine destination path
    if mode == "replace":
        dest = src
    else:
        stem, ext = src.stem, src.suffix or ".png"
        idx = 1
        dest = src.with_name(f"{stem}_edited{ext}")
        while dest.exists():
            idx += 1
            dest = src.with_name(f"{stem}_edited_{idx}{ext}")

    save_kwargs = {}
    ext_lower = dest.suffix.lower()
    if ext_lower in (".jpg", ".jpeg"):
        out = out.convert("RGB")
        orig_format = "JPEG"
        save_kwargs["quality"] = 95
        save_kwargs["subsampling"] = 0
    elif ext_lower == ".webp":
        orig_format = "WEBP"
        save_kwargs["quality"] = 95
    elif ext_lower == ".avif":
        orig_format = "AVIF"
    elif not has_alpha and ext_lower == ".bmp":
        out = out.convert("RGB")

    tmp = dest.with_name(f".{dest.name}.tmp")
    out.save(tmp, format=orig_format, **save_kwargs)
    os.replace(tmp, dest)
    print(str(dest))


if __name__ == "__main__":
    main()
