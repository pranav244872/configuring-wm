import QtQuick
import ".."

// Crisp vector Canvas glyphs for macOS-styled ImageViewer toolbar & markup dock.
Canvas {
    id: icon

    // "zoomOut" | "zoomIn" | "fit" | "rotate" | "flip" | "pan" | "crop" | "pen" | "arrow" | "rect" | "text" | "undo" | "reset" | "copy" | "save"
    property string kind: "pan"
    property color strokeColor: Theme.textPrimary

    implicitWidth: 16
    implicitHeight: 16
    antialiasing: true

    onKindChanged: requestPaint()
    onStrokeColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width, h = height, s = Math.min(w, h);
        const lw = Math.max(1.3, s * 0.095);
        ctx.strokeStyle = strokeColor;
        ctx.fillStyle = strokeColor;
        ctx.lineWidth = lw;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        if (kind === "zoomOut" || kind === "zoomIn") {
            const cx = w * 0.43, cy = h * 0.43, r = s * 0.25;
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(cx + r * 0.72, cy + r * 0.72);
            ctx.lineTo(w * 0.83, h * 0.83);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(cx - r * 0.48, cy);
            ctx.lineTo(cx + r * 0.48, cy);
            if (kind === "zoomIn") {
                ctx.moveTo(cx, cy - r * 0.48);
                ctx.lineTo(cx, cy + r * 0.48);
            }
            ctx.stroke();
            return;
        }

        if (kind === "fit") {
            const a = 0.20, b = 0.80, d = 0.18;
            ctx.beginPath();
            ctx.moveTo(w * a, h * (a + d)); ctx.lineTo(w * a, h * a); ctx.lineTo(w * (a + d), h * a);
            ctx.moveTo(w * (b - d), h * a); ctx.lineTo(w * b, h * a); ctx.lineTo(w * b, h * (a + d));
            ctx.moveTo(w * b, h * (b - d)); ctx.lineTo(w * b, h * b); ctx.lineTo(w * (b - d), h * b);
            ctx.moveTo(w * (a + d), h * b); ctx.lineTo(w * a, h * b); ctx.lineTo(w * a, h * (b - d));
            ctx.stroke();
            return;
        }

        if (kind === "rotate") {
            const r = s * 0.29, cx = w * 0.50, cy = h * 0.52;
            const endA = -Math.PI * 0.16;
            ctx.beginPath();
            ctx.arc(cx, cy, r, Math.PI * 0.35, endA, false);
            ctx.stroke();
            const tx = cx + Math.cos(endA) * r;
            const ty = cy + Math.sin(endA) * r;
            ctx.beginPath();
            ctx.moveTo(tx - s * 0.17, ty + s * 0.01);
            ctx.lineTo(tx + s * 0.01, ty + s * 0.02);
            ctx.lineTo(tx + s * 0.00, ty - s * 0.16);
            ctx.stroke();
            return;
        }

        if (kind === "flip") {
            ctx.beginPath();
            ctx.moveTo(w * 0.50, h * 0.16);
            ctx.lineTo(w * 0.50, h * 0.84);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.38, h * 0.26);
            ctx.lineTo(w * 0.15, h * 0.50);
            ctx.lineTo(w * 0.38, h * 0.74);
            ctx.closePath();
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.62, h * 0.26);
            ctx.lineTo(w * 0.85, h * 0.50);
            ctx.lineTo(w * 0.62, h * 0.74);
            ctx.closePath();
            ctx.fill();
            return;
        }

        if (kind === "pan") {
            ctx.beginPath();
            ctx.moveTo(w * 0.50, h * 0.16); ctx.lineTo(w * 0.50, h * 0.84);
            ctx.moveTo(w * 0.16, h * 0.50); ctx.lineTo(w * 0.84, h * 0.50);
            // 4 arrowheads
            ctx.moveTo(w * 0.39, h * 0.27); ctx.lineTo(w * 0.50, h * 0.16); ctx.lineTo(w * 0.61, h * 0.27);
            ctx.moveTo(w * 0.39, h * 0.73); ctx.lineTo(w * 0.50, h * 0.84); ctx.lineTo(w * 0.61, h * 0.73);
            ctx.moveTo(w * 0.27, h * 0.39); ctx.lineTo(w * 0.16, h * 0.50); ctx.lineTo(w * 0.27, h * 0.61);
            ctx.moveTo(w * 0.73, h * 0.39); ctx.lineTo(w * 0.84, h * 0.50); ctx.lineTo(w * 0.73, h * 0.61);
            ctx.stroke();
            return;
        }

        if (kind === "crop") {
            ctx.beginPath();
            ctx.moveTo(w * 0.30, h * 0.16); ctx.lineTo(w * 0.30, h * 0.70); ctx.lineTo(w * 0.84, h * 0.70);
            ctx.moveTo(w * 0.16, h * 0.30); ctx.lineTo(w * 0.70, h * 0.30); ctx.lineTo(w * 0.70, h * 0.84);
            ctx.stroke();
            return;
        }

        if (kind === "pen") {
            ctx.beginPath();
            ctx.moveTo(w * 0.22, h * 0.78);
            ctx.lineTo(w * 0.28, h * 0.58);
            ctx.lineTo(w * 0.68, h * 0.18);
            ctx.lineTo(w * 0.82, h * 0.32);
            ctx.lineTo(w * 0.42, h * 0.72);
            ctx.closePath();
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.58, h * 0.28);
            ctx.lineTo(w * 0.72, h * 0.42);
            ctx.stroke();
            return;
        }

        if (kind === "arrow") {
            ctx.beginPath();
            ctx.moveTo(w * 0.22, h * 0.78); ctx.lineTo(w * 0.78, h * 0.22);
            ctx.moveTo(w * 0.48, h * 0.22); ctx.lineTo(w * 0.78, h * 0.22); ctx.lineTo(w * 0.78, h * 0.52);
            ctx.stroke();
            return;
        }

        if (kind === "rect") {
            ctx.beginPath();
            ctx.roundedRect(w * 0.20, h * 0.24, w * 0.60, h * 0.52, s * 0.08, s * 0.08);
            ctx.stroke();
            return;
        }

        if (kind === "text") {
            ctx.beginPath();
            ctx.moveTo(w * 0.22, h * 0.24); ctx.lineTo(w * 0.78, h * 0.24);
            ctx.moveTo(w * 0.22, h * 0.24); ctx.lineTo(w * 0.22, h * 0.32);
            ctx.moveTo(w * 0.78, h * 0.24); ctx.lineTo(w * 0.78, h * 0.32);
            ctx.moveTo(w * 0.50, h * 0.24); ctx.lineTo(w * 0.50, h * 0.78);
            ctx.moveTo(w * 0.38, h * 0.78); ctx.lineTo(w * 0.62, h * 0.78);
            ctx.stroke();
            return;
        }

        if (kind === "undo") {
            ctx.beginPath();
            ctx.moveTo(w * 0.36, h * 0.24);
            ctx.lineTo(w * 0.18, h * 0.42);
            ctx.lineTo(w * 0.36, h * 0.60);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.20, h * 0.42);
            ctx.lineTo(w * 0.60, h * 0.42);
            ctx.arc(w * 0.60, h * 0.60, s * 0.18, -Math.PI / 2, Math.PI / 2, false);
            ctx.lineTo(w * 0.42, h * 0.78);
            ctx.stroke();
            return;
        }

        if (kind === "reset") {
            const r = s * 0.29, cx = w * 0.50, cy = h * 0.52;
            const endA = Math.PI * 1.16;
            ctx.beginPath();
            ctx.arc(cx, cy, r, Math.PI * 0.65, endA, true);
            ctx.stroke();
            const tx = cx + Math.cos(endA) * r;
            const ty = cy + Math.sin(endA) * r;
            ctx.beginPath();
            ctx.moveTo(tx + s * 0.17, ty + s * 0.01);
            ctx.lineTo(tx - s * 0.01, ty + s * 0.02);
            ctx.lineTo(tx - s * 0.00, ty - s * 0.16);
            ctx.stroke();
            return;
        }

        if (kind === "copy") {
            ctx.beginPath();
            ctx.roundedRect(w * 0.34, h * 0.30, w * 0.48, h * 0.54, s * 0.10, s * 0.10);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.64, h * 0.22);
            ctx.lineTo(w * 0.24, h * 0.22);
            ctx.quadraticCurveTo(w * 0.18, h * 0.22, w * 0.18, h * 0.28);
            ctx.lineTo(w * 0.18, h * 0.66);
            ctx.stroke();
            return;
        }

        if (kind === "save") {
            ctx.beginPath();
            ctx.moveTo(w * 0.50, h * 0.18); ctx.lineTo(w * 0.50, h * 0.64);
            ctx.moveTo(w * 0.32, h * 0.48); ctx.lineTo(w * 0.50, h * 0.66); ctx.lineTo(w * 0.68, h * 0.48);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.18, h * 0.66); ctx.lineTo(w * 0.18, h * 0.82); ctx.lineTo(w * 0.82, h * 0.82); ctx.lineTo(w * 0.82, h * 0.66);
            ctx.stroke();
        }
    }
}
