import QtQuick
import QtQuick.Shapes
import ".."
import "../topbar"

// Shared macOS Tahoe liquid-glass slider built with Shape.CurveRenderer for subpixel pill crispness.
Item {
    id: slider

    required property real value
    property real minRatio: 0.0
    property string minIcon: "volumeLow"
    property string maxIcon: "volume"
    property bool muted: false
    property bool mic: false
    property bool showEndpoints: true
    property bool showMinEndpoint: true

    signal moved(real newValue)
    signal released()
    signal scrolled(int deltaY, bool fine)

    implicitHeight: 24

    readonly property real ratio: Math.max(0, Math.min(1, (value - minRatio) / Math.max(0.0001, 1.0 - minRatio)))
    property real handleW: sliderMouse.pressed ? 31 : 26
    property real handleH: sliderMouse.pressed ? 21 : 18

    Behavior on handleW {
        NumberAnimation {
            duration: 120
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.effectsCurve
        }
    }
    Behavior on handleH {
        NumberAnimation {
            duration: 120
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.effectsCurve
        }
    }

    function ratioFromX(x) {
        const left = trackWrap.x;
        const span = Math.max(1, trackWrap.width);
        const unit = Math.max(0, Math.min(1, (x - left) / span));
        return minRatio + unit * (1.0 - minRatio);
    }

    // Minimal stroked microphone glyph for input sliders.
    component MicGlyph: Canvas {
        id: micCanvas
        property color ink: Theme.textSecondary
        antialiasing: true
        onInkChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height, cx = w * 0.5;
            ctx.strokeStyle = ink;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.lineWidth = Math.max(1.25, Math.min(w, h) * 0.105);
            const r = w * 0.21, top = h * 0.06, bodyH = h * 0.56;
            ctx.beginPath();
            ctx.moveTo(cx - r, top + r);
            ctx.arc(cx, top + r, r, Math.PI, 2 * Math.PI);
            ctx.lineTo(cx + r, top + bodyH - r);
            ctx.arc(cx, top + bodyH - r, r, 0, Math.PI);
            ctx.closePath();
            ctx.stroke();
            const cradleR = w * 0.33, cradleY = h * 0.49;
            ctx.beginPath();
            ctx.arc(cx, cradleY, cradleR, 0, Math.PI);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(cx, cradleY + cradleR);
            ctx.lineTo(cx, h * 0.89);
            ctx.moveTo(cx - w * 0.2, h * 0.89);
            ctx.lineTo(cx + w * 0.2, h * 0.89);
            ctx.stroke();
        }
    }

    Item {
        id: leftEndpoint
        visible: slider.showEndpoints && slider.showMinEndpoint
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: (slider.showEndpoints && slider.showMinEndpoint) ? 14 : 0
        height: 24

        StatusIcons {
            visible: slider.showEndpoints && slider.showMinEndpoint && !slider.mic
            anchors.centerIn: parent
            width: 13
            height: 13
            kind: slider.minIcon
            level: 0.25
            strokeColor: Theme.textSecondary
        }

        MicGlyph {
            visible: slider.showEndpoints && slider.showMinEndpoint && slider.mic
            anchors.centerIn: parent
            width: 12
            height: 14
            ink: Theme.textSecondary
        }
    }

    Item {
        id: rightEndpoint
        visible: slider.showEndpoints
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: slider.showEndpoints ? 15 : 0
        height: 24

        StatusIcons {
            visible: slider.showEndpoints && !slider.mic
            anchors.centerIn: parent
            width: 14
            height: 14
            kind: slider.maxIcon
            level: 1.0
            strokeColor: Theme.textSecondary
        }

        MicGlyph {
            visible: slider.showEndpoints && slider.mic
            anchors.centerIn: parent
            width: 14
            height: 16
            ink: Theme.textSecondary
        }
    }

    Item {
        id: trackWrap
        anchors.left: (slider.showEndpoints && slider.showMinEndpoint) ? leftEndpoint.right : parent.left
        anchors.leftMargin: (slider.showEndpoints && slider.showMinEndpoint) ? 10 : 0
        anchors.right: slider.showEndpoints ? rightEndpoint.left : parent.right
        anchors.rightMargin: slider.showEndpoints ? 10 : 0
        anchors.verticalCenter: parent.verticalCenter
        height: 24

        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 6
            radius: 3
            color: Theme.sliderTrack
            border.width: 1
            border.color: Theme.sliderTrackBorder

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(parent.width, slider.ratio * parent.width))
                radius: 3
                color: slider.muted ? Theme.pillInactiveBg : Theme.sliderFill

                Behavior on width {
                    enabled: !sliderMouse.pressed
                    NumberAnimation {
                        duration: 110
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.effectsCurve
                    }
                }

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    height: 1
                    radius: 1
                    color: "#55ffffff"
                }
            }
        }

        Item {
            id: knobWrap
            width: slider.handleW
            height: slider.handleH
            x: Math.max(0, Math.min(parent.width - width, slider.ratio * (parent.width - width)))
            anchors.verticalCenter: parent.verticalCenter

            readonly property real r: height / 2
            readonly property real innerR: Math.max(0, (height - 1) / 2)

            Shape {
                x: 0
                y: 1.5
                width: knobWrap.width
                height: knobWrap.height
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: Qt.rgba(0, 0, 0, 0.30)
                    strokeWidth: -1
                    startX: knobWrap.r; startY: 0
                    PathLine { x: knobWrap.width - knobWrap.r; y: 0 }
                    PathArc { x: knobWrap.width; y: knobWrap.r; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                    PathArc { x: knobWrap.width - knobWrap.r; y: knobWrap.height; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                    PathLine { x: knobWrap.r; y: knobWrap.height }
                    PathArc { x: 0; y: knobWrap.r; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                    PathArc { x: knobWrap.r; y: 0; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: sliderMouse.pressed ? Qt.rgba(1, 1, 1, 0.55) : "#F2F2F7"
                    strokeWidth: 1
                    strokeColor: Qt.rgba(1, 1, 1, sliderMouse.pressed ? 0.85 : 0.72)
                    startX: 0.5 + knobWrap.innerR; startY: 0.5
                    PathLine { x: knobWrap.width - 0.5 - knobWrap.innerR; y: 0.5 }
                    PathArc { x: knobWrap.width - 0.5; y: 0.5 + knobWrap.innerR; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }
                    PathArc { x: knobWrap.width - 0.5 - knobWrap.innerR; y: knobWrap.height - 0.5; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }
                    PathLine { x: 0.5 + knobWrap.innerR; y: knobWrap.height - 0.5 }
                    PathArc { x: 0.5; y: 0.5 + knobWrap.innerR; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }
                    PathArc { x: 0.5 + knobWrap.innerR; y: 0.5; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }

                    Behavior on fillColor { ColorAnimation { duration: 110 } }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeWidth: 1
                    capStyle: ShapePath.RoundCap
                    strokeColor: Qt.rgba(1, 1, 1, sliderMouse.pressed ? 0.95 : 0.92)
                    startX: knobWrap.height / 2
                    startY: 1.0
                    PathLine {
                        x: Math.max(knobWrap.height / 2, knobWrap.width - knobWrap.height / 2)
                        y: 1.0
                    }
                }
            }
        }
    }

    MouseArea {
        id: sliderMouse
        anchors.fill: parent
        anchors.topMargin: -4
        anchors.bottomMargin: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: (e) => slider.moved(slider.ratioFromX(e.x))
        onPositionChanged: (e) => { if (pressed) slider.moved(slider.ratioFromX(e.x)); }
        onReleased: slider.released()
        onWheel: (e) => {
            e.accepted = true;
            const dy = e.angleDelta.y !== 0 ? e.angleDelta.y : e.pixelDelta.y;
            slider.scrolled(dy, (e.modifiers & Qt.AltModifier) !== 0);
        }
    }
}
