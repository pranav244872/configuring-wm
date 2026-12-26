import QtQuick
import QtQuick.Shapes

// Directional top-to-bottom specular frosted glass rim (macOS Tahoe).
Shape {
    id: rim

    property real radius: 16
    property real rimWidth: 1.0
    property color topColor: Theme.glassRimTop
    property color bottomColor: Theme.glassRimBottom

    preferredRendererType: Shape.CurveRenderer
    asynchronous: false

    readonly property real _half: rimWidth / 2
    readonly property real _x0: _half
    readonly property real _y0: _half
    readonly property real _w: Math.max(0, width - rimWidth)
    readonly property real _h: Math.max(0, height - rimWidth)
    readonly property real _r: Math.max(0, Math.min(radius - _half, _w / 2, _h / 2))

    ShapePath {
        fillColor: "transparent"
        strokeWidth: rim.rimWidth
        joinStyle: ShapePath.RoundJoin
        capStyle: ShapePath.RoundCap
        strokeGradient: LinearGradient {
            x1: 0; y1: 0
            x2: 0; y2: rim.height
            GradientStop { position: 0.0;  color: rim.topColor }
            GradientStop { position: 0.42; color: Qt.rgba(rim.topColor.r, rim.topColor.g, rim.topColor.b, rim.topColor.a * 0.42) }
            GradientStop { position: 1.0;  color: rim.bottomColor }
        }

        startX: rim._x0 + rim._r
        startY: rim._y0

        PathLine { x: rim._x0 + rim._w - rim._r; y: rim._y0 }
        PathArc {
            x: rim._x0 + rim._w; y: rim._y0 + rim._r
            radiusX: rim._r; radiusY: rim._r
            direction: PathArc.Clockwise
        }
        PathLine { x: rim._x0 + rim._w; y: rim._y0 + rim._h - rim._r }
        PathArc {
            x: rim._x0 + rim._w - rim._r; y: rim._y0 + rim._h
            radiusX: rim._r; radiusY: rim._r
            direction: PathArc.Clockwise
        }
        PathLine { x: rim._x0 + rim._r; y: rim._y0 + rim._h }
        PathArc {
            x: rim._x0; y: rim._y0 + rim._h - rim._r
            radiusX: rim._r; radiusY: rim._r
            direction: PathArc.Clockwise
        }
        PathLine { x: rim._x0; y: rim._y0 + rim._r }
        PathArc {
            x: rim._x0 + rim._r; y: rim._y0
            radiusX: rim._r; radiusY: rim._r
            direction: PathArc.Clockwise
        }
    }
}
