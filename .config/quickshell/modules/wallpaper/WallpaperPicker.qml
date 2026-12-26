import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../topbar"

// Floating bottom glass wallpaper carousel inspired by lickintosh's SpotlightWallpaperPicker
// and macOS HIG (frosted vibrancy, subtle 1px rim, circular Cover-Flow, rounded MultiEffect masks).
Scope {
    id: root

    property bool opened: false
    property int currentIdx: 0
    property var chosenScreen: focusedScreen()

    function focusedScreen() {
        const focused = Hyprland.focusedMonitor;
        if (focused) {
            const match = Quickshell.screens.find(s => s.name === focused.name);
            if (match) return match;
        }
        return Quickshell.screens[0];
    }

    function open() {
        WallpaperThumbs.refresh();
        root.chosenScreen = focusedScreen();
        const idx = WallpaperService.indexOf(WallpaperService.current);
        root.currentIdx = idx >= 0 ? idx : 0;
        if (!root.opened) {
            root.opened = true;
            win.startOpen();
        } else {
            win.focusStage();
        }
    }

    function close() {
        if (!root.opened)
            return;
        root.opened = false;
        win.startClose();
    }

    function toggle() {
        if (root.opened)
            close();
        else
            open();
    }

    function step(delta) {
        const n = WallpaperService.folder.count;
        if (n <= 0)
            return;
        root.currentIdx = (root.currentIdx + delta + n) % n;
        if (delta > 0)
            strip.incrementCurrentIndex();
        else
            strip.decrementCurrentIndex();
    }

    function applyIndex(idx) {
        const path = WallpaperService.pathAt(idx);
        if (!path)
            return;
        root.currentIdx = idx;
        strip.currentIndex = idx;
        WallpaperService.apply(path, Qt.point(0.5, 0.85));
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.toggle(); }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        function cycleNext(): void { WallpaperService.stepApplied(1); }
        function cyclePrev(): void { WallpaperService.stepApplied(-1); }
        function setTransition(mode: string): void { WallpaperService.setTransition(mode); }
        function getTransition(): string { return WallpaperService.transition; }
        function isOpen(): bool { return root.opened; }
    }

    PanelWindow {
        id: win
        screen: Quickshell.screens.includes(root.chosenScreen) ? root.chosenScreen : Quickshell.screens[0]

        readonly property int cardWidth: Math.min(820, (screen ? screen.width : 1920) - 48)
        readonly property int cardHeight: 196
        readonly property int thumbWidth: 164
        readonly property int thumbHeight: 92

        visible: root.opened || hideAnim.running
        color: "transparent"
        exclusiveZone: -1
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:wallpaper"
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        implicitWidth: cardWidth
        implicitHeight: cardHeight + 16
        anchors { bottom: true }
        margins { bottom: 14 }
        mask: Region { item: card }
        BackgroundEffect.blurRegion: Region { item: card; radius: 22 }

        HyprlandFocusGrab {
            windows: [win]
            active: root.opened
            onCleared: root.close()
        }

        function startOpen() {
            hideAnim.stop();
            strip.currentIndex = root.currentIdx;
            openAnim.restart();
            Qt.callLater(focusStage);
        }

        function startClose() {
            openAnim.stop();
            hideAnim.restart();
        }

        function focusStage() {
            card.forceActiveFocus();
        }

        ParallelAnimation {
            id: openAnim
            NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 165; easing.type: Easing.OutCubic }
            NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 190; easing.type: Easing.OutCubic }
            NumberAnimation { target: card; property: "y"; from: 26; to: 16; duration: 190; easing.type: Easing.OutCubic }
        }

        ParallelAnimation {
            id: hideAnim
            NumberAnimation { target: card; property: "opacity"; to: 0; duration: 115; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "scale"; to: 0.97; duration: 115; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "y"; to: 24; duration: 115; easing.type: Easing.InCubic }
        }

        Rectangle {
            id: card
            width: win.cardWidth
            height: win.cardHeight
            y: 16
            radius: 22
            color: Theme.panelBg
            border.width: 1
            border.color: Theme.panelBorder
            clip: true
            opacity: 0
            transformOrigin: Item.Bottom
            focus: root.opened

            Keys.onLeftPressed: root.step(-1)
            Keys.onRightPressed: root.step(1)
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_H) {
                    root.step(-1);
                    e.accepted = true;
                } else if (e.key === Qt.Key_L) {
                    root.step(1);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
                    root.applyIndex(root.currentIdx);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Escape) {
                    root.close();
                    e.accepted = true;
                }
            }

            // Minimal macOS header: title + count + focused filename left, keyboard hints right.
            Item {
                id: header
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 12
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                height: 24

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Wallpaper"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }

                    Rectangle {
                        visible: WallpaperService.folder.count > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: countLabel.implicitWidth + 10
                        height: 18
                        radius: 9
                        color: Qt.rgba(1, 1, 1, 0.10)

                        Text {
                            id: countLabel
                            anchors.centerIn: parent
                            text: WallpaperService.folder.count
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                    }

                    Text {
                        visible: WallpaperService.folder.count > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 260)
                        text: WallpaperService.nameAt(root.currentIdx)
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        color: Theme.textTertiary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        renderType: Text.QtRendering
                    }
                }

                // Subtle macOS keyboard hints
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Row {
                        spacing: 4
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Rectangle {
                                width: 18; height: 18; radius: 4
                                color: Theme.kbdBg; border.width: 1; border.color: Theme.kbdBorder
                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 9; height: 9
                                    kind: "back"
                                    strokeColor: Theme.textSecondary
                                }
                            }
                            Rectangle {
                                width: 18; height: 18; radius: 4
                                color: Theme.kbdBg; border.width: 1; border.color: Theme.kbdBorder
                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 9; height: 9
                                    kind: "arrowRight"
                                    strokeColor: Theme.textSecondary
                                }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Browse"
                            color: Theme.textTertiary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            renderType: Text.QtRendering
                        }
                    }

                    Row {
                        spacing: 4
                        Rectangle {
                            width: 20; height: 18; radius: 4
                            color: Theme.kbdBg; border.width: 1; border.color: Theme.kbdBorder
                            Text {
                                anchors.centerIn: parent
                                text: "↩"
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                renderType: Text.QtRendering
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Set"
                            color: Theme.textTertiary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            renderType: Text.QtRendering
                        }
                    }

                    Row {
                        spacing: 4
                        Rectangle {
                            width: 28; height: 18; radius: 4
                            color: Theme.kbdBg; border.width: 1; border.color: Theme.kbdBorder
                            Text {
                                anchors.centerIn: parent
                                text: "Esc"
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                renderType: Text.QtRendering
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Close"
                            color: Theme.textTertiary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            renderType: Text.QtRendering
                        }
                    }
                }
            }

            // Empty state (macOS HIG)
            Text {
                visible: WallpaperService.folder.count === 0
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 10
                text: "No wallpapers in ~/Pictures/Wallpapers"
                textFormat: Text.PlainText
                color: Theme.textTertiary
                font.family: Theme.fontFamily
                font.pixelSize: 13
                renderType: Text.QtRendering
            }

            // Circular horizontal Cover-Flow carousel (never leaves blank slots at index 0).
            PathView {
                id: strip
                visible: WallpaperService.folder.count > 0
                anchors.top: header.bottom
                anchors.topMargin: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                clip: true

                model: WallpaperService.folder
                pathItemCount: Math.min(5, Math.max(1, WallpaperService.folder.count))
                interactive: false
                highlightRangeMode: PathView.StrictlyEnforceRange
                preferredHighlightBegin: 0.5
                preferredHighlightEnd: 0.5
                highlightMoveDuration: 220

                onCurrentIndexChanged: {
                    if (currentIndex >= 0 && currentIndex !== root.currentIdx)
                        root.currentIdx = currentIndex;
                }

                path: Path {
                    startX: -12
                    startY: strip.height / 2
                    PathAttribute { name: "slideScale"; value: 0.78 }
                    PathAttribute { name: "slideOpacity"; value: 0.42 }
                    PathAttribute { name: "slideZ"; value: 1 }

                    PathLine {
                        x: strip.width / 2
                        y: strip.height / 2
                    }
                    PathAttribute { name: "slideScale"; value: 1.0 }
                    PathAttribute { name: "slideOpacity"; value: 1.0 }
                    PathAttribute { name: "slideZ"; value: 4 }

                    PathLine {
                        x: strip.width + 12
                        y: strip.height / 2
                    }
                    PathAttribute { name: "slideScale"; value: 0.78 }
                    PathAttribute { name: "slideOpacity"; value: 0.42 }
                    PathAttribute { name: "slideZ"; value: 1 }
                }

                delegate: Item {
                    id: slide
                    required property int index
                    required property string filePath
                    required property string fileName

                    width: win.thumbWidth + 16
                    height: strip.height

                    readonly property bool isCurrent: index === root.currentIdx
                    readonly property bool isApplied: filePath === WallpaperService.current
                    readonly property string thumbPath: WallpaperThumbs.pathFor(filePath)
                    property bool useThumb: true
                    onThumbPathChanged: useThumb = true

                    readonly property string imgSource: (useThumb && thumbPath !== "")
                        ? ("file://" + thumbPath)
                        : ("file://" + filePath)

                    scale: PathView.slideScale
                    opacity: PathView.slideOpacity
                    z: PathView.slideZ

                    // True rounded thumbnail corners via MultiEffect mask (lickintosh WallpaperThumb pattern)
                    Item {
                        id: thumbArea
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -7
                        width: win.thumbWidth
                        height: win.thumbHeight

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            antialiasing: true
                            color: Theme.tileBg
                        }

                        Item {
                            id: thumbMask
                            anchors.fill: parent
                            visible: false
                            layer.enabled: true
                            layer.smooth: true
                            layer.samples: 4
                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                antialiasing: true
                                color: "#FFFFFF"
                            }
                        }

                        Image {
                            id: thumbImg
                            anchors.fill: parent
                            source: slide.imgSource
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            sourceSize: Qt.size(win.thumbWidth * 2, win.thumbHeight * 2)
                            opacity: status === Image.Ready ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }

                            onStatusChanged: {
                                if (status === Image.Error && slide.useThumb)
                                    slide.useThumb = false;
                            }

                            layer.enabled: true
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: thumbMask
                            }
                        }

                        // Subtle hover wash for unselected slides
                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            antialiasing: true
                            color: Qt.rgba(1, 1, 1, (!slide.isCurrent && slideMa.containsMouse) ? 0.14 : 0)
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        // Concentric flush selection border: inner edge radius (14 - 2) == image radius (12).
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: slide.isCurrent ? -2 : -1
                            radius: slide.isCurrent ? 14 : 13
                            antialiasing: true
                            color: "transparent"
                            border.width: slide.isCurrent ? 2 : (slideMa.containsMouse ? 1 : 0)
                            border.color: slide.isCurrent
                                ? (slide.isApplied ? Theme.accent : Theme.textPrimary)
                                : Theme.hoverBgStrong
                            Behavior on border.color { ColorAnimation { duration: 130 } }
                        }

                        // Applied checkmark badge
                        Rectangle {
                            visible: slide.isApplied
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 7
                            width: 20
                            height: 20
                            radius: 10
                            antialiasing: true
                            color: Theme.accent
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.35)

                            StatusIcons {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                kind: "check"
                                strokeColor: Theme.accentInk
                            }
                        }
                    }

                    Text {
                        anchors.top: thumbArea.bottom
                        anchors.topMargin: 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: thumbArea.width
                        horizontalAlignment: Text.AlignHCenter
                        text: slide.fileName.replace(/\.[^.]+$/, "")
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        color: slide.isCurrent ? Theme.textPrimary : Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: slide.isCurrent ? Font.DemiBold : Font.Normal
                        renderType: Text.QtRendering
                    }

                    MouseArea {
                        id: slideMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.applyIndex(slide.index)
                    }
                }
            }

            // Passive wheel catcher steps the circular carousel smoothly.
            MouseArea {
                anchors.top: header.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                acceptedButtons: Qt.NoButton
                onWheel: (e) => {
                    const delta = e.angleDelta.y !== 0 ? e.angleDelta.y : e.pixelDelta.y;
                    if (delta !== 0)
                        root.step(delta < 0 ? 1 : -1);
                }
            }
        }
    }
}
