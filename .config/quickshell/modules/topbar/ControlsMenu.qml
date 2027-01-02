import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import ".."
import "../lock"
import "../notifications"

// Layer 2: macOS Tahoe / Quickintosh Control Center popover (Wi-Fi, Night Light, Keep Awake, Focus, Display, Sound + Outputs).
PanelWindow {
    id: root

    property bool opened: false
    property int anchorRightMargin: 10
    property int anchorY: 36
    signal closeRequested()

    // Navigation inside Control Center: "main" | "wifi" | "outputs"
    property string page: "main"
    property string targetInitialPage: "main"
    property bool allowHeightAnim: false
    property bool forwardNav: true
    property bool rescanning: false

    // Live audio + brightness state exposed so TopBar icons stay in sync.
    property real volumeValue: 0.4
    property bool volumeMuted: false
    property real brightnessValue: 1.0
    property bool draggingVolume: false
    property bool draggingBrightness: false
    property bool scrollingVolume: false
    property bool scrollingBrightness: false

    // Night Light (hyprsunset CTM): 4500K default, 2500K..6000K adjustable on wheel
    property bool nightEnabled: false
    property int nightTemp: 4500
    property int _spawnTemp: 4500
    property bool nightReady: false
    property int _nightRetries: 0

    // Safe snapshot list of PipeWire output sinks ({ id, name, description, isDefault }).
    property var outputsSnapshot: []
    property string activeOutputLabel: "No Output"

    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property var wifiDevice: {
        const devs = Networking.devices.values;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].type === DeviceType.Wifi)
                return devs[i];
        }
        return null;
    }
    readonly property var activeWifi: {
        if (!wifiDevice || !wifiEnabled) return null;
        const nets = wifiDevice.networks.values;
        for (let i = 0; i < nets.length; i++) {
            if (nets[i] && nets[i].connected)
                return nets[i];
        }
        return null;
    }
    readonly property string activeWifiName: activeWifi ? activeWifi.name : ""
    readonly property real activeWifiStrength: activeWifi ? (activeWifi.signalStrength ?? 1.0) : 0.0
    readonly property string wifiState: {
        if (!wifiDevice) return wifiEnabled ? "unavailable" : "off";
        if (!wifiEnabled) return "off";
        if (activeWifi) return "connected";
        return "disconnected";
    }
    readonly property var sortedWifiNetworks: {
        if (!wifiDevice || !wifiEnabled) return [];
        const raw = wifiDevice.networks.values;
        const byName = {};
        for (let i = 0; i < raw.length; i++) {
            const n = raw[i];
            if (!n || !n.name) continue;
            const prev = byName[n.name];
            if (!prev || n.connected || (!prev.connected && (n.signalStrength ?? 0) > (prev.signalStrength ?? 0)))
                byName[n.name] = n;
        }
        const list = Object.values(byName);
        list.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return (b.signalStrength ?? 0) - (a.signalStrength ?? 0);
        });
        return list;
    }

    property string passwordSsid: ""

    Binding {
        target: ShellState
        property: "controlsOpen"
        value: root.opened
    }
    Binding {
        target: ShellState
        property: "draggingVolume"
        value: root.draggingVolume
    }
    Binding {
        target: ShellState
        property: "draggingBrightness"
        value: root.draggingBrightness
    }
    Binding {
        target: ShellState
        property: "activeOutputLabel"
        value: root.activeOutputLabel
    }

    Binding {
        target: root.wifiDevice
        property: "scannerEnabled"
        when: !!root.wifiDevice
        value: root.opened && root.page === "wifi" && root.wifiEnabled
    }

    property var sink: Pipewire.defaultAudioSink
    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    readonly property real _nodeVol: (sink && sink.audio) ? (sink.audio.volume ?? -1) : -1
    readonly property bool _nodeMuted: (sink && sink.audio) ? (sink.audio.muted ?? false) : false

    on_NodeVolChanged: if (_nodeVol >= 0 && !draggingVolume && !scrollingVolume) volumeProbe.running = true
    on_NodeMutedChanged: if (_nodeVol >= 0 && !draggingVolume && !scrollingVolume) volumeProbe.running = true
    onSinkChanged: rebuildOutputs()

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() { Qt.callLater(root.rebuildOutputs); }
    }

    function rebuildOutputs() {
        const nodes = Pipewire.nodes.values;
        const defId = root.sink ? root.sink.id : -1;
        const list = [];
        let activeDesc = "";
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.audio && !n.isStream && n.isSink) {
                const desc = (n.description && n.description.length > 0)
                    ? n.description
                    : ((n.nickname && n.nickname.length > 0) ? n.nickname : (n.name || "Output"));
                const isDef = n.id === defId;
                if (isDef) activeDesc = desc;
                list.push({
                    id: n.id,
                    name: n.name || "",
                    description: desc,
                    isDefault: isDef
                });
            }
        }
        root.outputsSnapshot = list;
        root.activeOutputLabel = activeDesc || (root.sink ? (root.sink.description || root.sink.nickname || root.sink.name || "Default Output") : "No Output");
    }

    function selectOutput(nodeId) {
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            if (nodes[i] && nodes[i].id === nodeId) {
                Pipewire.preferredDefaultAudioSink = nodes[i];
                break;
            }
        }
        defaultSinkFallback.command = ["wpctl", "set-default", String(nodeId)];
        defaultSinkFallback.running = true;
    }

    Component.onCompleted: {
        volumeProbe.running = true;
        brightnessProbe.running = true;
        loadNightLight.running = true;
        rebuildOutputs();
    }

    Component.onDestruction: {
        nightRespawnTimer.stop();
        nightUnlockSyncTimer.stop();
        hyprsunsetProc.running = false;
    }

    onOpenedChanged: {
        if (opened) {
            hideAnim.stop();
            allowHeightAnim = false;
            forwardNav = true;
            page = targetInitialPage || "main";
            passwordSsid = "";
            volumeProbe.running = true;
            brightnessProbe.running = true;
            rebuildOutputs();
            openAnim.restart();
            Qt.callLater(() => { allowHeightAnim = true; });
        } else {
            allowHeightAnim = false;
            openAnim.stop();
            if (visible)
                hideAnim.restart();
            targetInitialPage = "main";
            passwordSsid = "";
        }
    }

    function switchPage(next) {
        if (next === page) return;
        forwardNav = (next !== "main");
        passwordSsid = "";
        page = next;
    }

    function rescanWifi() {
        if (!wifiEnabled || !wifiDevice) return;
        rescanning = true;
        rescanSpinTimer.restart();
        wifiDevice.scannerEnabled = false;
        wifiDevice.scannerEnabled = true;
        rescanProc.running = true;
    }

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
    }

    Process {
        id: openSettingsProc
        command: ["qs", "ipc", "call", "settings", "open"]
    }

    Timer {
        id: rescanSpinTimer
        interval: 900
        onTriggered: root.rescanning = false
    }

    function refreshBrightness() {
        if (!draggingBrightness && !scrollingBrightness)
            brightnessProbe.running = true;
    }

    function toggleMute() {
        muteToggler.running = true;
    }

    function toggleWifi() {
        Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function saveNightLight() {
        if (!nightReady) return;
        saveNightProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.cache/quickshell\" && printf %s \"$1\" > \"$HOME/.cache/quickshell/nightlight.json\"",
            "sh", JSON.stringify({ enabled: nightEnabled, temp: nightTemp })
        ];
        saveNightProc.running = true;
    }

    function toggleNightLight() {
        applyNightLight(!nightEnabled, nightTemp);
    }

    function syncHyprsunsetProcess() {
        if (root.nightEnabled) {
            if (!hyprsunsetProc.running) {
                root._spawnTemp = root.nightTemp;
                hyprsunsetProc.running = true;
            }
        } else {
            nightRespawnTimer.stop();
            nightUnlockSyncTimer.stop();
            if (hyprsunsetProc.running)
                hyprsunsetProc.running = false;
        }
    }

    function applyNightLight(enabled, temp) {
        const clampedTemp = Math.max(2500, Math.min(6000, Math.round(temp)));
        const nextEnabled = !!enabled;
        const wasEnabled = nightEnabled;
        root._nightRetries = 0;
        if (nextEnabled && !wasEnabled)
            _spawnTemp = clampedTemp;
        const tempChanged = (clampedTemp !== nightTemp);
        nightTemp = clampedTemp;
        nightEnabled = nextEnabled;
        saveNightLight();
        syncHyprsunsetProcess();
        if (wasEnabled && nextEnabled && tempChanged && hyprsunsetProc.running) {
            tempApplyProc.command = ["hyprctl", "hyprsunset", "temperature", String(nightTemp)];
            tempApplyProc.running = true;
        }
    }

    onNightEnabledChanged: {
        ShellState.nightEnabled = nightEnabled;
        syncHyprsunsetProcess();
    }
    onNightTempChanged: ShellState.nightTemp = nightTemp

    Connections {
        target: ShellState
        function onNightLightSetRequested(enabled, temp) {
            root.applyNightLight(enabled, temp);
        }
    }

    Connections {
        target: LockState
        function onLockedChanged() {
            if (!LockState.locked && root.nightEnabled) {
                root._nightRetries = 0;
                nightUnlockSyncTimer.restart();
            }
        }
    }

    function stepNightTemp(deltaY) {
        if (!deltaY) return;
        // Scroll down cooler (+250K), scroll up warmer (-250K) so up feels like turning Night Light up.
        const dir = deltaY > 0 ? -1 : 1;
        const next = Math.max(2500, Math.min(6000, nightTemp + dir * 250));
        if (next === nightTemp) return;
        nightTemp = next;
        saveNightLight();
        if (nightEnabled) {
            if (!hyprsunsetProc.running) {
                root._spawnTemp = nightTemp;
                hyprsunsetProc.running = true;
            } else {
                tempApplyProc.command = ["hyprctl", "hyprsunset", "temperature", String(nightTemp)];
                tempApplyProc.running = true;
            }
        }
    }

    Process {
        id: loadNightLight
        command: ["sh", "-c", "cat \"$HOME/.cache/quickshell/nightlight.json\" 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            id: nightOut
            onStreamFinished: {
                try {
                    const data = JSON.parse(nightOut.text.trim() || "{}");
                    if (typeof data.temp === "number") {
                        root.nightTemp = Math.max(2500, Math.min(6000, Math.round(data.temp)));
                        root._spawnTemp = root.nightTemp;
                    }
                    if (typeof data.enabled === "boolean")
                        root.nightEnabled = data.enabled;
                } catch (e) {}
                root.nightReady = true;
                if (root.nightEnabled && !hyprsunsetProc.running)
                    hyprsunsetProc.running = true;
            }
        }
    }

    Process { id: saveNightProc }

    Process {
        id: tempApplyProc
        onExited: (code) => {
            if (code !== 0 && root.nightEnabled && root._nightRetries < 5) {
                root._nightRetries += 1;
                root._spawnTemp = root.nightTemp;
                hyprsunsetProc.running = false;
                nightRespawnTimer.restart();
            }
        }
    }

    Timer {
        id: nightRespawnTimer
        interval: 250
        onTriggered: {
            if (root.nightEnabled && !hyprsunsetProc.running) {
                root._spawnTemp = root.nightTemp;
                hyprsunsetProc.running = true;
            }
        }
    }

    Timer {
        id: nightUnlockSyncTimer
        interval: 350
        onTriggered: {
            if (!LockState.locked && root.nightEnabled) {
                root._spawnTemp = root.nightTemp;
                hyprsunsetProc.running = false;
                nightRespawnTimer.restart();
            }
        }
    }

    Process {
        id: hyprsunsetProc
        command: [
            "sh", "-c",
            "pkill -x hyprsunset 2>/dev/null || true; sleep 0.08; exec hyprsunset -t \"$1\"",
            "sh", String(root._spawnTemp)
        ]
        onExited: (code) => {
            if (root.nightEnabled && root._nightRetries < 5) {
                root._nightRetries += 1;
                nightRespawnTimer.restart();
            }
        }
    }

    function connectWifi(net) {
        if (!net) return;
        if (net.connected) {
            net.disconnect();
            return;
        }
        if (net.known || net.security === WifiSecurityType.Open) {
            passwordSsid = "";
            net.connect();
        } else {
            passwordSsid = net.name;
            pskInput.text = "";
            Qt.callLater(() => pskInput.forceActiveFocus());
        }
    }

    function submitWifiPsk() {
        const psk = pskInput.text;
        if (!psk || !passwordSsid) return;
        const target = sortedWifiNetworks.find(n => n.name === passwordSsid);
        if (target) {
            target.connectWithPsk(psk);
            passwordSsid = "";
            pskInput.text = "";
        }
    }

    function stepVolume(deltaY, fine) {
        if (!deltaY) return;
        const dir = deltaY > 0 ? 1 : -1;
        const step = fine ? 1 : 5;
        const curPct = Math.round(root.volumeValue * 100);
        const nextPct = Math.max(0, Math.min(100, curPct + dir * step));
        root.scrollingVolume = true;
        root.volumeMuted = false;
        root.volumeValue = nextPct / 100;
        volumeScrollLock.restart();
        volumeWriteTimer.restart();
    }

    function stepBrightness(deltaY, fine) {
        if (!deltaY) return;
        const dir = deltaY > 0 ? 1 : -1;
        const step = fine ? 1 : 5;
        const curPct = Math.max(1, Math.round(root.brightnessValue * 100));
        const nextPct = (dir > 0 && !fine && curPct <= 1)
            ? 5
            : Math.max(1, Math.min(100, curPct + dir * step));
        root.scrollingBrightness = true;
        root.brightnessValue = nextPct / 100;
        brightnessScrollLock.restart();
        brightnessWriteTimer.restart();
    }

    Timer {
        id: volumeScrollLock
        interval: 260
        onTriggered: {
            root.scrollingVolume = false;
            volumeProbe.running = true;
        }
    }

    Timer {
        id: brightnessScrollLock
        interval: 260
        onTriggered: {
            root.scrollingBrightness = false;
            brightnessProbe.running = true;
        }
    }

    Process {
        id: defaultSinkFallback
        onExited: {
            root.rebuildOutputs();
            volumeProbe.running = true;
        }
    }

    Process {
        id: volumeProbe
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = /Volume:\s*([0-9.]+)/.exec(text);
                if (!match || root.draggingVolume || root.scrollingVolume)
                    return;
                root.volumeValue = Math.max(0, Math.min(1, parseFloat(match[1])));
                root.volumeMuted = /\[MUTED\]/.test(text);
            }
        }
    }

    Process {
        id: brightnessProbe
        command: [
            "sh", "-c",
            "b=$(brightnessctl get 2>/dev/null) || exit 1; " +
            "m=$(cat /sys/class/backlight/*/max_brightness 2>/dev/null | head -1); " +
            "[ -z \"$m\" ] && m=1; " +
            "echo $(( (b * 100 + m / 2) / m ))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = /([0-9]+)/.exec(text);
                if (!match || root.draggingBrightness || root.scrollingBrightness)
                    return;
                root.brightnessValue = Math.max(0.01, Math.min(1, parseInt(match[1], 10) / 100));
            }
        }
    }

    Process {
        id: volumeWriter
        command: [
            "sh", "-c",
            "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ " +
            Math.round(root.volumeValue * 100) + "%"
        ]
        onExited: if (!root.draggingVolume && !root.scrollingVolume) volumeProbe.running = true
    }

    Process {
        id: muteToggler
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
        onExited: volumeProbe.running = true
    }

    Process {
        id: brightnessWriter
        command: [
            "sh", "/home/pranav/.config/hypr/scripts/brightness.sh",
            "set", String(Math.max(1, Math.round(root.brightnessValue * 100)))
        ]
        onExited: if (!root.draggingBrightness && !root.scrollingBrightness) brightnessProbe.running = true
    }

    Timer {
        id: volumeWriteTimer
        interval: 45
        onTriggered: volumeWriter.running = true
    }

    Timer {
        id: brightnessWriteTimer
        interval: 45
        onTriggered: brightnessWriter.running = true
    }

    // Strict 4-column macOS Tahoe grid: 4*66 + 3*10 = 294 inner, + 2*12 padding = 318 total.
    readonly property int cellSize: 66
    readonly property int gridGap: 10
    readonly property int outerPad: 12
    readonly property int innerWidth: 4 * cellSize + 3 * gridGap
    readonly property int cardWidth: innerWidth + 2 * outerPad
    readonly property int cardTargetHeight: {
        if (page === "wifi") return wifiPage.implicitHeight + 2 * outerPad;
        if (page === "outputs") return outputsPage.implicitHeight + 2 * outerPad;
        return mainPage.implicitHeight + 2 * outerPad;
    }

    visible: opened || hideAnim.running
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:controls-menu"
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    implicitWidth: cardWidth
    implicitHeight: 460
    mask: Region { item: card }
    BackgroundEffect.blurRegion: Region { item: card; radius: 24 }
    anchors { top: true; right: true }
    margins { top: anchorY; right: anchorRightMargin }

    HyprlandFocusGrab {
        windows: [root]
        active: root.opened
        onCleared: root.closeRequested()
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: card; property: "opacity"; from: 0; to: 1; duration: 140
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
        NumberAnimation {
            target: card; property: "scale"; from: 0.96; to: 1.0; duration: Theme.panelOpenDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
        }
        NumberAnimation {
            target: card; property: "y"; from: -6; to: 0; duration: Theme.panelOpenDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
        }
    }

    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 0; duration: 180; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "scale"; to: 0.96; duration: 180; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "y"; to: -4; duration: 180; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                if (!root.opened)
                    root.page = "main";
            }
        }
    }

    // Subpage container with staged fade-out (100ms) and delayed fade-in (60ms delay) so text never clips on morph.
    component PageSlot: Column {
        id: slot
        required property bool active
        property real inactiveOffsetX: 12

        opacity: active ? 1 : 0
        x: active ? root.outerPad : (root.outerPad + inactiveOffsetX)
        y: root.outerPad
        width: card.width - 2 * root.outerPad
        visible: opacity > 0.01

        onActiveChanged: {
            if (!root.allowHeightAnim) {
                enterAnim.stop();
                exitAnim.stop();
                opacity = active ? 1 : 0;
                x = active ? root.outerPad : (root.outerPad + inactiveOffsetX);
                return;
            }
            if (active) {
                exitAnim.stop();
                enterAnim.restart();
            } else {
                enterAnim.stop();
                exitAnim.restart();
            }
        }

        NumberAnimation {
            id: exitAnim
            target: slot; property: "opacity"; to: 0; duration: 100
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }

        SequentialAnimation {
            id: enterAnim
            PauseAnimation { duration: 60 }
            ParallelAnimation {
                NumberAnimation {
                    target: slot; property: "opacity"; to: 1; duration: Theme.fadeDuration
                    easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
                }
                NumberAnimation {
                    target: slot; property: "x"; to: root.outerPad; duration: 240
                    easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
                }
            }
        }
    }

    // macOS Tahoe liquid-glass slider built with QtQuick.Shapes (CurveRenderer) for subpixel pill crispness.
    component TahoeSlider: Item {
        id: slider
        required property real value
        property real minRatio: 0.0
        property string minIcon: "volumeLow"
        property string maxIcon: "volume"
        property bool muted: false

        signal moved(real newValue)
        signal released()
        signal scrolled(int deltaY, bool fine)

        implicitHeight: 24

        readonly property real ratio: Math.max(0, Math.min(1, value))
        property real handleW: sliderMouse.pressed ? 31 : 26
        property real handleH: sliderMouse.pressed ? 21 : 18

        Behavior on handleW {
            NumberAnimation {
                duration: 120
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.effectsCurve
            }
        }
        Behavior on handleH {
            NumberAnimation {
                duration: 120
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.effectsCurve
            }
        }

        function ratioFromX(x) {
            const left = trackWrap.x;
            const span = Math.max(1, trackWrap.width);
            return Math.max(minRatio, Math.min(1, (x - left) / span));
        }

        StatusIcons {
            id: leftEp
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            kind: slider.minIcon
            level: 0.25
            strokeColor: Theme.textSecondary
        }

        StatusIcons {
            id: rightEp
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            kind: slider.maxIcon
            level: 1.0
            strokeColor: Theme.textSecondary
        }

        Item {
            id: trackWrap
            anchors.left: leftEp.right
            anchors.leftMargin: 10
            anchors.right: rightEp.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            height: 24

            // 6px frosted glass track
            Rectangle {
                id: track
                anchors.left: parent.left
                anchors.right: parent.right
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
                    width: Math.max(0, Math.min(parent.width, slider.ratio * parent.width))
                    radius: 3
                    color: slider.muted ? Theme.pillInactiveBg : Theme.sliderFill

                    Behavior on width {
                        enabled: !sliderMouse.pressed
                        NumberAnimation {
                            duration: 110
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
                        color: "#55ffffff"
                    }
                }
            }

            // Subpixel CurveRenderer pill handle (translucent glass while pressed so track shows through)
            Item {
                id: knobWrap
                width: slider.handleW
                height: slider.handleH
                x: Math.max(0, Math.min(parent.width - width, slider.ratio * (parent.width - width)))
                anchors.verticalCenter: parent.verticalCenter

                readonly property real r: height / 2
                readonly property real innerR: Math.max(0, (height - 1) / 2)

                // Soft shadow beneath pill
                Shape {
                    x: 0
                    y: 1.5
                    width: knobWrap.width
                    height: knobWrap.height
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: Qt.rgba(0, 0, 0, 0.30)
                        strokeWidth: -1
                        startX: knobWrap.r; startY: 0
                        PathLine { x: knobWrap.width - knobWrap.r; y: 0 }
                        PathArc { x: knobWrap.width; y: knobWrap.r; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                        PathArc { x: knobWrap.width - knobWrap.r; y: knobWrap.height; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                        PathLine { x: knobWrap.r; y: knobWrap.height }
                        PathArc { x: 0; y: knobWrap.r; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                        PathArc { x: knobWrap.r; y: 0; radiusX: knobWrap.r; radiusY: knobWrap.r; direction: PathArc.Clockwise }
                    }
                }

                // Liquid-glass pill body + specular top segment
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: sliderMouse.pressed ? Qt.rgba(1, 1, 1, 0.55) : "#F2F2F7"
                        strokeWidth: 1
                        strokeColor: Qt.rgba(1, 1, 1, sliderMouse.pressed ? 0.85 : 0.72)
                        startX: 0.5 + knobWrap.innerR; startY: 0.5
                        PathLine { x: knobWrap.width - 0.5 - knobWrap.innerR; y: 0.5 }
                        PathArc { x: knobWrap.width - 0.5; y: 0.5 + knobWrap.innerR; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }
                        PathArc { x: knobWrap.width - 0.5 - knobWrap.innerR; y: knobWrap.height - 0.5; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }
                        PathLine { x: 0.5 + knobWrap.innerR; y: knobWrap.height - 0.5 }
                        PathArc { x: 0.5; y: 0.5 + knobWrap.innerR; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }
                        PathArc { x: 0.5 + knobWrap.innerR; y: 0.5; radiusX: knobWrap.innerR; radiusY: knobWrap.innerR; direction: PathArc.Clockwise }

                        Behavior on fillColor { ColorAnimation { duration: 110 } }
                    }

                    // 1px top specular highlight strictly spanning straight segment (h/2 to w - h/2)
                    ShapePath {
                        fillColor: "transparent"
                        strokeWidth: 1
                        capStyle: ShapePath.RoundCap
                        strokeColor: Qt.rgba(1, 1, 1, sliderMouse.pressed ? 0.95 : 0.92)
                        startX: knobWrap.height / 2
                        startY: 1.0
                        PathLine {
                            x: Math.max(knobWrap.height / 2, knobWrap.width - knobWrap.height / 2)
                            y: 1.0
                        }
                    }
                }
            }
        }

        MouseArea {
            id: sliderMouse
            anchors.fill: parent
            anchors.topMargin: -4
            anchors.bottomMargin: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (e) => slider.moved(slider.ratioFromX(e.x))
            onPositionChanged: (e) => { if (pressed) slider.moved(slider.ratioFromX(e.x)); }
            onReleased: slider.released()
            onWheel: (e) => {
                const dy = e.angleDelta.y !== 0 ? e.angleDelta.y : e.pixelDelta.y;
                slider.scrolled(dy, (e.modifiers & Qt.AltModifier) !== 0);
            }
        }
    }

    // Outer frosted macOS Tahoe Control Center surface
    Rectangle {
        id: card
        anchors.left: parent.left
        anchors.right: parent.right
        y: 0
        height: Math.min(454, root.cardTargetHeight)
        radius: 24
        color: Theme.panelBg
        clip: true
        opacity: 0
        transformOrigin: Item.TopRight
        focus: root.opened && root.passwordSsid === ""

        Behavior on height {
            enabled: root.allowHeightAnim
            NumberAnimation {
                duration: 280
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.spatialCurve
            }
        }

        GlassRim {
            anchors.fill: parent
            radius: card.radius
            z: 20
        }

        Keys.onEscapePressed: {
            if (root.passwordSsid !== "")
                root.passwordSsid = "";
            else if (root.page !== "main")
                root.switchPage("main");
            else
                root.closeRequested();
        }

        // ---------------- PAGE 1: MAIN CONTROL CENTER (4-COLUMN GRID) ----------------
        PageSlot {
            id: mainPage
            active: root.page === "main"
            inactiveOffsetX: -12
            spacing: root.gridGap

            // Row 1 (height 66): 2x1 Wi-Fi pill + 1x1 Night Light + 1x1 Keep Awake
            Row {
                width: parent.width
                height: 66
                spacing: root.gridGap

                // 2x1 Wi-Fi pill (142x66)
                Rectangle {
                    id: wifiCard
                    width: 2 * root.cellSize + root.gridGap
                    height: 66
                    radius: 33
                    color: Theme.tileBg
                    clip: true

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: wifiCardMa.pressed
                            ? Theme.pressedAccentBg
                            : (wifiCardMa.containsMouse ? Theme.tileHoverBg : "transparent")
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                        topColor: Qt.rgba(1, 1, 1, 0.20)
                        bottomColor: Qt.rgba(1, 1, 1, 0.05)
                    }

                    MouseArea {
                        id: wifiCardMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.switchPage("wifi")
                    }

                    Rectangle {
                        id: wifiToggleBtn
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        height: 38
                        radius: 19
                        z: 3
                        color: root.wifiEnabled
                            ? (wifiToggleMa.containsMouse ? Theme.accentHover : Theme.accent)
                            : (wifiToggleMa.containsMouse ? Theme.hoverBgStrong : Theme.pillInactiveBg)
                        Behavior on color { ColorAnimation { duration: 130 } }

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 17
                            height: 17
                            kind: "wifi"
                            wifiState: root.wifiState
                            level: root.activeWifiStrength
                            strokeColor: root.wifiEnabled ? Theme.accentInk : Theme.textSecondary
                        }

                        MouseArea {
                            id: wifiToggleMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleWifi()
                        }
                    }

                    Column {
                        anchors.left: wifiToggleBtn.right
                        anchors.leftMargin: 9
                        anchors.right: wifiChevron.left
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            text: "Wi-Fi"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            renderType: Text.QtRendering
                        }

                        Text {
                            width: parent.width
                            text: root.wifiState === "off"
                                ? "Off"
                                : (root.wifiState === "unavailable"
                                    ? "No Wi-Fi Adapter"
                                    : (root.wifiState === "connected" ? root.activeWifiName : "Not Connected"))
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 8
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            renderType: Text.QtRendering
                        }
                    }

                    StatusIcons {
                        id: wifiChevron
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 11
                        height: 11
                        kind: "arrowRight"
                        strokeColor: Theme.textTertiary
                    }
                }

                // 1x1 Night Light circular toggle (66x66, wheel adjusts 2500K-6000K)
                Rectangle {
                    id: nightCard
                    width: root.cellSize
                    height: 66
                    radius: 33
                    color: root.nightEnabled ? Theme.tileLitBg : Theme.tileBg
                    clip: true
                    Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve } }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: root.nightEnabled
                            ? (nightMa.containsMouse ? Qt.rgba(0, 0, 0, 0.06) : "transparent")
                            : (nightMa.containsMouse ? Theme.tileHoverBg : "transparent")
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                        topColor: root.nightEnabled ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.20)
                        bottomColor: root.nightEnabled ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.05)
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 2

                        StatusIcons {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 19
                            height: 19
                            kind: "nightLight"
                            strokeColor: root.nightEnabled ? "#C26B00" : Theme.textPrimary
                        }

                        Text {
                            visible: root.nightEnabled
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.nightTemp + "K"
                            textFormat: Text.PlainText
                            color: "#3A3A3C"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                    }

                    MouseArea {
                        id: nightMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleNightLight()
                        onWheel: (e) => {
                            const dy = e.angleDelta.y !== 0 ? e.angleDelta.y : e.pixelDelta.y;
                            root.stepNightTemp(dy);
                        }
                    }
                }

                // 1x1 Keep Awake circular toggle (66x66)
                Rectangle {
                    id: caffCard
                    width: root.cellSize
                    height: 66
                    radius: 33
                    color: Caffeine.enabled ? Theme.tileLitBg : Theme.tileBg
                    clip: true
                    Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve } }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Caffeine.enabled
                            ? (caffMa.containsMouse ? Qt.rgba(0, 0, 0, 0.06) : "transparent")
                            : (caffMa.containsMouse ? Theme.tileHoverBg : "transparent")
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                        topColor: Caffeine.enabled ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.20)
                        bottomColor: Caffeine.enabled ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.05)
                    }

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 19
                        height: 19
                        kind: "coffee"
                        strokeColor: Caffeine.enabled ? Theme.tileLitInk : Theme.textPrimary
                    }

                    MouseArea {
                        id: caffMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Caffeine.toggle()
                    }
                }
            }

            // Row 2 (height 54): 2x1 Focus / DND pill + 2x1 Settings quick-launch pill
            Row {
                width: parent.width
                height: 54
                spacing: root.gridGap

                // 2x1 Focus / DND pill (142x54)
                Rectangle {
                    width: 2 * root.cellSize + root.gridGap
                    height: 54
                    radius: 27
                    color: Theme.tileBg
                    clip: true

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: dndTileMa.containsMouse ? Theme.tileHoverBg : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                        topColor: Qt.rgba(1, 1, 1, 0.20)
                        bottomColor: Qt.rgba(1, 1, 1, 0.05)
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 9
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 36
                            height: 36
                            radius: 18
                            color: NotificationService.doNotDisturb ? Theme.indigo : Theme.pillInactiveBg
                            Behavior on color { ColorAnimation { duration: 140 } }

                            StatusIcons {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                kind: "moon"
                                strokeColor: NotificationService.doNotDisturb ? "#FFFFFF" : Theme.textSecondary
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                text: "Focus"
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }

                            Text {
                                text: NotificationService.doNotDisturb ? "On" : "Off"
                                textFormat: Text.PlainText
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                renderType: Text.QtRendering
                            }
                        }
                    }

                    MouseArea {
                        id: dndTileMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotificationService.toggleDnd()
                    }
                }

                // 2x1 Settings quick-launch pill (142x54)
                Rectangle {
                    id: settingsTile
                    width: 2 * root.cellSize + root.gridGap
                    height: 54
                    radius: 27
                    color: Theme.tileBg
                    clip: true

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: settingsTileMa.pressed
                            ? Theme.pressedAccentBg
                            : (settingsTileMa.containsMouse ? Theme.tileHoverBg : "transparent")
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    GlassRim {
                        anchors.fill: parent
                        radius: parent.radius
                        topColor: Qt.rgba(1, 1, 1, 0.20)
                        bottomColor: Qt.rgba(1, 1, 1, 0.05)
                    }

                    Rectangle {
                        id: settingsTileIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34
                        radius: 17
                        color: Theme.pillInactiveBg

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            kind: "settings"
                            strokeColor: Theme.textPrimary
                        }
                    }

                    Column {
                        anchors.left: settingsTileIcon.right
                        anchors.leftMargin: 7
                        anchors.right: settingsTileChevron.left
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            text: "Settings"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            renderType: Text.QtRendering
                        }

                        Text {
                            anchors.left: parent.left
                            width: Math.max(parent.width, implicitWidth)
                            text: "System"
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            font.letterSpacing: -0.1
                            renderType: Text.QtRendering
                        }
                    }

                    StatusIcons {
                        id: settingsTileChevron
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10
                        height: 10
                        kind: "arrowRight"
                        strokeColor: Theme.textTertiary
                    }

                    MouseArea {
                        id: settingsTileMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.closeRequested();
                            openSettingsProc.running = true;
                        }
                    }
                }
            }

            // Row 3 (4x1 Display Card)
            Rectangle {
                width: parent.width
                height: displayCol.implicitHeight + 24
                radius: 16
                color: Theme.tileBg
                clip: true

                GlassRim {
                    anchors.fill: parent
                    radius: parent.radius
                    topColor: Qt.rgba(1, 1, 1, 0.20)
                    bottomColor: Qt.rgba(1, 1, 1, 0.05)
                }

                Column {
                    id: displayCol
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 12
                    spacing: 8

                    Item {
                        width: parent.width
                        height: 18

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Display"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            renderType: Text.QtRendering
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.max(1, Math.round(root.brightnessValue * 100)) + "%"
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                    }

                    TahoeSlider {
                        width: parent.width
                        minIcon: "brightness"
                        maxIcon: "brightness"
                        minRatio: 0.01
                        value: root.brightnessValue
                        onMoved: (val) => {
                            root.draggingBrightness = true;
                            root.brightnessValue = val;
                            brightnessWriteTimer.restart();
                        }
                        onReleased: {
                            root.draggingBrightness = false;
                            brightnessWriteTimer.stop();
                            brightnessWriter.running = true;
                        }
                        onScrolled: (dy, fine) => root.stepBrightness(dy, fine)
                    }
                }
            }

            // Row 4 (4x1 Sound Card — quiet subtitle + circular mute & output buttons, zero nested Output badge)
            Rectangle {
                width: parent.width
                height: soundCol.implicitHeight + 24
                radius: 16
                color: Theme.tileBg
                clip: true

                GlassRim {
                    anchors.fill: parent
                    radius: parent.radius
                    topColor: Qt.rgba(1, 1, 1, 0.20)
                    bottomColor: Qt.rgba(1, 1, 1, 0.05)
                }

                Column {
                    id: soundCol
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 12
                    spacing: 8

                    Item {
                        width: parent.width
                        height: 30

                        Column {
                            anchors.left: parent.left
                            anchors.right: soundActions.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0

                            Text {
                                text: "Sound"
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }

                            Text {
                                width: parent.width
                                text: root.activeOutputLabel
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                renderType: Text.QtRendering
                            }
                        }

                        Row {
                            id: soundActions
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                width: 26
                                height: 26
                                radius: 13
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.volumeMuted ? Theme.accent : (muteMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    kind: "mute"
                                    strokeColor: root.volumeMuted ? Theme.accentInk : Theme.textSecondary
                                }

                                MouseArea {
                                    id: muteMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleMute()
                                }
                            }

                            Rectangle {
                                width: 26
                                height: 26
                                radius: 13
                                anchors.verticalCenter: parent.verticalCenter
                                color: airplayMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg
                                Behavior on color { ColorAnimation { duration: 120 } }

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    kind: "airplay"
                                    strokeColor: Theme.textPrimary
                                }

                                MouseArea {
                                    id: airplayMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.switchPage("outputs")
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(root.volumeValue * 100) + "%"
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

                    TahoeSlider {
                        width: parent.width
                        minIcon: "volumeLow"
                        maxIcon: "volume"
                        value: root.volumeValue
                        muted: root.volumeMuted
                        onMoved: (val) => {
                            root.draggingVolume = true;
                            root.volumeMuted = false;
                            root.volumeValue = val;
                            volumeWriteTimer.restart();
                        }
                        onReleased: {
                            root.draggingVolume = false;
                            volumeWriteTimer.stop();
                            volumeWriter.running = true;
                        }
                        onScrolled: (dy, fine) => root.stepVolume(dy, fine)
                    }
                }
            }

            Rectangle {
                id: powerCard
                width: parent.width
                height: 98
                radius: 16
                color: Theme.tileBg
                readonly property var choices: [
                    { label: "Low Power", icon: "power-saver", profile: PowerProfile.PowerSaver },
                    { label: "Balanced", icon: "balanced", profile: PowerProfile.Balanced },
                    { label: "Performance", icon: "performance", profile: PowerProfile.Performance }
                ].slice(0, PowerProfiles.hasPerformanceProfile ? 3 : 2)

                GlassRim {
                    anchors.fill: parent
                    radius: parent.radius
                    topColor: "#33ffffff"
                    bottomColor: "#0dffffff"
                }

                Text {
                    x: 12
                    y: 12
                    text: "Power Mode"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    x: 10
                    y: 36
                    width: parent.width - 20
                    height: 52
                    radius: 11
                    color: "#33000000"

                    Row {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 2

                        Repeater {
                            model: powerCard.choices
                            delegate: Rectangle {
                                id: choice
                                required property var modelData
                                readonly property bool selected: PowerProfiles.profile === modelData.profile
                                width: (parent.width - parent.spacing * (powerCard.choices.length - 1)) / powerCard.choices.length
                                height: parent.height
                                radius: 8
                                color: selected ? Theme.tileLitBg : modeMouse.containsMouse ? Theme.hoverBg : "transparent"
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    StatusIcons {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        kind: choice.modelData.icon
                                        width: 20
                                        height: 20
                                        strokeColor: choice.selected ? Theme.tileLitInk : Theme.textPrimary
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: choice.modelData.label
                                        color: choice.selected ? Theme.tileLitInk : Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: choice.selected ? Font.DemiBold : Font.Medium
                                    }
                                }

                                MouseArea {
                                    id: modeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (!choice.selected) PowerProfiles.profile = choice.modelData.profile
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------- PAGE 2: WI-FI PICKER ----------------
        PageSlot {
            id: wifiPage
            active: root.page === "wifi"
            inactiveOffsetX: 12
            spacing: 8

            Item {
                width: parent.width
                height: 28

                Rectangle {
                    id: wifiBackBtn
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 13
                    color: wifiBackMa.containsMouse ? Theme.hoverBgStrong : "transparent"

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        kind: "back"
                        strokeColor: Theme.textPrimary
                    }

                    MouseArea {
                        id: wifiBackMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.switchPage("main")
                    }
                }

                Text {
                    anchors.left: wifiBackBtn.right
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Wi-Fi"
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    renderType: Text.QtRendering
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        id: wifiRefreshBtn
                        visible: root.wifiEnabled
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26
                        height: 26
                        radius: 13
                        color: wifiRefreshMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg

                        StatusIcons {
                            id: refreshGlyph
                            anchors.centerIn: parent
                            width: 13
                            height: 13
                            kind: "refresh"
                            strokeColor: Theme.textPrimary

                            RotationAnimation on rotation {
                                running: root.rescanning
                                from: 0
                                to: 360
                                duration: 700
                                loops: Animation.Infinite
                                onRunningChanged: if (!running) refreshGlyph.rotation = 0
                            }
                        }

                        MouseArea {
                            id: wifiRefreshMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.rescanWifi()
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        height: 22
                        radius: 11
                        color: root.wifiEnabled ? Theme.accent : Theme.pillInactiveBg
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Rectangle {
                            width: 18
                            height: 18
                            radius: 9
                            y: 2
                            x: root.wifiEnabled ? 18 : 2
                            color: root.wifiEnabled ? Theme.accentInk : "#FFFFFF"
                            Behavior on x {
                                NumberAnimation {
                                    duration: 180
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.spatialCurve
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleWifi()
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.divider
            }

            Rectangle {
                visible: root.passwordSsid !== ""
                width: parent.width
                height: 68
                radius: 14
                color: Theme.tileBg
                clip: true

                GlassRim {
                    anchors.fill: parent
                    radius: parent.radius
                    topColor: Qt.rgba(1, 1, 1, 0.20)
                    bottomColor: Qt.rgba(1, 1, 1, 0.05)
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    Text {
                        text: "Password for " + root.passwordSsid
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        width: parent.width
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        renderType: Text.QtRendering
                    }

                    Rectangle {
                        width: parent.width
                        height: 26
                        radius: 8
                        color: Theme.inputBg
                        border.width: 1
                        border.color: Theme.accent

                        TextInput {
                            id: pskInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            clip: true
                            Keys.onReturnPressed: root.submitWifiPsk()
                            Keys.onEnterPressed: root.submitWifiPsk()
                            Keys.onEscapePressed: root.passwordSsid = ""
                        }
                    }
                }
            }

            Text {
                visible: !root.wifiEnabled || root.sortedWifiNetworks.length === 0
                width: parent.width
                height: 44
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                text: !root.wifiEnabled ? "Wi-Fi is turned off" : "Scanning for networks…"
                textFormat: Text.PlainText
                color: Theme.textTertiary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                renderType: Text.QtRendering
            }

            Flickable {
                visible: root.wifiEnabled && root.sortedWifiNetworks.length > 0
                width: parent.width
                height: Math.min(root.passwordSsid !== "" ? 260 : 328, wifiListCol.implicitHeight)
                contentWidth: width
                contentHeight: wifiListCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: wifiListCol
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: root.sortedWifiNetworks

                        delegate: Rectangle {
                            id: wifiRow
                            required property var modelData
                            width: wifiListCol.width
                            height: 36
                            radius: 12
                            color: wifiRowMa.containsMouse ? Theme.tileHoverBg : "transparent"

                            Rectangle {
                                id: wifiDot
                                anchors.left: parent.left
                                anchors.leftMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                color: wifiRow.modelData.connected ? Theme.accent : Theme.pillInactiveBg

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 14
                                    kind: "wifiSignal"
                                    level: wifiRow.modelData.signalStrength ?? 0.5
                                    strokeColor: wifiRow.modelData.connected ? Theme.accentInk : Theme.textSecondary
                                }
                            }

                            Text {
                                anchors.left: wifiDot.right
                                anchors.leftMargin: 10
                                anchors.right: wifiBadges.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: wifiRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: wifiRow.modelData.connected ? Font.DemiBold : Font.Normal
                                renderType: Text.QtRendering
                            }

                            Row {
                                id: wifiBadges
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                StatusIcons {
                                    visible: wifiRow.modelData.security !== WifiSecurityType.Open
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 11
                                    height: 11
                                    kind: "lock"
                                    strokeColor: Theme.textTertiary
                                }

                                StatusIcons {
                                    visible: wifiRow.modelData.connected
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12
                                    height: 12
                                    kind: "check"
                                    strokeColor: Theme.accent
                                }
                            }

                            MouseArea {
                                id: wifiRowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.connectWifi(wifiRow.modelData)
                            }
                        }
                    }
                }
            }
        }

        // ---------------- PAGE 3: SOUND + OUTPUT PICKER ----------------
        PageSlot {
            id: outputsPage
            active: root.page === "outputs"
            inactiveOffsetX: 12
            spacing: 10

            Item {
                width: parent.width
                height: 28

                Rectangle {
                    id: outBackBtn
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 13
                    color: outBackMa.containsMouse ? Theme.hoverBgStrong : "transparent"

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        kind: "back"
                        strokeColor: Theme.textPrimary
                    }

                    MouseArea {
                        id: outBackMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.switchPage("main")
                    }
                }

                Text {
                    anchors.left: outBackBtn.right
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Sound"
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    renderType: Text.QtRendering
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: root.volumeMuted ? Theme.accent : (outMuteMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 13
                            height: 13
                            kind: "mute"
                            strokeColor: root.volumeMuted ? Theme.accentInk : Theme.textSecondary
                        }

                        MouseArea {
                            id: outMuteMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleMute()
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(root.volumeValue * 100) + "%"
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

            TahoeSlider {
                width: parent.width
                minIcon: "volumeLow"
                maxIcon: "volume"
                value: root.volumeValue
                muted: root.volumeMuted
                onMoved: (val) => {
                    root.draggingVolume = true;
                    root.volumeMuted = false;
                    root.volumeValue = val;
                    volumeWriteTimer.restart();
                }
                onReleased: {
                    root.draggingVolume = false;
                    volumeWriteTimer.stop();
                    volumeWriter.running = true;
                }
                onScrolled: (dy, fine) => root.stepVolume(dy, fine)
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.divider
            }

            Text {
                text: "Output"
                textFormat: Text.PlainText
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
                renderType: Text.QtRendering
            }

            Column {
                width: parent.width
                spacing: 3

                Repeater {
                    model: root.outputsSnapshot

                    delegate: Rectangle {
                        id: outRow
                        required property var modelData
                        width: parent.width
                        height: 38
                        radius: 12
                        color: outRowMa.containsMouse ? Theme.tileHoverBg : "transparent"

                        Rectangle {
                            id: outDot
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
                                kind: "volume"
                                level: 0.8
                                strokeColor: outRow.modelData.isDefault ? Theme.accentInk : Theme.textSecondary
                            }
                        }

                        Text {
                            anchors.left: outDot.right
                            anchors.leftMargin: 10
                            anchors.right: outCheck.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: outRow.modelData.description
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: outRow.modelData.isDefault ? Font.DemiBold : Font.Normal
                            renderType: Text.QtRendering
                        }

                        StatusIcons {
                            id: outCheck
                            visible: outRow.modelData.isDefault
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            kind: "check"
                            strokeColor: Theme.accent
                        }

                        MouseArea {
                            id: outRowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectOutput(outRow.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
