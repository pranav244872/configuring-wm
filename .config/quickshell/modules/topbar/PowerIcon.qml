import QtQuick
import QtQuick.Effects
import QtQuick.VectorImage

// Local Quickintosh session menu SVG icons (rendered via CurveRenderer + MultiEffect).
Item {
    id: icon
    property string kind: "shutdown"
    property color strokeColor: "#F5F5F7"
    property real strokeWidth: 1.5

    width: 14
    height: 14

    readonly property string iconRelPath: {
        switch (kind) {
        case "lock":     return "dropdown/lock.svg";
        case "suspend":  return "dropdown/sleep.svg";
        case "reboot":   return "dropdown/reload.svg";
        case "shutdown": return "dropdown/power.svg";
        case "logout":   return "notch/log-out.svg";
        default:         return "dropdown/power.svg";
        }
    }

    VectorImage {
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/icons/" + icon.iconRelPath)
        preferredRendererType: VectorImage.CurveRenderer
        layer.enabled: true
        layer.samples: 16
        layer.smooth: true
        layer.textureSize: Qt.size(
            Math.max(16, Math.ceil(icon.width * 3 * Math.max(1, Screen.devicePixelRatio))),
            Math.max(16, Math.ceil(icon.height * 3 * Math.max(1, Screen.devicePixelRatio)))
        )
        layer.effect: MultiEffect {
            brightness: 1.0
            colorization: 1.0
            colorizationColor: icon.strokeColor
        }
    }
}
