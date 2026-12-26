import QtQuick
import ".."

// Floating macOS Markup toolbar capsule: reselect, pen/text, color swatches,
// width popover, undo/redo/clear, Save/Copy/Discard.
Rectangle {
    id: root

    required property ScreenshotStore store
    signal reselectRequested()
    signal saveRequested()
    signal copyRequested()
    signal discardRequested()

    implicitWidth: row.implicitWidth + 20
    implicitHeight: 48
    radius: 16
    color: Theme.panelBg
    border.width: 1
    border.color: Theme.panelBorder

    component ToolButton: Rectangle {
        id: btn
        required property string kind
        property bool active: false
        property bool primary: false
        property color customInk: Theme.textPrimary
        signal pressed()

        width: 32
        height: 32
        radius: 9
        color: btn.active
            ? Theme.accent
            : (btn.primary
                ? (btnMa.containsMouse ? Theme.accentHover : Theme.accent)
                : (btnMa.containsMouse ? Theme.hoverBg : "transparent"))
        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }

        ShotIcons {
            anchors.centerIn: parent
            width: 16
            height: 16
            kind: btn.kind
            strokeColor: (btn.active || btn.primary) ? Theme.accentInk : btn.customInk
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.pressed()
        }
    }

    component Divider: Rectangle {
        width: 1
        height: 22
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.divider
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5

        ToolButton {
            kind: "reselect"
            anchors.verticalCenter: parent.verticalCenter
            onPressed: root.reselectRequested()
        }

        Divider {}

        ToolButton {
            kind: "pen"
            anchors.verticalCenter: parent.verticalCenter
            active: root.store.tool === "pen"
            onPressed: root.store.tool = "pen"
        }
        ToolButton {
            kind: "text"
            anchors.verticalCenter: parent.verticalCenter
            active: root.store.tool === "text"
            onPressed: root.store.tool = "text"
        }

        // Pen color swatches (macOS circular dots with active ring)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            leftPadding: 4
            rightPadding: 4

            Repeater {
                model: root.store.penColors

                delegate: Item {
                    id: sw
                    required property var modelData
                    readonly property bool selected: root.store.penColor == modelData
                    width: 22
                    height: 22

                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: "transparent"
                        border.width: sw.selected ? 2 : 0
                        border.color: Theme.textPrimary
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        radius: 8
                        color: sw.modelData
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.25)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.store.penColor = sw.modelData
                    }
                }
            }
        }

        ToolButton {
            id: widthBtn
            kind: "width"
            anchors.verticalCenter: parent.verticalCenter
            active: root.store.widthMenuOpen
            onPressed: root.store.widthMenuOpen = !root.store.widthMenuOpen
        }

        Divider {}

        ToolButton {
            kind: "undo"
            anchors.verticalCenter: parent.verticalCenter
            onPressed: root.store.undo()
        }
        ToolButton {
            kind: "redo"
            anchors.verticalCenter: parent.verticalCenter
            onPressed: root.store.redo()
        }
        ToolButton {
            kind: "clear"
            anchors.verticalCenter: parent.verticalCenter
            onPressed: root.store.clearAll()
        }

        Divider {}

        ToolButton {
            kind: "save"
            anchors.verticalCenter: parent.verticalCenter
            onPressed: root.saveRequested()
        }
        ToolButton {
            kind: "copy"
            anchors.verticalCenter: parent.verticalCenter
            primary: true
            onPressed: root.copyRequested()
        }
        ToolButton {
            kind: "close"
            anchors.verticalCenter: parent.verticalCenter
            customInk: "#FF6961"
            onPressed: root.discardRequested()
        }
    }

    // Pen width popover: 1–12px live slider + Fine/Medium/Bold previews
    Rectangle {
        id: widthMenu
        width: 204
        height: widthCol.implicitHeight + 16
        y: -height - 10
        radius: 14
        color: Qt.rgba(Theme.panelBg.r, Theme.panelBg.g, Theme.panelBg.b, 0.94)
        border.width: 1
        border.color: Theme.panelBorder
        visible: root.store.widthMenuOpen

        Column {
            id: widthCol
            anchors.centerIn: parent
            width: parent.width - 16
            spacing: 4

            Item {
                width: parent.width
                height: 30

                readonly property real trackX: 8
                readonly property real trackW: width - 54
                readonly property real ratio: (root.store.penWidth - 1) / 11

                function widthFromX(x) {
                    return Math.max(1, Math.min(12, Math.round(1 + Math.max(0, Math.min(1, (x - trackX) / Math.max(1, trackW))) * 11)));
                }

                Rectangle {
                    x: parent.trackX
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.trackW
                    height: 5
                    radius: 3
                    color: Theme.sliderTrack
                }
                Rectangle {
                    x: parent.trackX
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.ratio * parent.trackW
                    height: 5
                    radius: 3
                    color: Theme.accent
                }
                Rectangle {
                    x: parent.trackX + parent.ratio * parent.trackW - 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    radius: 7
                    color: "#EAECEF"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.75)
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.store.penWidth + "px"
                    textFormat: Text.PlainText
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (event) => root.store.penWidth = parent.widthFromX(event.x)
                    onPositionChanged: (event) => {
                        if (pressed)
                            root.store.penWidth = parent.widthFromX(event.x);
                    }
                }
            }

            Repeater {
                model: root.store.penWidths

                delegate: Rectangle {
                    id: preset
                    required property var modelData
                    required property int index
                    readonly property bool active: root.store.penWidth === modelData

                    width: widthCol.width
                    height: 32
                    radius: 8
                    color: preset.active
                        ? Theme.rowSelectedBg
                        : (sizeMa.containsMouse ? Theme.hoverBg : "transparent")
                    border.width: preset.active ? 1 : 0
                    border.color: Theme.rowSelectedRing

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 102
                        height: preset.modelData
                        radius: preset.modelData / 2
                        color: root.store.penColor
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: ["Fine", "Medium", "Bold"][preset.index] ?? ""
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: preset.active ? Font.DemiBold : Font.Normal
                        renderType: Text.QtRendering
                    }

                    MouseArea {
                        id: sizeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.store.penWidth = preset.modelData;
                            root.store.widthMenuOpen = false;
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: if (root.store.widthMenuOpen) Qt.callLater(root.placeMenu)

    Connections {
        target: root.store
        function onWidthMenuOpenChanged() {
            if (root.store.widthMenuOpen)
                root.placeMenu();
        }
    }

    function placeMenu() {
        const p = widthBtn.mapToItem(root, 0, 0);
        widthMenu.x = Math.max(4, Math.min(root.width - widthMenu.width - 4,
                                           p.x + widthBtn.width / 2 - widthMenu.width / 2));
    }
}
