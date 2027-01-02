pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../topbar"

Scope {
    id: root

    property bool opened: false
    property var images: []
    property int currentIndex: 0
    property bool showThumbnails: false

    function imageUrl(path, version) {
        return path ? "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/") + "?v=" + version : ""
    }
    readonly property string currentPath: (currentIndex >= 0 && currentIndex < images.length) ? images[currentIndex] : ""
    readonly property string currentName: currentPath ? currentPath.split("/").pop() : "Preview"

    // View & transform state
    property real zoom: 1.0
    property real panX: 0
    property real panY: 0
    property bool smoothView: false
    property int rotationDeg: 0
    property bool flipH: false
    property int cacheBust: 0

    // Tool state: "pan" | "crop" | "pen" | "arrow" | "rect" | "text"
    property string activeTool: "pan"
    property color activeColor: "#FF375F"
    property real strokeSize: 0.0045
    property var strokes: []
    property var texts: []
    property var cropRect: null // { x, y, w, h } in [0..1]
    property string toastText: ""

    // Inline text box editor & delete confirmation state
    property bool editingText: false
    property real editTextX: 0.5
    property real editTextY: 0.5
    property bool confirmDeleteOpen: false

    readonly property bool hasEdits: rotationDeg !== 0 || flipH || cropRect !== null || strokes.length > 0 || texts.length > 0
    readonly property bool canUndo: editingText || strokes.length > 0 || texts.length > 0 || cropRect !== null

    // Card-level hover tooltip (positioned outside clipped toolbars)
    property string tipText: ""
    property string _pendingTipText: ""
    property real tipAnchorX: 0
    property real tipAnchorY: 0
    property bool tipBelow: false

    function showTooltip(item, text, below) {
        if (!item || !text) return;
        const pt = item.mapToItem(card, item.width * 0.5, below ? item.height : 0);
        tipAnchorX = pt.x;
        tipAnchorY = pt.y;
        tipBelow = !!below;
        _pendingTipText = text;
        if (tipText !== "") {
            tipText = text;
        } else {
            tipTimer.restart();
        }
    }

    function hideTooltip() {
        tipTimer.stop();
        _pendingTipText = "";
        tipText = "";
    }

    readonly property var swatches: [
        { color: "#FF375F", name: "Red" },
        { color: "#FF9F0A", name: "Orange" },
        { color: "#FFD60A", name: "Yellow" },
        { color: "#30D158", name: "Green" },
        { color: "#0A84FF", name: "Blue" },
        { color: "#BF5AF2", name: "Purple" },
        { color: "#FFFFFF", name: "White" },
        { color: "#111114", name: "Black" }
    ]

    function showToast(msg) {
        toastText = msg;
        toastTimer.restart();
    }

    function resetView(animated) {
        smoothView = !!animated;
        zoom = 1.0;
        panX = 0;
        panY = 0;
        if (animated)
            smoothViewResetTimer.restart();
    }

    function zoomAt(factor, anchorX, anchorY, animated) {
        const oldZ = root.zoom;
        const nextZ = Math.max(0.15, Math.min(8.0, oldZ * factor));
        if (Math.abs(nextZ - oldZ) < 0.0001)
            return;
        const ratio = nextZ / oldZ;
        const ax = (anchorX !== undefined) ? anchorX : viewport.width * 0.5;
        const ay = (anchorY !== undefined) ? anchorY : viewport.height * 0.5;
        const dx = ax - viewport.width * 0.5;
        const dy = ay - viewport.height * 0.5;
        smoothView = !!animated;
        root.panX = dx - (dx - root.panX) * ratio;
        root.panY = dy - (dy - root.panY) * ratio;
        root.zoom = nextZ;
        if (animated)
            smoothViewResetTimer.restart();
    }

    function resetEdits() {
        resetView(false);
        rotationDeg = 0;
        flipH = false;
        strokes = [];
        texts = [];
        cropRect = null;
        editingText = false;
        confirmDeleteOpen = false;
        activeTool = "pan";
        overlayCanvas.requestPaint();
    }

    function openWindow() {
        root.opened = true;
        win.visible = true;
    }

    function closeWindow() {
        root.opened = false;
        root.editingText = false;
        root.confirmDeleteOpen = false;
        root.hideTooltip();
        win.visible = false;
    }

    function openPath(targetPath) {
        scanProc.command = [
            "python3", "-c",
            "import os, sys, json, re\n" +
            "exts = {'.png','.jpg','.jpeg','.webp','.gif','.bmp','.tif','.tiff','.avif','.svg'}\n" +
            "p = os.path.abspath(sys.argv[1])\n" +
            "d = p if os.path.isdir(p) else os.path.dirname(p)\n" +
            "nat = lambda s: [int(c) if c.isdigit() else c.lower() for c in re.split(r'(\\d+)', s)]\n" +
            "files = sorted([os.path.join(d, f) for f in os.listdir(d) if os.path.isfile(os.path.join(d, f)) and os.path.splitext(f)[1].lower() in exts], key=lambda x: nat(os.path.basename(x)))\n" +
            "idx = files.index(p) if p in files else 0\n" +
            "print(json.dumps({'files': files, 'index': idx}))",
            targetPath
        ];
        scanProc.running = true;
    }

    function stepImage(delta) {
        if (images.length <= 1) return;
        currentIndex = (currentIndex + delta + images.length) % images.length;
        resetEdits();
    }

    function undoLast() {
        if (editingText) { editingText = false; return; }
        if (texts.length > 0 && (activeTool === "text" || strokes.length === 0)) {
            texts = texts.slice(0, -1);
        } else if (strokes.length > 0) {
            strokes = strokes.slice(0, -1);
        } else if (cropRect) {
            cropRect = null;
        }
        overlayCanvas.requestPaint();
    }

    function exportImage(mode) {
        if (!currentPath || exportProc.running) return;
        const payload = JSON.stringify({
            source: currentPath,
            mode: mode,
            rotation: rotationDeg,
            flipH: flipH,
            crop: cropRect,
            strokes: strokes,
            texts: texts
        });
        exportProc.exportMode = mode;
        exportProc.command = [
            "python3",
            Qt.resolvedUrl("export_image.py").toString().replace(/^file:\/\//, ""),
            payload
        ];
        exportProc.running = true;
    }

    function requestDelete() {
        if (!currentPath || deleteProc.running) return;
        editingText = false;
        confirmDeleteOpen = true;
    }

    function confirmDelete() {
        if (!currentPath || deleteProc.running) return;
        confirmDeleteOpen = false;
        deleteProc.targetPath = currentPath;
        deleteProc.targetIndex = currentIndex;
        deleteProc.targetName = currentName;
        deleteProc.command = ["rm", "-f", "--", currentPath];
        deleteProc.running = true;
    }

    IpcHandler {
        target: "imv"
        function open(path: string): void { root.openPath(path); }
        function close(): void { root.closeWindow(); }
    }

    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text.trim() || "{}");
                    root.images = data.files || [];
                    root.currentIndex = data.index || 0;
                    root.resetEdits();
                    root.openWindow();
                    if (root.images.length === 0)
                        root.showToast("No supported images in directory");
                } catch (e) {}
            }
        }
    }

    Process {
        id: exportProc
        property string exportMode: "copy"
        stderr: StdioCollector { id: exportErr }
        stdout: StdioCollector {
            onStreamFinished: {
                const outPath = text.trim();
                if (!outPath) return;
                if (exportProc.exportMode === "replace") {
                    root.cacheBust += 1;
                    root.resetEdits();
                    root.showToast("Replaced " + outPath.split("/").pop());
                } else {
                    root.showToast("Saved copy: " + outPath.split("/").pop());
                }
            }
        }
        onExited: (code) => {
            if (code !== 0)
                root.showToast(exportErr.text.trim() || "Export failed");
        }
    }

    Process {
        id: deleteProc
        property string targetPath: ""
        property int targetIndex: -1
        property string targetName: ""
        stderr: StdioCollector { id: deleteErr }
        onExited: (code) => {
            if (code !== 0) {
                root.showToast(deleteErr.text.trim() || "Failed to delete image");
                return;
            }
            const nextList = root.images.filter((p, idx) => idx !== deleteProc.targetIndex && p !== deleteProc.targetPath);
            root.images = nextList;
            if (nextList.length === 0) {
                root.currentIndex = 0;
                root.resetEdits();
                root.showToast("Deleted " + deleteProc.targetName + " — no images left");
            } else {
                root.currentIndex = Math.min(Math.max(0, deleteProc.targetIndex), nextList.length - 1);
                root.resetEdits();
                root.showToast("Deleted " + deleteProc.targetName);
            }
        }
    }

    Timer {
        id: toastTimer
        interval: 2200
        onTriggered: root.toastText = ""
    }

    Timer {
        id: smoothViewResetTimer
        interval: 190
        onTriggered: root.smoothView = false
    }

    Timer {
        id: tipTimer
        interval: 220
        onTriggered: {
            if (root._pendingTipText !== "")
                root.tipText = root._pendingTipText;
        }
    }

    FloatingWindow {
        id: win
        title: "Image Viewer"
        implicitWidth: 1020
        implicitHeight: 680
        minimumSize: Qt.size(680, 480)
        visible: false
        color: "transparent"

        onClosed: {
            if (root.opened || win.visible)
                root.closeWindow();
        }

        onVisibleChanged: {
            if (!visible && root.opened)
                root.closeWindow();
        }

        // Keyboard shortcuts scoped to this window
        Shortcut {
            sequence: "Escape"
            context: Qt.WindowShortcut
            onActivated: {
                if (root.confirmDeleteOpen) root.confirmDeleteOpen = false;
                else if (root.editingText) root.editingText = false;
                else if (root.activeTool !== "pan") root.activeTool = "pan";
                else root.closeWindow();
            }
        }
        Shortcut { sequence: "Delete"; context: Qt.WindowShortcut; onActivated: if (!root.editingText && !root.confirmDeleteOpen) root.requestDelete() }
        Shortcut { sequence: "Left"; context: Qt.WindowShortcut; onActivated: if (!root.editingText && !root.confirmDeleteOpen) root.stepImage(-1) }
        Shortcut { sequence: "Right"; context: Qt.WindowShortcut; onActivated: if (!root.editingText && !root.confirmDeleteOpen) root.stepImage(1) }
        Shortcut { sequence: "+"; context: Qt.WindowShortcut; onActivated: if (!root.confirmDeleteOpen) root.zoomAt(1.25, undefined, undefined, true) }
        Shortcut { sequence: "="; context: Qt.WindowShortcut; onActivated: if (!root.confirmDeleteOpen) root.zoomAt(1.25, undefined, undefined, true) }
        Shortcut { sequence: "-"; context: Qt.WindowShortcut; onActivated: if (!root.confirmDeleteOpen) root.zoomAt(0.8, undefined, undefined, true) }
        Shortcut { sequence: "0"; context: Qt.WindowShortcut; onActivated: if (!root.confirmDeleteOpen) root.resetView(true) }
        Shortcut { sequence: "R"; context: Qt.WindowShortcut; onActivated: if (!root.editingText && !root.confirmDeleteOpen) root.rotationDeg = (root.rotationDeg + 90) % 360 }
        Shortcut { sequence: "Ctrl+Z"; context: Qt.WindowShortcut; onActivated: if (!root.confirmDeleteOpen) root.undoLast() }
        Shortcut { sequence: "Ctrl+S"; context: Qt.WindowShortcut; onActivated: if (root.hasEdits && !root.confirmDeleteOpen) root.exportImage("replace") }
        Shortcut { sequence: "Ctrl+Shift+S"; context: Qt.WindowShortcut; onActivated: if (root.hasEdits && !root.confirmDeleteOpen) root.exportImage("copy") }

        Rectangle {
            id: card
            anchors.fill: parent
            radius: 20
            color: "#141419"
            clip: true

            // ---------------- TOP TOOLBAR ----------------
            Rectangle {
                id: topBar
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 58
                color: "#27272e"
                topLeftRadius: card.radius
                topRightRadius: card.radius

                MouseArea {
                    anchors.fill: parent
                    onPressed: win.startSystemMove()
                }

                WindowCloseButton {
                    z: 2
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: root.closeWindow()
                }

                Column {
                    x: 48
                    width: zoomGroup.x - x - 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        width: parent.width
                        text: root.currentName || "Image Viewer"
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        color: Theme.textPrimary
                        font.family: Theme.fontDisplay
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: [
                            root.images.length > 1 ? (root.currentIndex + 1) + " of " + root.images.length : "",
                            img.status === Image.Ready ? img.sourceSize.width + " × " + img.sourceSize.height : "",
                            root.hasEdits ? "Edited" : ""
                        ].filter(Boolean).join("   ·   ")
                        visible: text.length > 0
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                    }
                }
                Rectangle {
                    id: zoomGroup
                    anchors.centerIn: parent
                    width: zoomTools.implicitWidth + 10
                    height: 36
                    radius: 12
                    color: "#40000000"
                    border.width: 1
                    border.color: "#15ffffff"
                    Row {
                        id: zoomTools
                        anchors.centerIn: parent
                        spacing: 2
                        IconBtn { iconKind: "zoomOut"; tipBelow: true; tooltip: "Zoom Out (-)"; onClicked: root.zoomAt(0.8, undefined, undefined, true) }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 42
                            horizontalAlignment: Text.AlignHCenter
                            text: Math.round(root.zoom * 100) + "%"
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                        IconBtn { iconKind: "zoomIn"; tipBelow: true; tooltip: "Zoom In (+)"; onClicked: root.zoomAt(1.25, undefined, undefined, true) }
                        IconBtn { iconKind: "fit"; tipBelow: true; tooltip: "Fit to Window (0)"; onClicked: root.resetView(true) }
                    }
                }

                // Delete & (when modified) Save actions
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    z: 2

                    IconBtn {
                        visible: root.images.length > 1
                        svgKind: "gallery"
                        active: root.showThumbnails
                        tooltip: active ? "Hide Thumbnails" : "Show Thumbnails"
                        tipBelow: true
                        onClicked: root.showThumbnails = !root.showThumbnails
                    }

                    IconBtn {
                        id: delBtn
                        visible: root.currentPath !== ""
                        svgKind: "trash"
                        destructiveHover: true
                        tooltip: "Delete Image (Del)"
                        tipBelow: true
                        onClicked: root.requestDelete()
                    }

                    IconBtn {
                        visible: root.currentPath !== "" && root.hasEdits
                        iconKind: "copy"
                        tooltip: "Save Copy (Ctrl+Shift+S)"
                        tipBelow: true
                        onClicked: root.exportImage("copy")
                    }

                    IconBtn {
                        visible: root.currentPath !== "" && root.hasEdits
                        iconKind: "save"
                        accent: true
                        tooltip: "Replace Original (Ctrl+S)"
                        tipBelow: true
                        onClicked: root.exportImage("replace")
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.08)
                }
            }

            // ---------------- VIEWPORT ----------------
            Item {
                id: viewport
                anchors.top: topBar.bottom
                anchors.bottom: filmstrip.top
                anchors.left: parent.left
                anchors.right: parent.right
                clip: true

                // Wheel zoom overlay (captures mouse wheel & touchpad two-finger scroll cleanly)
                Item {
                    id: wheelCatcher
                    anchors.fill: parent
                    z: 5

                    WheelHandler {
                        id: wheelZoomHandler
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            event.accepted = true;
                            if (root.confirmDeleteOpen)
                                return;
                            const ay = event.angleDelta ? event.angleDelta.y : 0;
                            const py = event.pixelDelta ? event.pixelDelta.y : 0;
                            const step = ay !== 0 ? (ay / 120.0) : (py !== 0 ? (py / 48.0) : 0);
                            if (step === 0)
                                return;
                            const factor = Math.pow(1.14, step);
                            root.zoomAt(factor, wheelZoomHandler.point.position.x, wheelZoomHandler.point.position.y, false);
                        }
                    }
                }

                // Viewport-space pan surface (fixed coordinate frame -> 1:1 smooth panning without jitter)
                MouseArea {
                    id: panArea
                    anchors.fill: parent
                    enabled: root.activeTool === "pan" && !root.confirmDeleteOpen
                    acceptedButtons: Qt.LeftButton
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real startX: 0
                    property real startY: 0
                    property real origPanX: 0
                    property real origPanY: 0

                    onPressed: mouse => {
                        smoothViewResetTimer.stop();
                        root.smoothView = false;
                        startX = mouse.x;
                        startY = mouse.y;
                        origPanX = root.panX;
                        origPanY = root.panY;
                    }

                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        root.panX = origPanX + (mouse.x - startX);
                        root.panY = origPanY + (mouse.y - startY);
                    }
                }

                // Image container (fits strictly inside arrow gutters, then scales & pans)
                Item {
                    id: stage
                    readonly property real gutterX: root.images.length > 1 ? 124 : 48
                    readonly property real gutterY: 44
                    readonly property real fitW: {
                        if (img.sourceSize.width <= 0 || img.sourceSize.height <= 0) return Math.max(120, viewport.width - gutterX);
                        const swapped = (root.rotationDeg % 180) !== 0;
                        const iw = swapped ? img.sourceSize.height : img.sourceSize.width;
                        const ih = swapped ? img.sourceSize.width : img.sourceSize.height;
                        const scale = Math.min((viewport.width - gutterX) / iw, (viewport.height - gutterY) / ih, 1.0);
                        return iw * scale;
                    }
                    readonly property real fitH: {
                        if (img.sourceSize.width <= 0 || img.sourceSize.height <= 0) return Math.max(120, viewport.height - gutterY);
                        const swapped = (root.rotationDeg % 180) !== 0;
                        const iw = swapped ? img.sourceSize.height : img.sourceSize.width;
                        const ih = swapped ? img.sourceSize.width : img.sourceSize.height;
                        const scale = Math.min((viewport.width - gutterX) / iw, (viewport.height - gutterY) / ih, 1.0);
                        return ih * scale;
                    }

                    width: fitW * root.zoom
                    height: fitH * root.zoom
                    x: (viewport.width - width) * 0.5 + root.panX
                    y: (viewport.height - height) * 0.5 + root.panY

                    Behavior on width {
                        enabled: root.smoothView
                        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                    }
                    Behavior on height {
                        enabled: root.smoothView
                        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                    }
                    Behavior on x {
                        enabled: root.smoothView
                        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                    }
                    Behavior on y {
                        enabled: root.smoothView
                        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                    }

                    Image {
                        id: img
                        anchors.centerIn: parent
                        width: (root.rotationDeg % 180) !== 0 ? stage.height : stage.width
                        height: (root.rotationDeg % 180) !== 0 ? stage.width : stage.height
                        source: root.imageUrl(root.currentPath, root.cacheBust)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        cache: false
                        rotation: root.rotationDeg
                        mirror: root.flipH
                    }

                    // Live annotations & crop overlay
                    Canvas {
                        id: overlayCanvas
                        anchors.fill: parent
                        antialiasing: true

                        property var draftStroke: null
                        property var draftCrop: null

                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            const scaleRef = Math.max(width, height);

                            function drawStroke(s) {
                                const pts = s.points;
                                if (!pts || pts.length < 2) return;
                                ctx.strokeStyle = s.color;
                                ctx.fillStyle = s.color;
                                ctx.lineWidth = Math.max(2, s.width * scaleRef);
                                ctx.lineCap = "round";
                                ctx.lineJoin = "round";

                                if (s.tool === "pen") {
                                    ctx.beginPath();
                                    ctx.moveTo(pts[0].x * width, pts[0].y * height);
                                    for (let i = 1; i < pts.length; i++)
                                        ctx.lineTo(pts[i].x * width, pts[i].y * height);
                                    ctx.stroke();
                                } else if (s.tool === "rect") {
                                    const p0 = pts[0], p1 = pts[pts.length - 1];
                                    ctx.strokeRect(
                                        Math.min(p0.x, p1.x) * width,
                                        Math.min(p0.y, p1.y) * height,
                                        Math.abs(p1.x - p0.x) * width,
                                        Math.abs(p1.y - p0.y) * height
                                    );
                                } else if (s.tool === "arrow") {
                                    const x1 = pts[0].x * width, y1 = pts[0].y * height;
                                    const x2 = pts[pts.length - 1].x * width, y2 = pts[pts.length - 1].y * height;
                                    ctx.beginPath();
                                    ctx.moveTo(x1, y1);
                                    ctx.lineTo(x2, y2);
                                    ctx.stroke();
                                    const ang = Math.atan2(y2 - y1, x2 - x1);
                                    const head = Math.max(10, ctx.lineWidth * 3.8);
                                    ctx.beginPath();
                                    ctx.moveTo(x2, y2);
                                    ctx.lineTo(x2 + head * Math.cos(ang + Math.PI * 0.82), y2 + head * Math.sin(ang + Math.PI * 0.82));
                                    ctx.lineTo(x2 + head * Math.cos(ang - Math.PI * 0.82), y2 + head * Math.sin(ang - Math.PI * 0.82));
                                    ctx.closePath();
                                    ctx.fill();
                                }
                            }

                            for (let i = 0; i < root.strokes.length; i++) drawStroke(root.strokes[i]);
                            if (draftStroke) drawStroke(draftStroke);

                            // Draw text boxes
                            for (let i = 0; i < root.texts.length; i++) {
                                const t = root.texts[i];
                                const fsize = Math.max(12, Math.round(t.size * scaleRef));
                                ctx.font = "600 " + fsize + "px sans-serif";
                                const metrics = ctx.measureText(t.text);
                                const tx = t.x * width, ty = t.y * height;
                                const pad = Math.max(5, fsize * 0.25);
                                ctx.fillStyle = "rgba(18, 18, 22, 0.75)";
                                ctx.fillRect(tx - pad, ty - fsize, metrics.width + pad * 2, fsize + pad);
                                ctx.fillStyle = t.color;
                                ctx.fillText(t.text, tx, ty - pad * 0.2);
                            }

                            // Draw crop mask
                            const cr = draftCrop || root.cropRect;
                            if (cr && cr.w > 0.005 && cr.h > 0.005) {
                                const cx = cr.x * width, cy = cr.y * height;
                                const cw = cr.w * width, ch = cr.h * height;
                                ctx.fillStyle = "rgba(0, 0, 0, 0.52)";
                                ctx.fillRect(0, 0, width, cy);
                                ctx.fillRect(0, cy + ch, width, height - (cy + ch));
                                ctx.fillRect(0, cy, cx, ch);
                                ctx.fillRect(cx + cw, cy, width - (cx + cw), ch);
                                ctx.strokeStyle = "#FFFFFF";
                                ctx.lineWidth = 1.5;
                                ctx.strokeRect(cx, cy, cw, ch);
                            }
                        }
                    }

                    // Pointer interaction for crop / draw / text (pan is handled on viewport)
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.activeTool !== "pan" && !root.confirmDeleteOpen
                        cursorShape: Qt.CrossCursor

                        onPressed: mouse => {
                            const nx = Math.max(0, Math.min(1, mouse.x / width));
                            const ny = Math.max(0, Math.min(1, mouse.y / height));

                            if (root.activeTool === "text") {
                                root.editTextX = nx;
                                root.editTextY = ny;
                                root.editingText = true;
                                textInputBox.text = "";
                                Qt.callLater(() => textInputBox.forceActiveFocus());
                            } else if (root.activeTool === "crop") {
                                overlayCanvas.draftCrop = { x: nx, y: ny, w: 0, h: 0, sx: nx, sy: ny };
                            } else {
                                overlayCanvas.draftStroke = {
                                    tool: root.activeTool,
                                    color: root.activeColor.toString(),
                                    width: root.strokeSize,
                                    points: [{ x: nx, y: ny }]
                                };
                            }
                        }

                        onPositionChanged: mouse => {
                            if (!pressed) return;
                            const nx = Math.max(0, Math.min(1, mouse.x / width));
                            const ny = Math.max(0, Math.min(1, mouse.y / height));

                            if (root.activeTool === "crop" && overlayCanvas.draftCrop) {
                                const sx = overlayCanvas.draftCrop.sx, sy = overlayCanvas.draftCrop.sy;
                                overlayCanvas.draftCrop = {
                                    sx: sx, sy: sy,
                                    x: Math.min(sx, nx), y: Math.min(sy, ny),
                                    w: Math.abs(nx - sx), h: Math.abs(ny - sy)
                                };
                                overlayCanvas.requestPaint();
                            } else if (overlayCanvas.draftStroke) {
                                if (root.activeTool === "pen")
                                    overlayCanvas.draftStroke.points.push({ x: nx, y: ny });
                                else
                                    overlayCanvas.draftStroke.points = [overlayCanvas.draftStroke.points[0], { x: nx, y: ny }];
                                overlayCanvas.requestPaint();
                            }
                        }

                        onReleased: {
                            if (root.activeTool === "crop" && overlayCanvas.draftCrop) {
                                if (overlayCanvas.draftCrop.w > 0.01 && overlayCanvas.draftCrop.h > 0.01) {
                                    root.cropRect = {
                                        x: overlayCanvas.draftCrop.x, y: overlayCanvas.draftCrop.y,
                                        w: overlayCanvas.draftCrop.w, h: overlayCanvas.draftCrop.h
                                    };
                                }
                                overlayCanvas.draftCrop = null;
                                overlayCanvas.requestPaint();
                            } else if (overlayCanvas.draftStroke) {
                                root.strokes = root.strokes.concat([overlayCanvas.draftStroke]);
                                overlayCanvas.draftStroke = null;
                                overlayCanvas.requestPaint();
                            }
                        }
                    }

                    // Inline Text Box Adder
                    Rectangle {
                        visible: root.editingText
                        x: Math.max(8, Math.min(stage.width - width - 8, root.editTextX * stage.width))
                        y: Math.max(8, Math.min(stage.height - height - 8, root.editTextY * stage.height - 28))
                        width: Math.max(160, textInputBox.implicitWidth + 24)
                        height: 32
                        radius: 8
                        color: Qt.rgba(18 / 255, 18 / 255, 22 / 255, 0.92)
                        border.width: 1
                        border.color: root.activeColor

                        TextInput {
                            id: textInputBox
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.activeColor
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            onAccepted: {
                                if (text.trim() !== "") {
                                    root.texts = root.texts.concat([{
                                        x: root.editTextX,
                                        y: root.editTextY,
                                        text: text.trim(),
                                        color: root.activeColor.toString(),
                                        size: 0.032
                                    }]);
                                    overlayCanvas.requestPaint();
                                }
                                root.editingText = false;
                            }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    visible: img.status === Image.Error || !root.currentPath
                    spacing: 10
                    StatusIcons {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 44
                        height: 44
                        kind: "gallery"
                        strokeColor: Theme.textTertiary
                    }
                    Text {
                        text: root.currentPath ? "Unable to display this image" : "No images in this folder"
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }
                }

                // Prev / Next floating arrows
                NavBtn {
                    visible: root.images.length > 1
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    z: 6
                    kind: "chevron"
                    tooltip: "Previous (←)"
                    onClicked: root.stepImage(-1)
                }
                NavBtn {
                    visible: root.images.length > 1
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    z: 6
                    kind: "chevron"
                    rotation: 180
                    tooltip: "Next (→)"
                    onClicked: root.stepImage(1)
                }

                // Toast feedback pill
                Rectangle {
                    visible: root.toastText !== ""
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 14
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: toastLabel.implicitWidth + 24
                    height: 30
                    radius: 15
                    color: Qt.rgba(16 / 255, 17 / 255, 22 / 255, 0.92)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)

                    Text {
                        id: toastLabel
                        anchors.centerIn: parent
                        text: root.toastText
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }
                }
            }

            // Virtualize thumbnails so a large directory only decodes the visible files.
            ListView {
                id: filmstrip
                anchors.bottom: bottomBar.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(card.width - 32, Math.max(0, root.images.length * 70 - 6))
                height: visible ? 60 : 0
                visible: root.opened && root.showThumbnails && root.images.length > 1
                clip: true
                orientation: ListView.Horizontal
                boundsBehavior: Flickable.StopAtBounds
                spacing: 6
                model: visible ? root.images : []
                currentIndex: root.currentIndex
                highlightMoveDuration: 130
                onVisibleChanged: if (visible) Qt.callLater(() => positionViewAtIndex(root.currentIndex, ListView.Contain))
                delegate: Rectangle {
                    id: thumbnail
                    required property int index
                    required property string modelData
                    width: 64
                    height: 50
                    radius: 9
                    color: thumbMouse.containsMouse ? Theme.tileHoverBg : Theme.tileBg
                    border.width: ListView.isCurrentItem ? 2 : 1
                    border.color: ListView.isCurrentItem ? "#69acff" : Theme.divider
                    Image {
                        anchors.fill: parent
                        anchors.margins: 5
                        sourceSize: Qt.size(110, 80)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        source: root.imageUrl(thumbnail.modelData, root.cacheBust)
                    }
                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (thumbnail.index !== root.currentIndex) root.stepImage(thumbnail.index - root.currentIndex)
                    }
                }
            }

            // ---------------- BOTTOM ANNOTATION & TRANSFORM DOCK ----------------
            Rectangle {
                id: bottomBar
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 66
                color: "transparent"

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    height: 50
                    width: dock.implicitWidth + 24
                    radius: 17
                    color: "#303038"
                    border.width: 1
                    border.color: "#20ffffff"
                }

                Row {
                    id: dock
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 9
                    spacing: card.width < 740 ? 3 : 6

                    // Transform
                    IconBtn { iconKind: "rotate"; tooltip: "Rotate 90° (R)"; onClicked: root.rotationDeg = (root.rotationDeg + 90) % 360 }
                    IconBtn { iconKind: "flip"; active: root.flipH; tooltip: "Flip Horizontal"; onClicked: root.flipH = !root.flipH }

                    Rectangle { width: 1; height: 20; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.12) }

                    // Tools
                    IconBtn { iconKind: "pan"; active: root.activeTool === "pan"; tooltip: "Pan (Esc)"; onClicked: root.activeTool = "pan" }
                    IconBtn { iconKind: "crop"; active: root.activeTool === "crop"; tooltip: "Crop"; onClicked: root.activeTool = "crop" }
                    IconBtn { iconKind: "pen"; active: root.activeTool === "pen"; tooltip: "Pen"; onClicked: root.activeTool = "pen" }
                    IconBtn { iconKind: "arrow"; active: root.activeTool === "arrow"; tooltip: "Arrow"; onClicked: root.activeTool = "arrow" }
                    IconBtn { iconKind: "rect"; active: root.activeTool === "rect"; tooltip: "Rectangle"; onClicked: root.activeTool = "rect" }
                    IconBtn { iconKind: "text"; active: root.activeTool === "text"; tooltip: "Text"; onClicked: root.activeTool = "text" }

                    Rectangle { width: 1; height: 20; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.12) }

                    // Color Picker Swatches
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        Repeater {
                            model: root.swatches
                            delegate: Rectangle {
                                id: swatchRect
                                required property var modelData
                                width: 17; height: 17; radius: 8.5
                                color: modelData.color
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    radius: width / 2
                                    color: "transparent"
                                    border.color: "#ffffff"
                                    border.width: 1.5
                                    visible: root.activeColor.toString().toLowerCase() === swatchRect.modelData.color.toLowerCase()
                                }
                                border.width: 1
                                border.color: "#32ffffff"
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.showTooltip(swatchRect, swatchRect.modelData.name, false)
                                    onExited: root.hideTooltip()
                                    onClicked: {
                                        root.activeColor = swatchRect.modelData.color;
                                        root.hideTooltip();
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { width: 1; height: 20; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.12) }

                    IconBtn { iconKind: "undo"; enabled: root.canUndo; tooltip: "Undo (Ctrl+Z)"; onClicked: root.undoLast() }
                    IconBtn { iconKind: "reset"; enabled: root.hasEdits; tooltip: "Reset Edits"; onClicked: root.resetEdits() }
                }
            }

            // Delete confirmation modal dialog
            Rectangle {
                id: deleteModalScrim
                visible: root.confirmDeleteOpen
                anchors.fill: parent
                radius: card.radius
                color: Qt.rgba(0, 0, 0, 0.54)
                z: 30

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.confirmDeleteOpen = false
                }

                Rectangle {
                    id: deleteDialog
                    anchors.centerIn: parent
                    width: 316
                    height: delCol.implicitHeight + 36
                    radius: 16
                    color: Qt.rgba(30 / 255, 31 / 255, 36 / 255, 0.98)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)

                    MouseArea {
                        anchors.fill: parent
                        // Swallow clicks inside the dialog card so they don't dismiss it.
                    }

                    Column {
                        id: delCol
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 8

                        Text {
                            width: parent.width
                            text: "Delete Image?"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontDisplay
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            renderType: Text.QtRendering
                        }

                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: "\"" + root.currentName + "\" will be permanently deleted from disk."
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            renderType: Text.QtRendering
                        }

                        Item { width: 1; height: 4 }

                        Row {
                            anchors.right: parent.right
                            spacing: 8

                            Rectangle {
                                width: 76
                                height: 28
                                radius: 8
                                color: cancelDelMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "Cancel"
                                    textFormat: Text.PlainText
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    renderType: Text.QtRendering
                                }

                                MouseArea {
                                    id: cancelDelMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.confirmDeleteOpen = false
                                }
                            }

                            Rectangle {
                                width: 76
                                height: 28
                                radius: 8
                                color: confirmDelMa.pressed ? "#D63830" : (confirmDelMa.containsMouse ? "#FF5B52" : "#FF453A")
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "Delete"
                                    textFormat: Text.PlainText
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    renderType: Text.QtRendering
                                }

                                MouseArea {
                                    id: confirmDelMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.confirmDelete()
                                }
                            }
                        }
                    }

                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                    }
                }
            }

            // Floating macOS hover tooltip (lives on card so toolbars never clip it)
            Rectangle {
                id: tooltipPill
                visible: root.tipText !== ""
                x: Math.max(10, Math.min(card.width - width - 10, root.tipAnchorX - width * 0.5))
                y: root.tipBelow
                    ? Math.min(card.height - height - 10, root.tipAnchorY + 8)
                    : Math.max(10, root.tipAnchorY - height - 8)
                implicitWidth: tipLabel.implicitWidth + 16
                height: 24
                radius: 7
                color: Qt.rgba(18 / 255, 19 / 255, 24 / 255, 0.96)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.14)
                z: 50

                Text {
                    id: tipLabel
                    anchors.centerIn: parent
                    text: root.tipText
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                }
            }

            GlassRim {
                anchors.fill: parent
                radius: card.radius
                z: 40
            }
        }
    }

    component IconBtn: Rectangle {
        id: btn
        property string iconKind: ""
        property string svgKind: ""
        property string tooltip: ""
        property bool tipBelow: false
        property bool active: false
        property bool accent: false
        property bool destructiveHover: false
        signal clicked()

        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32
        radius: 10
        opacity: enabled ? 1.0 : 0.36
        color: accent
            ? (ma.containsMouse ? "#2192FF" : "#0A84FF")
            : (destructiveHover && ma.containsMouse
                ? Qt.rgba(1, 0.27, 0.23, 0.22)
                : (active
                    ? "#287ade"
                    : (ma.containsMouse && enabled ? Theme.hoverBgStrong : "transparent")))
        Behavior on color { ColorAnimation { duration: 100 } }

        ImvIcons {
            visible: btn.iconKind !== ""
            anchors.centerIn: parent
            width: 19
            height: 19
            kind: btn.iconKind
            strokeColor: (btn.accent || btn.active) ? "#FFFFFF" : Theme.textPrimary
        }

        StatusIcons {
            visible: btn.svgKind !== ""
            anchors.centerIn: parent
            width: 18
            height: 18
            kind: btn.svgKind
            strokeColor: (btn.destructiveHover && ma.containsMouse) ? "#FF6961" : btn.active ? "#ffffff" : Theme.textSecondary
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            enabled: btn.enabled
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onEntered: if (btn.tooltip !== "" && btn.enabled) root.showTooltip(btn, btn.tooltip, btn.tipBelow)
            onExited: root.hideTooltip()
            onClicked: {
                root.hideTooltip();
                btn.clicked();
            }
        }
    }

    component NavBtn: Rectangle {
        id: nb
        property string kind: "chevron"
        property string tooltip: ""
        signal clicked()

        width: 34
        height: 34
        radius: 17
        color: nma.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(16 / 255, 17 / 255, 22 / 255, 0.72)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.14)
        Behavior on color { ColorAnimation { duration: 100 } }

        StatusIcons {
            anchors.centerIn: parent
            width: 14
            height: 14
            kind: nb.kind
            strokeColor: "#FFFFFF"
        }

        MouseArea {
            id: nma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: if (nb.tooltip !== "") root.showTooltip(nb, nb.tooltip, false)
            onExited: root.hideTooltip()
            onClicked: {
                root.hideTooltip();
                nb.clicked();
            }
        }
    }
}
