import QtQuick
import "topbar"

Rectangle {
    id: button
    signal clicked()
    width: 12
    height: 12
    radius: 6
    color: mouse.pressed ? "#d14d45" : "#ff5f57"
    Accessible.role: Accessible.Button
    Accessible.name: "Close"
    Accessible.onPressAction: button.clicked()

    StatusIcons {
        anchors.centerIn: parent
        width: 9
        height: 9
        kind: "close"
        strokeColor: "#d9530808"
        opacity: mouse.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: -5
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
