import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import ".."
import "../topbar"

// Top-right macOS Tahoe frosted glass HUD for Volume, Brightness, and Caps Lock.
// Volume is reactive via PipeWire; Brightness & Caps Lock trigger via IPC from keybinds.
PanelWindow {
    id: host

    property string kind: "volume"    // "volume" | "brightness" | "capslock"
    property real value: 0
    property bool muted: false
    property bool capsOn: false
    property bool showing: false
    property bool ready: false

    readonly property string headerLabel: {
        if (kind === "brightness") return "Display";
        const out = ShellState.activeOutputLabel;
        return (out && out.length > 0 && out !== "No Output") ? out : "Sound";
    }

    anchors { top: true; right: true }
    margins { top: 40; right: 12 }
    implicitWidth: 320
    implicitHeight: 72
    visible: host.showing || osdCard.opacity > 0.01
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    BackgroundEffect.blurRegion: Region { item: osdCard; radius: osdCard.radius }
    mask: Region {}

    onShowingChanged: {
        if (showing) {
            hideAnim.stop();
            showAnim.restart();
        } else {
            showAnim.stop();
            hideAnim.restart();
        }
    }

    ParallelAnimation {
        id: showAnim
        NumberAnimation {
            target: osdCard; property: "opacity"; to: 1; duration: 140
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
        NumberAnimation {
            target: osdCard; property: "scale"; to: 1.0; duration: 220
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
        }
        NumberAnimation {
            target: osdCard; property: "y"; to: 0; duration: 220
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
        }
    }

    ParallelAnimation {
        id: hideAnim
        NumberAnimation { target: osdCard; property: "opacity"; to: 0; duration: 160; easing.type: Easing.InCubic }
        NumberAnimation { target: osdCard; property: "scale"; to: 0.94; duration: 160; easing.type: Easing.InCubic }
        NumberAnimation { target: osdCard; property: "y"; to: -6; duration: 160; easing.type: Easing.InCubic }
    }

    Timer {
        interval: 1200
        running: true
        onTriggered: host.ready = true
    }

    Timer {
        id: hideTimer
        interval: 1500
        onTriggered: host.showing = false
    }

    // ---- Volume (reactive via PipeWire default sink, real % from wpctl) ----
    property var sink: Pipewire.defaultAudioSink
    PwObjectTracker {
        objects: host.sink ? [host.sink] : []
    }

    readonly property real _nodeVol: (sink && sink.audio) ? (sink.audio.volume ?? -1) : -1
    readonly property bool _nodeMuted: (sink && sink.audio) ? (sink.audio.muted ?? false) : false
    on_NodeVolChanged: if (_nodeVol >= 0) volumeProbe.running = true
    on_NodeMutedChanged: if (_nodeVol >= 0) volumeProbe.running = true

    Process {
        id: volumeProbe
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /Volume:\s*([0-9.]+)/.exec(text);
                if (!m) return;
                host.value = Math.max(0, Math.min(1, parseFloat(m[1])));
                host.muted = /\[MUTED\]/.test(text);
                if (host.ready && !ShellState.controlsOpen && !ShellState.draggingVolume) {
                    host.kind = "volume";
                    host.showing = true;
                    hideTimer.restart();
                }
            }
        }
    }

    // ---- Brightness (IPC from keybinds) ----
    Process {
        id: brightnessProbe
        command: ["sh", "-c", "b=$(brightnessctl get 2>/dev/null) || exit 1; m=$(cat /sys/class/backlight/*/max_brightness 2>/dev/null | head -1); [ -z \"$m\" ] && m=1; echo $(( (b * 100 + m / 2) / m ))"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /([0-9.]+)/.exec(text);
                if (!m) return;
                host.value = Math.max(0, Math.min(100, parseFloat(m[1]))) / 100;
                host.muted = false;
                if (!ShellState.controlsOpen && !ShellState.draggingBrightness) {
                    host.kind = "brightness";
                    host.showing = true;
                    hideTimer.restart();
                }
            }
        }
    }

    // ---- Caps Lock (IPC from non-consuming keybind; brief delay lets kernel toggle LED) ----
    Timer {
        id: capsDelay
        interval: 45
        onTriggered: capsProbe.running = true
    }

    Process {
        id: capsProbe
        command: ["sh", "-c", "cat /sys/class/leds/*capslock*/brightness 2>/dev/null | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v === "") return;
                host.kind = "capslock";
                host.capsOn = (v !== "0");
                host.showing = true;
                hideTimer.restart();
            }
        }
    }

    IpcHandler {
        target: "osd"
        function brightness(): void { brightnessProbe.running = true; }
        function volume(): void { host.ready = true; volumeProbe.running = true; }
        function capslock(): void { capsDelay.restart(); }
    }

    Rectangle {
        id: osdCard
        anchors.right: parent.right
        y: -6
        opacity: 0
        scale: 0.94
        transformOrigin: Item.TopRight
        width: host.kind === "capslock" ? (capsRow.implicitWidth + 32) : 320
        height: host.kind === "capslock" ? 46 : 72
        radius: host.kind === "capslock" ? 23 : 22
        color: Theme.panelBg
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: 220
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.spatialCurve
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: 220
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.spatialCurve
            }
        }
        Behavior on radius {
            NumberAnimation {
                duration: 220
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.spatialCurve
            }
        }

        GlassRim {
            anchors.fill: parent
            radius: osdCard.radius
            z: 10
        }

        // Two-row macOS Tahoe Volume / Brightness HUD
        Column {
            visible: host.kind !== "capslock"
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 11
            anchors.bottomMargin: 11
            spacing: 10

            Item {
                width: parent.width
                height: 20

                Text {
                    anchors.left: parent.left
                    anchors.right: pctText.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: host.headerLabel
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    renderType: Text.QtRendering
                }

                Text {
                    id: pctText
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(host.value * 100) + "%"
                    textFormat: Text.PlainText
                    color: host.muted ? Theme.textTertiary : Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }
            }

            Item {
                width: parent.width
                height: 18

                StatusIcons {
                    id: lowIcon
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13
                    kind: host.kind === "brightness" ? "sunSmall" : (host.muted ? "mute" : "volumeLow")
                    strokeColor: Theme.textSecondary
                }

                Rectangle {
                    anchors.left: lowIcon.right
                    anchors.leftMargin: 10
                    anchors.right: highIcon.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    height: 6
                    radius: 3
                    color: Theme.sliderTrack
                    border.width: 1
                    border.color: Theme.sliderTrackBorder

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(0, Math.min(parent.width, parent.width * host.value))
                        radius: 3
                        color: host.muted ? Theme.pillInactiveBg : "#F5F5F7"
                        Behavior on width {
                            NumberAnimation {
                                duration: 95
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.effectsCurve
                            }
                        }

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
                            height: 1
                            radius: 1
                            color: "#50ffffff"
                        }
                    }
                }

                StatusIcons {
                    id: highIcon
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15
                    height: 15
                    kind: host.kind === "brightness" ? "sunHuge" : "volume"
                    level: host.kind === "brightness" ? 1.0 : Math.max(0.55, host.value)
                    muted: host.muted
                    strokeColor: host.muted ? Theme.textTertiary : Theme.textPrimary
                }
            }
        }

        // Compact Caps Lock pill
        Row {
            id: capsRow
            visible: host.kind === "capslock"
            anchors.centerIn: parent
            spacing: 10

            StatusIcons {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                kind: "capslock"
                strokeColor: host.capsOn ? Theme.accent : Theme.textSecondary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: host.capsOn ? "Caps Lock On" : "Caps Lock Off"
                textFormat: Text.PlainText
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                renderType: Text.QtRendering
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: host.capsOn ? Theme.accent : "#48484E"
            }
        }
    }
}
