import QtQuick
import ".."

// Grouped macOS Tahoe settings card (radius: 12, translucent card fill + hairline border).
Rectangle {
    id: card

    property int cardPadding: 16
    property int spacing: 10
    default property alias content: innerCol.data

    width: parent ? parent.width : 0
    height: innerCol.implicitHeight + cardPadding * 2
    radius: 12
    color: Qt.rgba(1, 1, 1, 0.055)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.09)
    clip: true

    Column {
        id: innerCol
        x: card.cardPadding
        y: card.cardPadding
        width: card.width - card.cardPadding * 2
        spacing: card.spacing
    }
}
