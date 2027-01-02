import QtQuick
import ".."

// macOS Tahoe 36x20 pill switch (140ms thumb slide, Theme.accent when active).
Item {
    id: toggle

    property bool checked: false
    property bool busy: false
    signal toggled(bool nextValue)

    implicitWidth: 36
    implicitHeight: 20
    width: 36
    height: 20
    opacity: enabled && !busy ? 1.0 : 0.55

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: toggle.checked ? "#3189fa" : Qt.rgba(1, 1, 1, 0.21)
        border.width: 1
        border.color: "#19ffffff"
        Behavior on color { enabled: toggle.visible; ColorAnimation { duration: 140 } }

        Rectangle {
            width: 16
            height: 16
            radius: 8
            y: 2
            x: toggle.checked ? 18 : 2
            color: "#FFFFFF"
            border.width: toggle.checked ? 1 : 0
            border.color: Qt.rgba(0, 0, 0, 0.14)
            Behavior on x {
                enabled: toggle.visible
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.spatialCurve
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: toggle.enabled && !toggle.busy
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: toggle.toggled(!toggle.checked)
    }
}
