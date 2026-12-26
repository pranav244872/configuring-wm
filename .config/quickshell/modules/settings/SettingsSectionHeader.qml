import QtQuick
import ".."

// Compact section header label with optional right action slot.
Item {
    id: header

    property string title: ""
    default property alias trailing: rightSlot.data

    width: parent ? parent.width : 0
    implicitHeight: Math.max(18, rightSlot.implicitHeight)
    height: implicitHeight

    Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: header.title
        textFormat: Text.PlainText
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: 11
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
