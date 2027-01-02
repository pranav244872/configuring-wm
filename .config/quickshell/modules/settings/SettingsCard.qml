import QtQuick
import ".."

// Grouped macOS Tahoe settings card (radius: 14, translucent card fill + hairline border).
Rectangle {
    id: card

    property color tint: "transparent"
    property int cardPadding: 16
    property int spacing: 10
    default property alias content: innerCol.data

    width: parent ? parent.width : 0
    height: innerCol.implicitHeight + cardPadding * 2
    radius: 14
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Theme.blend(Qt.rgba(0.188, 0.188, 0.208, 0.93), card.tint, card.tint.a * 0.14) }
        GradientStop { position: 1; color: Theme.blend(Qt.rgba(0.173, 0.173, 0.192, 0.93), card.tint, card.tint.a * 0.035) }
    }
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
