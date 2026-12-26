import QtQuick
import ".."

// Crisp vector Canvas glyphs for macOS-styled screenshot capture & markup controls.
Canvas {
    id: icon

    // "full" | "region" | "window" | "reselect" | "pen" | "text" | "width" | "undo" | "redo" | "clear" | "save" | "copy" | "close" | "resize"
    property string kind: "region"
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
        const w = width;
        const h = height;
        const s = Math.min(w, h);
        const lw = Math.max(1.3, s * 0.095);
        ctx.strokeStyle = strokeColor;
        ctx.fillStyle = strokeColor;
        ctx.lineWidth = lw;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        if (kind === "full") {
            ctx.beginPath();
            ctx.roundedRect(w * 0.14, h * 0.20, w * 0.72, h * 0.60, s * 0.12, s * 0.12);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.30, h * 0.44); ctx.lineTo(w * 0.30, h * 0.34); ctx.lineTo(w * 0.40, h * 0.34);
            ctx.moveTo(w * 0.70, h * 0.56); ctx.lineTo(w * 0.70, h * 0.66); ctx.lineTo(w * 0.60, h * 0.66);
            ctx.stroke();
            return;
        }

        if (kind === "region") {
            // Dashed selection corners
            const p1 = 0.16, p2 = 0.84, c = 0.18;
            ctx.beginPath();
            ctx.moveTo(w * p1, h * (p1 + c)); ctx.lineTo(w * p1, h * p1); ctx.lineTo(w * (p1 + c), h * p1);
            ctx.moveTo(w * (p2 - c), h * p1); ctx.lineTo(w * p2, h * p1); ctx.lineTo(w * p2, h * (p1 + c));
            ctx.moveTo(w * p2, h * (p2 - c)); ctx.lineTo(w * p2, h * p2); ctx.lineTo(w * (p2 - c), h * p2);
            ctx.moveTo(w * (p1 + c), h * p2); ctx.lineTo(w * p1, h * p2); ctx.lineTo(w * p1, h * (p2 - c));
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(w * 0.5, h * 0.5, s * 0.08, 0, Math.PI * 2);
            ctx.fill();
            return;
        }

        if (kind === "window") {
            ctx.beginPath();
            ctx.roundedRect(w * 0.14, h * 0.18, w * 0.72, h * 0.64, s * 0.12, s * 0.12);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.14, h * 0.36); ctx.lineTo(w * 0.86, h * 0.36);
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(w * 0.27, h * 0.27, s * 0.04, 0, Math.PI * 2);
            ctx.arc(w * 0.39, h * 0.27, s * 0.04, 0, Math.PI * 2);
            ctx.fill();
            return;
        }

        if (kind === "reselect") {
            ctx.beginPath();
            ctx.arc(w * 0.50, h * 0.50, s * 0.31, -Math.PI * 0.18, Math.PI * 1.48, false);
            ctx.stroke();
            const a = -Math.PI * 0.18;
            const tx = w * 0.50 + Math.cos(a) * s * 0.31;
            const ty = h * 0.50 + Math.sin(a) * s * 0.31;
            ctx.beginPath();
            ctx.moveTo(tx - s * 0.16, ty - s * 0.02);
            ctx.lineTo(tx + s * 0.02, ty + s * 0.02);
            ctx.lineTo(tx - s * 0.01, ty - s * 0.17);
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

        if (kind === "width") {
            ctx.lineCap = "round";
            ctx.lineWidth = Math.max(1.2, s * 0.08);
            ctx.beginPath(); ctx.moveTo(w * 0.18, h * 0.26); ctx.lineTo(w * 0.82, h * 0.26); ctx.stroke();
            ctx.lineWidth = Math.max(2.0, s * 0.14);
            ctx.beginPath(); ctx.moveTo(w * 0.18, h * 0.50); ctx.lineTo(w * 0.82, h * 0.50); ctx.stroke();
            ctx.lineWidth = Math.max(3.0, s * 0.21);
            ctx.beginPath(); ctx.moveTo(w * 0.20, h * 0.76); ctx.lineTo(w * 0.80, h * 0.76); ctx.stroke();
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

        if (kind === "redo") {
            ctx.beginPath();
            ctx.moveTo(w * 0.64, h * 0.24);
            ctx.lineTo(w * 0.82, h * 0.42);
            ctx.lineTo(w * 0.64, h * 0.60);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.80, h * 0.42);
            ctx.lineTo(w * 0.40, h * 0.42);
            ctx.arc(w * 0.40, h * 0.60, s * 0.18, -Math.PI / 2, Math.PI / 2, true);
            ctx.lineTo(w * 0.58, h * 0.78);
            ctx.stroke();
            return;
        }

        if (kind === "clear") {
            ctx.beginPath();
            ctx.moveTo(w * 0.20, h * 0.28); ctx.lineTo(w * 0.80, h * 0.28);
            ctx.moveTo(w * 0.38, h * 0.28); ctx.lineTo(w * 0.38, h * 0.18); ctx.lineTo(w * 0.62, h * 0.18); ctx.lineTo(w * 0.62, h * 0.28);
            ctx.moveTo(w * 0.28, h * 0.28); ctx.lineTo(w * 0.32, h * 0.82); ctx.lineTo(w * 0.68, h * 0.82); ctx.lineTo(w * 0.72, h * 0.28);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.44, h * 0.42); ctx.lineTo(w * 0.45, h * 0.68);
            ctx.moveTo(w * 0.56, h * 0.42); ctx.lineTo(w * 0.55, h * 0.68);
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

        if (kind === "close") {
            ctx.beginPath();
            ctx.moveTo(w * 0.28, h * 0.28); ctx.lineTo(w * 0.72, h * 0.72);
            ctx.moveTo(w * 0.72, h * 0.28); ctx.lineTo(w * 0.28, h * 0.72);
            ctx.stroke();
            return;
        }

        if (kind === "resize") {
            ctx.beginPath();
            ctx.moveTo(w * 0.32, h * 0.82); ctx.lineTo(w * 0.82, h * 0.32);
            ctx.moveTo(w * 0.58, h * 0.82); ctx.lineTo(w * 0.82, h * 0.58);
            ctx.stroke();
        }
    }
}
