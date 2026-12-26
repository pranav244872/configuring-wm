import QtQuick

// Monoline magnifying glass inspired by SF Symbols.
Canvas {
    id: icon
    property color strokeColor: "#98989D"
    property real strokeWidth: 1.8

    width: 18
    height: 18
    antialiasing: true
    onStrokeColorChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.strokeStyle = strokeColor;
        ctx.lineWidth = strokeWidth;
        ctx.lineCap = "round";

        const cx = width * 0.43;
        const cy = height * 0.43;
        const r = Math.min(width, height) * 0.30;

        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, Math.PI * 2);
        ctx.stroke();

        ctx.beginPath();
        ctx.moveTo(cx + r * 0.72, cy + r * 0.72);
        ctx.lineTo(width * 0.87, height * 0.87);
        ctx.stroke();
    }
}
