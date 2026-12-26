import QtQuick
import ".."

// Annotation body: cropped capture + pen canvas + draggable/resizable text labels.
// Uses Canvas.loadImage(url) + onImageLoaded + drawImage(url) so first frame never flashes black.
// Export grabs this rectangular item cleanly without rounded-corner clipping in the saved PNG.
Item {
    id: root

    required property ScreenshotStore store
    readonly property real zoom: root.store.zoom
    readonly property int checkerSize: 12

    property bool imgReady: false
    clip: true

    function shotUrl() {
        return root.store.imagePath ? ("file://" + root.store.imagePath) : "";
    }

    function loadShot() {
        const url = root.shotUrl();
        if (url === strokes.imgUrl)
            return;
        if (strokes.imgUrl !== "")
            strokes.unloadImage(strokes.imgUrl);
        strokes.imgUrl = url;
        root.imgReady = false;
        if (url !== "")
            strokes.loadImage(url);
        strokes.requestPaint();
    }

    Component.onCompleted: root.loadShot()

    Connections {
        target: root.store
        function onImagePathChanged() { root.loadShot(); }
    }

    function paintStroke(ctx, points, color, width) {
        if (points.length === 0)
            return;
        ctx.strokeStyle = color;
        ctx.lineWidth = width;
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        ctx.beginPath();
        ctx.moveTo(points[0].x, points[0].y);
        for (let i = 1; i < points.length; i++)
            ctx.lineTo(points[i].x, points[i].y);
        ctx.stroke();
    }

    function paintCheckers(ctx, w, h) {
        const s = root.checkerSize;
        for (let row = 0, y = 0; y < h; row++, y += s) {
            for (let col = 0, x = 0; x < w; col++, x += s) {
                ctx.fillStyle = ((row + col) % 2 === 0) ? "#1F2127" : "#282B33";
                ctx.fillRect(x, y, s, s);
            }
        }
    }

    Canvas {
        id: strokes
        anchors.fill: parent
        renderTarget: Canvas.FramebufferObject

        property string imgUrl: ""

        onImageLoaded: {
            root.imgReady = true;
            strokes.requestPaint();
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.setTransform(1, 0, 0, 1, 0, 0);
            ctx.clearRect(0, 0, width, height);
            if (width < 1 || height < 1 || root.zoom <= 0)
                return;
            root.paintCheckers(ctx, width, height);
            if (root.imgReady && strokes.imgUrl !== "" && strokes.isImageLoaded(strokes.imgUrl)) {
                ctx.drawImage(
                    strokes.imgUrl,
                    -root.store.viewX * root.zoom,
                    -root.store.viewY * root.zoom,
                    root.store.outputW * root.zoom,
                    root.store.outputH * root.zoom
                );
            }
            ctx.scale(root.zoom, root.zoom);
            for (const s of root.store.strokes)
                root.paintStroke(ctx, s.points, s.color, s.width);
        }

        Connections {
            target: root.store
            function onStrokesChanged() { strokes.requestPaint(); }
            function onWinWChanged() { strokes.requestPaint(); }
            function onViewXChanged() { strokes.requestPaint(); }
            function onViewWChanged() { strokes.requestPaint(); }
        }
    }

    // Freehand input + text placement
    MouseArea {
        id: drawArea
        anchors.fill: parent
        enabled: root.store.stage === "annotate"
        cursorShape: root.store.tool === "pen" ? Qt.CrossCursor : Qt.IBeamCursor
        acceptedButtons: Qt.LeftButton

        onPressed: (event) => {
            if (root.store.tool === "pen")
                root.store.startStroke(event.x / root.zoom, event.y / root.zoom);
        }
        onPositionChanged: (event) => {
            if (root.store.tool === "pen" && pressed) {
                root.store.addPoint(event.x / root.zoom, event.y / root.zoom);
                strokes.requestPaint();
            }
        }
        onReleased: {
            if (root.store.tool === "pen") {
                root.store.endStroke();
                strokes.requestPaint();
            }
        }
        onClicked: (event) => {
            if (root.store.tool === "text")
                root.placeEditor(event.x, event.y);
            else
                root.store.selectedTextSeq = -1;
        }
    }

    // Committed text labels (click selects, drag moves, SE grip resizes)
    Repeater {
        model: root.store.texts

        delegate: Item {
            id: txtItem
            required property var modelData
            required property int index

            readonly property bool selected: modelData.seq === root.store.selectedTextSeq
            property real lastX: 0
            property real lastY: 0
            property real resizeStartX: 0
            property int resizeStartSize: 18

            x: modelData.x * root.zoom
            y: modelData.y * root.zoom
            width: label.width
            height: label.height

            Text {
                id: label
                text: txtItem.modelData.text
                textFormat: Text.PlainText
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(8, Math.round(txtItem.modelData.size * root.zoom))
                font.weight: Font.DemiBold
                color: txtItem.modelData.color
                renderType: Text.QtRendering
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                radius: 4
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.75)
                visible: txtItem.selected
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.SizeAllCursor
                acceptedButtons: Qt.LeftButton

                onPressed: (event) => {
                    txtItem.lastX = event.x;
                    txtItem.lastY = event.y;
                }
                onPositionChanged: (event) => {
                    if (pressed)
                        root.store.moveText(
                            txtItem.index,
                            (event.x - txtItem.lastX) / root.zoom,
                            (event.y - txtItem.lastY) / root.zoom
                        );
                    txtItem.lastX = event.x;
                    txtItem.lastY = event.y;
                }
                onClicked: root.store.selectedTextSeq = txtItem.modelData.seq
            }

            Rectangle {
                x: parent.width - 5
                y: parent.height - 5
                width: 11
                height: 11
                radius: 5
                color: Theme.accent
                border.width: 1
                border.color: "#FFFFFF"
                visible: txtItem.selected

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeFDiagCursor
                    acceptedButtons: Qt.LeftButton

                    onPressed: (event) => {
                        txtItem.resizeStartX = event.x;
                        txtItem.resizeStartSize = txtItem.modelData.size;
                    }
                    onPositionChanged: (event) => {
                        if (pressed)
                            root.store.resizeText(
                                txtItem.index,
                                txtItem.resizeStartSize + (event.x - txtItem.resizeStartX) / root.zoom
                            );
                    }
                }
            }
        }
    }

    // Floating text editor (Enter commits, Esc handled by host)
    TextInput {
        id: textEdit
        visible: false
        color: root.store.penColor
        font.family: Theme.fontFamily
        font.weight: Font.DemiBold
        selectByMouse: true

        function openAt(x, y) {
            textEdit.x = x;
            textEdit.y = y;
            textEdit.text = "";
            textEdit.font.pixelSize = Math.max(10, Math.round(root.store.textSize * root.zoom));
            textEdit.color = root.store.penColor;
            textEdit.visible = true;
            textEdit.forceActiveFocus();
        }

        function commit() {
            if (!textEdit.visible)
                return;
            root.store.addText(textEdit.x / root.zoom, textEdit.y / root.zoom, textEdit.text);
            let best = -1;
            for (const t of root.store.texts) {
                if (t.seq > best)
                    best = t.seq;
            }
            root.store.selectedTextSeq = best;
            textEdit.visible = false;
            textEdit.text = "";
        }

        onAccepted: textEdit.commit()
        onActiveFocusChanged: if (!textEdit.activeFocus) textEdit.commit()
    }

    function placeEditor(x, y) {
        textEdit.commit();
        textEdit.openAt(x, y);
    }

    function commitEditor() {
        textEdit.commit();
    }
}
