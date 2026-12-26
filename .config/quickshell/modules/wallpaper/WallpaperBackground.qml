import QtQuick
import Quickshell
import Quickshell.Wayland

// In-shell wallpaper surface per monitor: two fixed slots with GPU swww-style
// ShaderEffect transitions (grow / outer / wipe / wave / fade) and zero idle shader cost.
Scope {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: host
            required property var modelData
            screen: modelData

            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "quickshell:wallpaper-bg"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            readonly property string wanted: WallpaperService.current !== ""
                ? ("file://" + WallpaperService.current)
                : ""

            property bool hasDisplayed: false
            property bool front: false // false => slotA visible, true => slotB visible
            property bool pending: false
            property bool animating: false
            property real progress: 1.0
            property point activeOrigin: Qt.point(0.5, 0.5)
            property int activeMode: 0

            function modeIndex(name) {
                switch (name) {
                case "outer": return 1;
                case "wipe":  return 2;
                case "wave":  return 3;
                case "fade":  return 4;
                default:      return 0;
                }
            }

            function show(url) {
                if (!url)
                    return;
                const target = host.front ? slotA : slotB;
                if (target.source === url && target.status === Image.Ready) {
                    host.pending = true;
                    host.flipIfReady();
                    return;
                }
                target.source = url;
                host.pending = true;
                host.flipIfReady();
            }

            function flipIfReady() {
                if (!host.pending)
                    return;
                const target = host.front ? slotA : slotB;
                if (target.status !== Image.Ready)
                    return;
                host.pending = false;

                if (!host.hasDisplayed) {
                    host.front = !host.front;
                    host.hasDisplayed = true;
                    host.animating = false;
                    host.progress = 1.0;
                    return;
                }

                // Start swww-style GPU transition from current slot -> target slot.
                transAnim.stop();
                host.activeMode = host.modeIndex(WallpaperService.transition);
                host.activeOrigin = WallpaperService.transitionOrigin;
                host.progress = 0.0;
                host.animating = true;
                transAnim.restart();
            }

            onWantedChanged: host.show(host.wanted)
            Component.onCompleted: host.show(host.wanted)

            NumberAnimation {
                id: transAnim
                target: host
                property: "progress"
                from: 0.0
                to: 1.0
                duration: host.activeMode === 4 ? 420 : 720
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.22, 1.0, 0.36, 1.0, 1.0, 1.0]
                onFinished: {
                    host.front = !host.front;
                    host.animating = false;
                }
            }

            Image {
                id: slotA
                anchors.fill: parent
                z: host.front ? 0 : 1
                visible: host.animating || !host.front
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                layer.enabled: host.animating
                layer.smooth: true
                onStatusChanged: host.flipIfReady()
            }

            Image {
                id: slotB
                anchors.fill: parent
                z: host.front ? 1 : 0
                visible: host.animating || host.front
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                layer.enabled: host.animating
                layer.smooth: true
                onStatusChanged: host.flipIfReady()
            }

            ShaderEffect {
                id: transitionFx
                anchors.fill: parent
                z: 2
                visible: host.animating

                property var oldTex: host.front ? slotB : slotA
                property var newTex: host.front ? slotA : slotB
                property real progress: host.progress
                property real aspect: width > 0 && height > 0 ? (width / height) : 1.7778
                property real feather: host.activeMode === 3 ? 0.08 : 0.06
                property real angle: 30.0 * Math.PI / 180.0
                property point origin: host.activeOrigin
                property int mode: host.activeMode

                fragmentShader: Qt.resolvedUrl("wallpaper-transition.frag.qsb")
            }
        }
    }
}
