import QtQuick
import ".."

// Stage 1: macOS-styled capture picker over the frozen grim frame.
// Supports Fullscreen, Region (drag), and workspace-scoped Window hover/click.
Item {
    id: root

    required property ScreenshotStore store
    signal modePicked(string mode)
    signal captured(real x, real y, real w, real h)

    property real startX: 0
    property real startY: 0
    property real curX: 0
    property real curY: 0
    property bool dragging: false
    property real hoverX: 0
    property real hoverY: 0

    readonly property real selX: Math.min(root.startX, root.curX)
    readonly property real selY: Math.min(root.startY, root.curY)
    readonly property real selW: Math.abs(root.curX - root.startX)
    readonly property real selH: Math.abs(root.curY - root.startY)

    property var hovered: null

    Connections {
        target: root.store
        function onStageChanged() {
            root.dragging = false;
            root.hovered = null;
        }
    }

    function clampX(x) { return Math.max(0, Math.min(root.store.outputW, x)); }
    function clampY(y) { return Math.max(0, Math.min(root.store.outputH, y)); }

    function clientAt(x, y) {
        for (const c of root.store.clients) {
            if (x >= c.x && y >= c.y && x < c.x + c.w && y < c.y + c.h)
                return c;
        }
        return null;
    }

    // Frozen full-output capture
    Image {
        id: base
        anchors.fill: parent
        source: root.store.imagePath ? ("file://" + root.store.imagePath) : ""
        fillMode: Image.Stretch
        asynchronous: false
        cache: false
    }

    // Soft dim (lifted for fullscreen preview or inside active selection)
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: root.store.mode === "full" ? 0.14 : 0.46
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    // Bright interior of region drag
    Item {
        x: root.selX
        y: root.selY
        width: root.selW
        height: root.selH
        clip: true
        visible: root.store.mode === "region" && root.dragging

        Image {
            x: -root.selX
            y: -root.selY
            width: root.store.outputW
            height: root.store.outputH
            source: base.source
            fillMode: Image.Stretch
            asynchronous: false
            cache: false
        }
    }

    // Bright interior of hovered window
    Item {
        x: root.hovered?.x ?? 0
        y: root.hovered?.y ?? 0
        width: root.hovered?.w ?? 0
        height: root.hovered?.h ?? 0
        clip: true
        visible: root.store.mode === "window" && root.hovered !== null

        Image {
            x: -(root.hovered?.x ?? 0)
            y: -(root.hovered?.y ?? 0)
            width: root.store.outputW
            height: root.store.outputH
            source: base.source
            fillMode: Image.Stretch
            asynchronous: false
            cache: false
        }
    }

    // Region frame
    Rectangle {
        x: root.selX - 1
        y: root.selY - 1
        width: root.selW + 2
        height: root.selH + 2
        color: "transparent"
        radius: 6
        border.width: 2
        border.color: Theme.accent
        visible: root.store.mode === "region" && root.dragging
    }

    // Aim lines while dragging
    Rectangle {
        x: 0; y: Math.round(root.curY)
        width: parent.width; height: 1
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
        visible: root.store.mode === "region" && root.dragging
    }
    Rectangle {
        x: Math.round(root.curX); y: 0
        width: 1; height: parent.height
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
        visible: root.store.mode === "region" && root.dragging
    }

    // Region dimensions badge
    Rectangle {
        x: Math.max(8, Math.min(root.selX, root.store.outputW - width - 8))
        y: root.selY >= 36 ? (root.selY - 34) : Math.min(root.store.outputH - height - 8, root.selY + 8)
        implicitWidth: sizeLabel.implicitWidth + 18
        implicitHeight: 26
        radius: 13
        color: Theme.panelBg
        border.width: 1
        border.color: Theme.panelBorder
        visible: root.store.mode === "region" && root.dragging

        Text {
            id: sizeLabel
            anchors.centerIn: parent
            text: Math.round(root.selW) + " × " + Math.round(root.selH)
            textFormat: Text.PlainText
            color: Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            renderType: Text.QtRendering
        }
    }

    // Window hover highlight frame
    Rectangle {
        x: (root.hovered?.x ?? 0) - 1
        y: (root.hovered?.y ?? 0) - 1
        width: (root.hovered?.w ?? 0) + 2
        height: (root.hovered?.h ?? 0) + 2
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
        radius: 12
        border.width: 2
        border.color: Theme.accent
        visible: root.store.mode === "window" && root.hovered !== null
    }

    // Window hover title badge
    Rectangle {
        x: Math.max(8, Math.min(root.hoverX + 16, root.store.outputW - width - 8))
        y: Math.max(8, root.hoverY - 38)
        implicitWidth: Math.min(winLabel.implicitWidth + 20, 320)
        implicitHeight: 26
        radius: 13
        color: Theme.panelBg
        border.width: 1
        border.color: Theme.panelBorder
        visible: root.store.mode === "window" && root.hovered !== null

        Text {
            id: winLabel
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 300)
            text: root.hovered?.title ?? ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }
    }

    // Fullscreen perimeter frame
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 2
        border.color: Theme.accent
        visible: root.store.mode === "full"
    }

    // Pointer interaction surface
    MouseArea {
        anchors.fill: parent
        hoverEnabled: root.store.mode === "window"
        cursorShape: root.store.mode === "region" ? Qt.CrossCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        onPressed: (event) => {
            if (root.store.mode !== "region")
                return;
            root.startX = root.clampX(event.x);
            root.startY = root.clampY(event.y);
            root.curX = root.startX;
            root.curY = root.startY;
            root.dragging = true;
        }
        onPositionChanged: (event) => {
            if (root.store.mode === "region" && root.dragging) {
                root.curX = root.clampX(event.x);
                root.curY = root.clampY(event.y);
            } else if (root.store.mode === "window") {
                root.hoverX = event.x;
                root.hoverY = event.y;
                root.hovered = root.clientAt(event.x, event.y);
            }
        }
        onReleased: {
            if (root.store.mode === "region" && root.dragging) {
                root.dragging = false;
                if (root.selW >= root.store.minSelect && root.selH >= root.store.minSelect)
                    root.captured(root.selX, root.selY, root.selW, root.selH);
            }
        }
        onClicked: (event) => {
            if (root.store.mode === "window") {
                const c = root.clientAt(event.x, event.y);
                if (c)
                    root.captured(c.x, c.y, c.w, c.h);
            }
        }
    }

    // Top-center macOS frosted mode switcher pill
    Rectangle {
        id: modeBar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 42
        implicitWidth: modeRow.implicitWidth + 10
        implicitHeight: 44
        radius: 14
        color: Theme.panelBg
        border.width: 1
        border.color: Theme.panelBorder

        Row {
            id: modeRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: [
                    { mode: "full",   label: "Full",   hint: "F" },
                    { mode: "region", label: "Region", hint: "R" },
                    { mode: "window", label: "Window", hint: "W" }
                ]

                delegate: Rectangle {
                    id: seg
                    required property var modelData
                    readonly property bool active: root.store.mode === modelData.mode

                    implicitWidth: segRow.implicitWidth + 24
                    implicitHeight: 34
                    radius: 10
                    color: seg.active
                        ? Theme.accent
                        : (modeMa.containsMouse ? Theme.hoverBg : "transparent")
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Row {
                        id: segRow
                        anchors.centerIn: parent
                        spacing: 7

                        ShotIcons {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15
                            height: 15
                            kind: seg.modelData.mode
                            strokeColor: seg.active ? Theme.accentInk : Theme.textPrimary
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.label
                            textFormat: Text.PlainText
                            color: seg.active ? Theme.accentInk : Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: seg.active ? Font.DemiBold : Font.Medium
                            renderType: Text.QtRendering
                        }
                    }

                    MouseArea {
                        id: modeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.modePicked(seg.modelData.mode)
                    }
                }
            }
        }
    }

    // Bottom hint pill (plus Capture shutter button for Fullscreen mode)
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        spacing: 10

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: hintText.implicitWidth + 24
            implicitHeight: 34
            radius: 17
            color: Theme.panelBg
            border.width: 1
            border.color: Theme.panelBorder

            Text {
                id: hintText
                anchors.centerIn: parent
                text: root.store.mode === "window"
                    ? "Click a window · F/R/W switch · Esc cancel"
                    : (root.store.mode === "region"
                        ? "Drag a region · F/R/W switch · Esc cancel"
                        : "Enter or Capture · F/R/W switch · Esc cancel")
                textFormat: Text.PlainText
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                renderType: Text.QtRendering
            }
        }

        Rectangle {
            visible: root.store.mode === "full"
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: shutterLabel.implicitWidth + 32
            implicitHeight: 34
            radius: 17
            color: shutterMa.containsMouse ? Theme.accentHover : Theme.accent
            Behavior on color { ColorAnimation { duration: 120 } }

            Text {
                id: shutterLabel
                anchors.centerIn: parent
                text: "Capture"
                textFormat: Text.PlainText
                color: Theme.accentInk
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                renderType: Text.QtRendering
            }

            MouseArea {
                id: shutterMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.captured(0, 0, root.store.outputW, root.store.outputH)
            }
        }
    }
}
