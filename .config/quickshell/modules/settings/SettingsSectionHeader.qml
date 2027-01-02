import QtQuick
import ".."
import "../topbar"

// Compact section header label with optional right action slot.
Item {
    id: header

    property string icon: ""
    property color ink: Theme.accent
    property string title: ""
    default property alias trailing: rightSlot.data

    width: parent ? parent.width : 0
    implicitHeight: Math.max(22, rightSlot.implicitHeight)
    height: implicitHeight

    StatusIcons {
        id: mark
        visible: header.icon !== ""
        anchors.verticalCenter: parent.verticalCenter
        width: visible ? 18 : 0
        height: width
        kind: header.icon
        strokeColor: header.ink
    }

    Text {
        anchors.left: mark.right
        anchors.leftMargin: mark.visible ? 8 : 0
        anchors.right: rightSlot.left
        anchors.rightMargin: 6
        elide: Text.ElideRight
        anchors.verticalCenter: parent.verticalCenter
        text: header.title
        textFormat: Text.PlainText
        color: Theme.textPrimary
        font.family: Theme.fontFamily
        font.pixelSize: 14
        font.weight: Font.DemiBold
        renderType: Text.QtRendering
    }

    Row {
        id: rightSlot
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
