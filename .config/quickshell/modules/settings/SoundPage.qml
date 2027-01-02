pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".."
import "../topbar"

// macOS Tahoe Sound preference pane: output/input volume, live mic meter, device pickers, and per-app mixer.
Item {
    id: root
    property bool outputReady: false
    property bool inputReady: false
    property bool appsReady: false
    readonly property bool initialLoading: !outputReady || !inputReady || !appsReady

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight

    property real outputVolume: 0.5
    property bool outputMuted: false
    property real inputVolume: 0.5
    property bool inputMuted: false
    property real micLevel: 0.0

    readonly property int groupRadius: 12
    readonly property int rowRadius: 8
    readonly property int rowOuterInset: groupRadius - rowRadius
    readonly property int groupPadding: 16

    property bool draggingOutput: false
    property bool draggingInput: false
    property bool scrollingOutput: false
    property bool scrollingInput: false
    property int draggingAppId: -1

    property var outputDevices: []
    property var inputDevices: []
    property var appStreams: []    // [ { id, name, media, volume, muted } ]

    property var sink: Pipewire.defaultAudioSink
    property var source: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: {
            const tracked = [];
            if (root.sink) tracked.push(root.sink);
            if (root.source) tracked.push(root.source);
            return tracked;
        }
    }

    readonly property real _sinkVol: (sink && sink.audio) ? (sink.audio.volume ?? -1) : -1
    readonly property bool _sinkMuted: (sink && sink.audio) ? (sink.audio.muted ?? false) : false
    readonly property real _sourceVol: (source && source.audio) ? (source.audio.volume ?? -1) : -1
    readonly property bool _sourceMuted: (source && source.audio) ? (source.audio.muted ?? false) : false

    on_SinkVolChanged: if (_sinkVol >= 0 && !draggingOutput && !scrollingOutput) outputProbe.running = true
    on_SinkMutedChanged: if (_sinkVol >= 0 && !draggingOutput && !scrollingOutput) outputProbe.running = true
    on_SourceVolChanged: if (_sourceVol >= 0 && !draggingInput && !scrollingInput) inputProbe.running = true
    on_SourceMutedChanged: if (_sourceVol >= 0 && !draggingInput && !scrollingInput) inputProbe.running = true

    onSinkChanged: {
        rebuildDevices();
        outputProbe.running = true;
    }

    onSourceChanged: {
        rebuildDevices();
        inputProbe.running = true;
    }

    onInputMutedChanged: if (inputMuted) micLevel = 0

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() { Qt.callLater(root.rebuildDevices); }
    }

    Component.onCompleted: {
        rebuildDevices();
        outputProbe.running = true;
        inputProbe.running = true;
        appsProbe.running = true;
    }

    Component.onDestruction: {
        appsTimer.stop();
        micMeterProc.running = false;
    }

    function nodeLabel(node, fallback) {
        if (!node) return fallback;
        if (node.description && node.description.length > 0) return node.description;
        if (node.nickname && node.nickname.length > 0) return node.nickname;
        if (node.name && node.name.length > 0) return node.name;
        return fallback;
    }

    function looksLikeHeadphones(node, desc) {
        const hay = String(desc || "") + " " + String((node && node.name) || "");
        return /headphone|headset|airpods|earbud|earphone/i.test(hay);
    }

    function rebuildDevices() {
        const nodes = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        const sinkId = root.sink ? root.sink.id : -1;
        const sourceId = root.source ? root.source.id : -1;
        const outs = [];
        const ins = [];

        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (!n || !n.audio || n.isStream)
                continue;
            const nodeName = n.name || "";
            if (n.isSink) {
                const desc = nodeLabel(n, "Output");
                outs.push({
                    id: n.id,
                    name: nodeName,
                    description: desc,
                    isDefault: n.id === sinkId,
                    headphones: looksLikeHeadphones(n, desc)
                });
            } else if (!/\.monitor$/i.test(nodeName)) {
                const desc = nodeLabel(n, "Input");
                ins.push({
                    id: n.id,
                    name: nodeName,
                    description: desc,
                    isDefault: n.id === sourceId,
                    headphones: false
                });
            }
        }

        root.outputDevices = outs;
        root.inputDevices = ins;
    }

    function selectOutput(nodeId) {
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            if (nodes[i] && nodes[i].id === nodeId) {
                Pipewire.preferredDefaultAudioSink = nodes[i];
                break;
            }
        }
        defaultSinkProc.command = ["wpctl", "set-default", String(nodeId)];
        defaultSinkProc.running = true;
    }

    function selectInput(nodeId) {
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            if (nodes[i] && nodes[i].id === nodeId) {
                Pipewire.preferredDefaultAudioSource = nodes[i];
                break;
            }
        }
        defaultSourceProc.command = ["wpctl", "set-default", String(nodeId)];
        defaultSourceProc.running = true;
    }

    function stepOutputVolume(deltaY, fine) {
        if (!deltaY) return;
        const dir = deltaY > 0 ? 1 : -1;
        const step = fine ? 1 : 5;
        const curPct = Math.round(root.outputVolume * 100);
        const nextPct = Math.max(0, Math.min(100, curPct + dir * step));
        root.scrollingOutput = true;
        root.outputMuted = false;
        root.outputVolume = nextPct / 100;
        outputScrollLock.restart();
        outputWriteTimer.restart();
    }

    function stepInputVolume(deltaY, fine) {
        if (!deltaY) return;
        const dir = deltaY > 0 ? 1 : -1;
        const step = fine ? 1 : 5;
        const curPct = Math.round(root.inputVolume * 100);
        const nextPct = Math.max(0, Math.min(100, curPct + dir * step));
        root.scrollingInput = true;
        root.inputMuted = false;
        root.inputVolume = nextPct / 100;
        inputScrollLock.restart();
        inputWriteTimer.restart();
    }

    function toggleOutputMute() { outputMuteToggler.running = true; }
    function toggleInputMute() { inputMuteToggler.running = true; }

    function setAppVolume(nodeId, val) {
        const list = root.appStreams.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === nodeId) {
                list[i] = Object.assign({}, list[i], { volume: val, muted: false });
                break;
            }
        }
        root.appStreams = list;
        appWriteTargetId = nodeId;
        appWriteTargetPct = Math.round(val * 100);
        appWriteTimer.restart();
    }

    function toggleAppMute(nodeId) {
        appMuteProc.command = ["wpctl", "set-mute", String(nodeId), "toggle"];
        appMuteProc.running = true;
    }

    property int appWriteTargetId: -1
    property int appWriteTargetPct: 50

    Process {
        id: defaultSinkProc
        onExited: { root.rebuildDevices(); outputProbe.running = true; }
    }

    Process {
        id: defaultSourceProc
        onExited: { root.rebuildDevices(); inputProbe.running = true; }
    }

    Process {
        id: outputProbe
        onExited: root.outputReady = true
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = /Volume:\s*([0-9.]+)/.exec(text);
                if (!match || root.draggingOutput || root.scrollingOutput) return;
                root.outputVolume = Math.max(0, Math.min(1, parseFloat(match[1])));
                root.outputMuted = /\[MUTED\]/.test(text);
            }
        }
    }

    Process {
        id: inputProbe
        onExited: root.inputReady = true
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = /Volume:\s*([0-9.]+)/.exec(text);
                if (!match || root.draggingInput || root.scrollingInput) return;
                root.inputVolume = Math.max(0, Math.min(1, parseFloat(match[1])));
                root.inputMuted = /\[MUTED\]/.test(text);
            }
        }
    }

    Process {
        id: outputWriter
        command: [
            "sh", "-c",
            "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ " +
            Math.round(root.outputVolume * 100) + "%"
        ]
        onExited: if (!root.draggingOutput && !root.scrollingOutput) outputProbe.running = true
    }

    Process {
        id: inputWriter
        command: [
            "sh", "-c",
            "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0; wpctl set-volume -l 1 @DEFAULT_AUDIO_SOURCE@ " +
            Math.round(root.inputVolume * 100) + "%"
        ]
        onExited: if (!root.draggingInput && !root.scrollingInput) inputProbe.running = true
    }

    Process {
        id: outputMuteToggler
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
        onExited: outputProbe.running = true
    }

    Process {
        id: inputMuteToggler
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
        onExited: inputProbe.running = true
    }

    Timer { id: outputWriteTimer; interval: 45; onTriggered: outputWriter.running = true }
    Timer { id: inputWriteTimer; interval: 45; onTriggered: inputWriter.running = true }
    Timer { id: outputScrollLock; interval: 260; onTriggered: { root.scrollingOutput = false; outputProbe.running = true; } }
    Timer { id: inputScrollLock; interval: 260; onTriggered: { root.scrollingInput = false; inputProbe.running = true; } }

    // Live ~16Hz mic input level monitor running strictly while Sound tab is open and unmuted.
    readonly property string _micScript: [
        "import array, math, signal, subprocess, sys",
        "p = subprocess.Popen(['parec', '--device=@DEFAULT_AUDIO_SOURCE@', '--format=s16le', '--channels=1', '--rate=8000', '--latency-msec=50'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)",
        "def cleanup(*_): p.terminate(); sys.exit(0)",
        "signal.signal(signal.SIGTERM, cleanup)",
        "signal.signal(signal.SIGINT, cleanup)",
        "try:",
        "    while True:",
        "        buf = p.stdout.read(1000)",
        "        if not buf: break",
        "        arr = array.array('h'); arr.frombytes(buf)",
        "        peak = max((abs(x) for x in arr), default=0) / 32768.0",
        "        lvl = min(1.0, math.sqrt(peak) * 1.15)",
        "        sys.stdout.write(f'{lvl:.3f}\\n'); sys.stdout.flush()",
        "finally:",
        "    p.terminate()"
    ].join("\n")

    Process {
        id: micMeterProc
        running: root.visible && !root.inputMuted && root.inputDevices.length > 0
        command: ["python3", "-u", "-c", root._micScript]
        stdout: SplitParser {
            onRead: line => {
                if (root.inputMuted) {
                    root.micLevel = 0;
                    return;
                }
                const v = parseFloat(line.trim());
                if (!isNaN(v))
                    root.micLevel = Math.max(0, Math.min(1, v));
            }
        }
        onRunningChanged: if (!running) root.micLevel = 0
    }

    // Per-app audio streams via pw-dump + wpctl
    readonly property string _appsScript: [
        "import json, re, subprocess",
        "data = json.loads(subprocess.check_output(['pw-dump'], text=True))",
        "res = []",
        "for o in data:",
        "    if o.get('type') != 'PipeWire:Interface:Node': continue",
        "    props = o.get('info', {}).get('props', {})",
        "    if props.get('media.class') != 'Stream/Output/Audio': continue",
        "    nid = o.get('id')",
        "    app = props.get('application.name') or props.get('node.name') or f'Stream {nid}'",
        "    media = props.get('media.name') or ''",
        "    w = subprocess.run(['wpctl', 'get-volume', str(nid)], capture_output=True, text=True, check=False).stdout",
        "    m = re.search(r'Volume:\\s*([0-9.]+)', w)",
        "    vol = min(1.0, float(m.group(1))) if m else 1.0",
        "    muted = '[MUTED]' in w",
        "    res.append({'id': nid, 'name': app, 'media': media if media != app else '', 'volume': vol, 'muted': muted})",
        "res.sort(key=lambda x: (x['name'].lower(), x['id']))",
        "print(json.dumps(res))"
    ].join("\n")

    Timer {
        id: appsTimer
        interval: 2000
        repeat: true
        running: root.visible && root.draggingAppId < 0
        onTriggered: if (!appsProbe.running) appsProbe.running = true
    }

    Process {
        id: appsProbe
        onExited: root.appsReady = true
        command: ["python3", "-c", root._appsScript]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.draggingAppId >= 0) return;
                try {
                    const list = JSON.parse(text.trim() || "[]");
                    root.appStreams = Array.isArray(list) ? list : [];
                } catch (e) {}
            }
        }
    }

    Timer {
        id: appWriteTimer
        interval: 45
        onTriggered: {
            if (root.appWriteTargetId >= 0) {
                appVolWriter.command = [
                    "sh", "-c",
                    "wpctl set-mute \"$1\" 0; wpctl set-volume -l 1 \"$1\" \"$2\"",
                    "sh", String(root.appWriteTargetId), String(root.appWriteTargetPct) + "%"
                ];
                appVolWriter.running = true;
            }
        }
    }

    Process { id: appVolWriter }
    Process { id: appMuteProc; onExited: appsProbe.running = true }

    component MicIcon: Canvas {
        id: micCanvas
        property color ink: Theme.textPrimary
        property bool muted: false
        implicitWidth: 14
        implicitHeight: 16
        antialiasing: true
        onInkChanged: requestPaint()
        onMutedChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height, cx = w * 0.5;
            ctx.strokeStyle = ink;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.lineWidth = Math.max(1.25, Math.min(w, h) * 0.105);
            const r = w * 0.21, top = h * 0.06, bodyH = h * 0.56;
            ctx.beginPath();
            ctx.moveTo(cx - r, top + r);
            ctx.arc(cx, top + r, r, Math.PI, 2 * Math.PI);
            ctx.lineTo(cx + r, top + bodyH - r);
            ctx.arc(cx, top + bodyH - r, r, 0, Math.PI);
            ctx.closePath();
            ctx.stroke();
            const cradleR = w * 0.33, cradleY = h * 0.49;
            ctx.beginPath();
            ctx.arc(cx, cradleY, cradleR, 0, Math.PI);
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(cx, cradleY + cradleR);
            ctx.lineTo(cx, h * 0.89);
            ctx.moveTo(cx - w * 0.2, h * 0.89);
            ctx.lineTo(cx + w * 0.2, h * 0.89);
            ctx.stroke();
            if (muted) {
                ctx.beginPath();
                ctx.moveTo(w * 0.12, h * 0.9);
                ctx.lineTo(w * 0.88, h * 0.1);
                ctx.stroke();
            }
        }
    }

    component MuteButton: Rectangle {
        id: muteBtn
        property bool muted: false
        property bool mic: false
        signal clicked()

        width: 26
        height: 26
        radius: 13
        color: muted ? Theme.accent : (muteMouse.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
        Behavior on color { ColorAnimation { duration: 120 } }

        StatusIcons {
            visible: !muteBtn.mic
            anchors.centerIn: parent
            width: 14
            height: 14
            kind: muteBtn.muted ? "mute" : "volume"
            level: 0.8
            strokeColor: muteBtn.muted ? Theme.accentInk : Theme.textSecondary
        }

        MicIcon {
            visible: muteBtn.mic
            anchors.centerIn: parent
            width: 14
            height: 16
            ink: muteBtn.muted ? Theme.accentInk : Theme.textSecondary
            muted: muteBtn.muted
        }

        MouseArea {
            id: muteMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: muteBtn.clicked()
        }
    }

    Column {
        id: content
        width: parent.width
        spacing: 14

        // ---------------- OUTPUT ----------------
        SettingsCard {
            tint: "#e4567d"
            spacing: 10

            SettingsSectionHeader { title: "Output"; icon: "volume"; ink: "#ff92a8" }

            Row {
                id: outputVolumeRow
                width: parent.width
                height: 28
                spacing: 10

                Text {
                    id: outputVolumeLabel
                    anchors.verticalCenter: parent.verticalCenter
                    width: 96
                    text: "Output Volume"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                }

                MuteButton {
                    id: outputMuteBtn
                    anchors.verticalCenter: parent.verticalCenter
                    muted: root.outputMuted
                    onClicked: root.toggleOutputMute()
                }

                SettingsSlider {
                    anchors.verticalCenter: parent.verticalCenter
                    width: outputVolumeRow.width - outputVolumeLabel.width
                        - outputMuteBtn.width - outputPct.width - 3 * outputVolumeRow.spacing
                    value: root.outputVolume
                    muted: root.outputMuted
                    showMinEndpoint: false
                    maxIcon: "volume"
                    onMoved: val => {
                        root.draggingOutput = true;
                        root.outputMuted = false;
                        root.outputVolume = val;
                        outputWriteTimer.restart();
                    }
                    onReleased: {
                        root.draggingOutput = false;
                        outputWriteTimer.stop();
                        outputWriter.running = true;
                    }
                    onScrolled: (dy, fine) => root.stepOutputVolume(dy, fine)
                }

                Text {
                    id: outputPct
                    anchors.verticalCenter: parent.verticalCenter
                    width: 38
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(root.outputVolume * 100) + "%"
                    textFormat: Text.PlainText
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            SettingsSectionHeader { title: "Output Device" }

            Column {
                id: outputList
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.outputDevices

                    delegate: Item {
                        id: outRow
                        required property var modelData
                        width: outputList.width
                        height: 40

                        Rectangle {
                            x: root.rowOuterInset - root.groupPadding
                            width: outRow.width + 2 * (root.groupPadding - root.rowOuterInset)
                            height: outRow.height
                            radius: root.rowRadius
                            color: outMouse.containsMouse ? Theme.tileHoverBg : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        Rectangle {
                            id: outBadge
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 26
                            radius: 13
                            color: outRow.modelData.isDefault ? Theme.accent : Theme.pillInactiveBg

                            StatusIcons {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                kind: outRow.modelData.headphones ? "headphones" : "volume"
                                level: 0.8
                                strokeColor: outRow.modelData.isDefault ? Theme.accentInk : Theme.textSecondary
                            }
                        }

                        Text {
                            anchors.left: outBadge.right
                            anchors.leftMargin: 10
                            anchors.right: outCheck.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: outRow.modelData.description
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: outRow.modelData.isDefault ? Font.DemiBold : Font.Normal
                            renderType: Text.QtRendering
                        }

                        StatusIcons {
                            id: outCheck
                            visible: outRow.modelData.isDefault
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            kind: "check"
                            strokeColor: Theme.accent
                        }

                        MouseArea {
                            id: outMouse
                            x: root.rowOuterInset - root.groupPadding
                            width: outRow.width + 2 * (root.groupPadding - root.rowOuterInset)
                            height: outRow.height
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectOutput(outRow.modelData.id)
                        }
                    }
                }

                Text {
                    visible: root.outputDevices.length === 0
                    width: parent.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: "No output devices found"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    renderType: Text.QtRendering
                }
            }
        }

        // ---------------- INPUT + LIVE MIC LEVEL METER ----------------
        SettingsCard {
            tint: "#8965e7"
            spacing: 10

            SettingsSectionHeader { title: "Input"; icon: "settingsMic"; ink: "#bca7ff" }

            Row {
                id: inputVolumeRow
                width: parent.width
                height: 28
                spacing: 10

                Text {
                    id: inputVolumeLabel
                    anchors.verticalCenter: parent.verticalCenter
                    width: 96
                    text: "Input Volume"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                }

                MuteButton {
                    id: inputMuteBtn
                    anchors.verticalCenter: parent.verticalCenter
                    muted: root.inputMuted
                    mic: true
                    onClicked: root.toggleInputMute()
                }

                SettingsSlider {
                    anchors.verticalCenter: parent.verticalCenter
                    width: inputVolumeRow.width - inputVolumeLabel.width
                        - inputMuteBtn.width - inputPct.width - 3 * inputVolumeRow.spacing
                    value: root.inputVolume
                    muted: root.inputMuted
                    showMinEndpoint: false
                    mic: true
                    onMoved: val => {
                        root.draggingInput = true;
                        root.inputMuted = false;
                        root.inputVolume = val;
                        inputWriteTimer.restart();
                    }
                    onReleased: {
                        root.draggingInput = false;
                        inputWriteTimer.stop();
                        inputWriter.running = true;
                    }
                    onScrolled: (dy, fine) => root.stepInputVolume(dy, fine)
                }

                Text {
                    id: inputPct
                    anchors.verticalCenter: parent.verticalCenter
                    width: 38
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(root.inputVolume * 100) + "%"
                    textFormat: Text.PlainText
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }
            }

            // 16-segment live Input Level Meter
            Row {
                id: meterRow
                width: parent.width
                height: 20
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 96
                    text: "Input Level"
                    textFormat: Text.PlainText
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    renderType: Text.QtRendering
                }

                Item {
                    id: meterWrap
                    anchors.verticalCenter: parent.verticalCenter
                    width: meterRow.width - 96 - 48 - 20
                    height: 6

                    property real smoothLevel: root.micLevel
                    Behavior on smoothLevel { NumberAnimation { duration: 65; easing.type: Easing.OutQuad } }

                    Row {
                        anchors.fill: parent
                        spacing: 3

                        Repeater {
                            model: 16

                            delegate: Rectangle {
                                id: seg
                                required property int index
                                readonly property real threshold: (index + 1) / 16
                                readonly property bool lit: !root.inputMuted && meterWrap.smoothLevel >= (threshold - 0.04)

                                width: (meterWrap.width - 15 * 3) / 16
                                height: 6
                                radius: 3
                                color: {
                                    if (!lit) return Qt.rgba(1, 1, 1, 0.10);
                                    if (index >= 14) return "#FF453A";
                                    if (index >= 13) return "#FF9F0A";
                                    return "#30D158";
                                }
                                Behavior on color { ColorAnimation { duration: 55 } }
                            }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48
                    horizontalAlignment: Text.AlignRight
                    text: root.inputMuted ? "Muted" : (Math.round(meterWrap.smoothLevel * 100) + "%")
                    textFormat: Text.PlainText
                    color: root.inputMuted ? "#FF6961" : Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            SettingsSectionHeader { title: "Input Device" }

            Column {
                id: inputList
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.inputDevices

                    delegate: Item {
                        id: inRow
                        required property var modelData
                        width: inputList.width
                        height: 40

                        Rectangle {
                            x: root.rowOuterInset - root.groupPadding
                            width: inRow.width + 2 * (root.groupPadding - root.rowOuterInset)
                            height: inRow.height
                            radius: root.rowRadius
                            color: inMouse.containsMouse ? Theme.tileHoverBg : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        Rectangle {
                            id: inBadge
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 26
                            radius: 13
                            color: inRow.modelData.isDefault ? Theme.accent : Theme.pillInactiveBg

                            MicIcon {
                                anchors.centerIn: parent
                                width: 13
                                height: 15
                                ink: inRow.modelData.isDefault ? Theme.accentInk : Theme.textSecondary
                                muted: false
                            }
                        }

                        Text {
                            anchors.left: inBadge.right
                            anchors.leftMargin: 10
                            anchors.right: inCheck.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: inRow.modelData.description
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: inRow.modelData.isDefault ? Font.DemiBold : Font.Normal
                            renderType: Text.QtRendering
                        }

                        StatusIcons {
                            id: inCheck
                            visible: inRow.modelData.isDefault
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            kind: "check"
                            strokeColor: Theme.accent
                        }

                        MouseArea {
                            id: inMouse
                            x: root.rowOuterInset - root.groupPadding
                            width: inRow.width + 2 * (root.groupPadding - root.rowOuterInset)
                            height: inRow.height
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectInput(inRow.modelData.id)
                        }
                    }
                }

                Text {
                    visible: root.inputDevices.length === 0
                    width: parent.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: "No input devices found"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    renderType: Text.QtRendering
                }
            }
        }

        // ---------------- APPLICATIONS PER-APP VOLUME MIXER ----------------
        SettingsCard {
            spacing: 10

            SettingsSectionHeader { title: "Applications"; icon: "settingsMixer"; ink: "#87ceff" }

            Column {
                id: appsCol
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.appStreams

                    delegate: Row {
                        id: appRow
                        required property var modelData
                        width: appsCol.width
                        height: modelData.media !== "" ? 34 : 28
                        spacing: 10

                        Column {
                            id: appLabelCol
                            anchors.verticalCenter: parent.verticalCenter
                            width: 126
                            spacing: 0

                            Text {
                                width: parent.width
                                text: appRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                renderType: Text.QtRendering
                            }

                            Text {
                                visible: appRow.modelData.media !== ""
                                width: parent.width
                                text: appRow.modelData.media
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.textTertiary
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                renderType: Text.QtRendering
                            }
                        }

                        MuteButton {
                            id: appMuteBtn
                            anchors.verticalCenter: parent.verticalCenter
                            muted: appRow.modelData.muted
                            onClicked: root.toggleAppMute(appRow.modelData.id)
                        }

                        SettingsSlider {
                            anchors.verticalCenter: parent.verticalCenter
                            width: appRow.width - appLabelCol.width - appMuteBtn.width - appPct.width - 3 * appRow.spacing
                            showEndpoints: false
                            value: appRow.modelData.volume
                            muted: appRow.modelData.muted
                            onMoved: val => {
                                root.draggingAppId = appRow.modelData.id;
                                root.setAppVolume(appRow.modelData.id, val);
                            }
                            onReleased: {
                                root.draggingAppId = -1;
                                appsProbe.running = true;
                            }
                            onScrolled: (dy, fine) => {
                                const step = fine ? 0.01 : 0.05;
                                const next = Math.max(0, Math.min(1, appRow.modelData.volume + (dy > 0 ? step : -step)));
                                root.setAppVolume(appRow.modelData.id, next);
                            }
                        }

                        Text {
                            id: appPct
                            anchors.verticalCenter: parent.verticalCenter
                            width: 38
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(appRow.modelData.volume * 100) + "%"
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                    }
                }

                Text {
                    visible: root.appStreams.length === 0
                    width: parent.width
                    height: 30
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: "No apps currently playing audio"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    renderType: Text.QtRendering
                }
            }
        }
    }
}
