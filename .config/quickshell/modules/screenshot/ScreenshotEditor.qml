import QtQuick
import ".."

// Stage 2: floating macOS Preview/Markup window. Titlebar moves it,
// SE corner grip resizes it (aspect locked); body holds the exact crop.
Item {
    id: root

    required property ScreenshotStore store
    signal closeRequested()
    property alias body: body

    property real grabX: 0
    property real grabY: 0
    property real resizeStartX: 0
    property real resizeStartW: 0

    readonly property int titleH: 38
    readonly property int statusH: 26
    readonly property int gripSize: 24
    readonly property int winRadius: 14

    x: root.store.winX
    y: root.store.winY
    width: root.store.winW + 2
    height: root.titleH + root.store.winH + root.statusH + 2

    // Soft ambient shadow behind window
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 6
        radius: root.winRadius
        color: Theme.shadowColor
    }

    // Outer frosted chrome frame
    Rectangle {
        anchors.fill: parent
        radius: root.winRadius
        color: Theme.panelBg
        border.width: 1
        border.color: Theme.panelBorder
    }

    // Titlebar (drag to move, macOS red close dot on left)
    Rectangle {
        id: title
        x: 1
        y: 1
        width: parent.width - 2
        height: root.titleH
        color: "transparent"
        topLeftRadius: root.winRadius - 1
        topRightRadius: root.winRadius - 1

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeAllCursor
            onPressed: (event) => {
                root.grabX = event.x;
                root.grabY = event.y;
            }
            onPositionChanged: (event) => {
                if (pressed)
                    root.store.moveWindow(event.x - root.grabX, event.y - root.grabY);
            }
        }

        // macOS close traffic light button
        Rectangle {
            id: closeDot
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            radius: 7
            color: closeMa.pressed ? "#E0443E" : "#FF5F57"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.22)

            ShotIcons {
                anchors.centerIn: parent
                width: 7
                height: 7
                kind: "close"
                strokeColor: "#4D0000"
                opacity: closeMa.containsMouse ? 0.9 : 0
                Behavior on opacity { NumberAnimation { duration: 100 } }
            }

            MouseArea {
                id: closeMa
                anchors.fill: parent
                anchors.margins: -5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeRequested()
            }
        }

        Text {
            anchors.centerIn: parent
            text: root.store.viewW + " × " + root.store.viewH
            textFormat: Text.PlainText
            color: Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            renderType: Text.QtRendering
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.store.zoom * 100) + "%"
            textFormat: Text.PlainText
            color: Theme.textTertiary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.features: ({ "tnum": 1 })
            renderType: Text.QtRendering
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.divider
        }
    }

    // Rectangular crop export target (Save/Copy grab exactly this)
    AnnotationStage {
        id: body
        x: 1
        y: 1 + root.titleH
        width: parent.width - 2
        height: root.store.winH
        store: root.store
    }

    // Bottom status bar with rounded lower corners and resize grip
    Rectangle {
        id: statusBar
        x: 1
        y: parent.height - 1 - root.statusH
        width: parent.width - 2
        height: root.statusH
        color: "transparent"
        bottomLeftRadius: root.winRadius - 1
        bottomRightRadius: root.winRadius - 1

        readonly property real leftHintW: leftStatus.implicitWidth
        readonly property real rightHintW: rightStatus.implicitWidth
        readonly property bool showResizeHint: width >= leftHintW + rightHintW + 58

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Theme.divider
        }

        Text {
            id: leftStatus
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, statusBar.width - 12
                - (rightStatus.visible ? (statusBar.rightHintW + 30 + 16) : 12))
            text: "B Pen · T Text · [ ] Width · Ctrl+Z Undo"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.textTertiary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            renderType: Text.QtRendering
        }

        Text {
            id: rightStatus
            visible: statusBar.showResizeHint
            anchors.right: parent.right
            anchors.rightMargin: 30
            anchors.verticalCenter: parent.verticalCenter
            text: "Drag to move · Corner to resize"
            textFormat: Text.PlainText
            color: Theme.textTertiary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            renderType: Text.QtRendering
        }
    }

    // SE resize grip (aspect locked)
    ShotIcons {
        x: parent.width - root.gripSize - 2
        y: parent.height - root.gripSize - 2
        width: root.gripSize - 4
        height: root.gripSize - 4
        kind: "resize"
        strokeColor: gripMa.containsMouse ? Theme.accent : Theme.textTertiary

        MouseArea {
            id: gripMa
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            cursorShape: Qt.SizeFDiagCursor
            onPressed: (event) => {
                root.resizeStartX = event.x;
                root.resizeStartW = root.store.winW;
            }
            onPositionChanged: (event) => {
                if (pressed)
                    root.store.resizeWindow(root.resizeStartW + (event.x - root.resizeStartX));
            }
        }
    }
}
