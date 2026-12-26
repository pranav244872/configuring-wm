import QtQuick
import Quickshell
import ".."

// macOS menu bar date & time with balanced separation and tabular time digits.
Item {
    id: root

    implicitWidth: row.implicitWidth
    implicitHeight: 24

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "ddd d MMM")
            textFormat: Text.PlainText
            color: Theme.topRightInk
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            textFormat: Text.PlainText
            color: Theme.topRightInk
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            renderType: Text.QtRendering
        }
    }
}
