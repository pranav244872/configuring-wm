pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import ".."
import "../topbar"

// macOS Tahoe Displays preference pane: Hyprland monitors, brightness, Night Light, and Lock & Sleep timings.
Item {
    id: root
    property bool monitorsReady: false
    property bool brightnessReady: false
    readonly property bool initialLoading: !monitorsReady || !brightnessReady

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight

    property var monitors: []
    property bool hasBacklight: false
    property real brightnessValue: 1.0
    property bool draggingBrightness: false
    property bool scrollingBrightness: false
    property string monitorStatus: ""
    property bool monitorError: false
    property string openIdlePicker: ""

    property real tempSliderVal: (ShellState.nightTemp - 2500) / 3500
    property bool draggingTemp: false

    readonly property var lockOptions: [
        { label: "1 min",  secs: 60 },
        { label: "2 min",  secs: 120 },
        { label: "3 min",  secs: 180 },
        { label: "5 min",  secs: 300 },
        { label: "10 min", secs: 600 },
        { label: "15 min", secs: 900 },
        { label: "30 min", secs: 1800 },
        { label: "Never",  secs: 0 }
    ]

    readonly property var dimOptions: [
        { label: "2 min",  secs: 120 },
        { label: "5 min",  secs: 300 },
        { label: "10 min", secs: 600 },
        { label: "15 min", secs: 900 },
        { label: "30 min", secs: 1800 },
        { label: "1 hour", secs: 3600 },
        { label: "Never",  secs: 0 }
    ]

    readonly property var suspendOptions: [
        { label: "5 min",   secs: 300 },
        { label: "10 min",  secs: 600 },
        { label: "15 min",  secs: 900 },
        { label: "30 min",  secs: 1800 },
        { label: "1 hour",  secs: 3600 },
        { label: "2 hours", secs: 7200 },
        { label: "Never",   secs: 0 }
    ]

    function idleLabel(secs, options) {
        if (secs <= 0)
            return "Never";
        for (let i = 0; i < options.length; i++) {
            if (options[i].secs === secs)
                return options[i].label;
        }
        if (secs >= 3600 && secs % 3600 === 0) {
            const h = secs / 3600;
            return h === 1 ? "1 hour" : (h + " hours");
        }
        if (secs >= 60 && secs % 60 === 0)
            return (secs / 60) + " min";
        return secs + " s";
    }

    function _luaSafe(str) {
        return String(str || "").replace(/['\\\r\n]/g, "");
    }

    Connections {
        target: ShellState
        function onNightTempChanged() {
            if (!root.draggingTemp)
                root.tempSliderVal = Math.max(0, Math.min(1, (ShellState.nightTemp - 2500) / 3500));
        }
    }

    function applyMonitor(mon, modeStr, scaleVal) {
        if (!mon || !mon.name) return;
        const outName = _luaSafe(mon.name);
        const modeSpec = _luaSafe(modeStr || "preferred");
        const scaleSpec = _luaSafe(String(scaleVal));
        const luaCmd = "hl.monitor({ output = '" + outName
            + "', mode = '" + modeSpec
            + "', position = 'auto', scale = '" + scaleSpec + "' })";
        monApplyProc.command = ["hyprctl", "eval", luaCmd];
        monApplyProc.running = true;
    }

    function stepBrightness(deltaY, fine) {
        if (!deltaY || !root.hasBacklight) return;
        const dir = deltaY > 0 ? 1 : -1;
        const step = fine ? 1 : 5;
        const curPct = Math.max(1, Math.round(root.brightnessValue * 100));
        const nextPct = (dir > 0 && !fine && curPct <= 1) ? 5 : Math.max(1, Math.min(100, curPct + dir * step));
        root.scrollingBrightness = true;
        root.brightnessValue = nextPct / 100;
        brightScrollLock.restart();
        brightWriteTimer.restart();
    }

    Component.onCompleted: {
        monitorsProc.running = true;
        brightnessProbe.running = true;
    }

    Component.onDestruction: {
        brightWriteTimer.stop();
        brightScrollLock.stop();
        tempApplyTimer.stop();
        monRefreshTimer.stop();
        monNoteTimer.stop();
    }

    Process {
        id: monitorsProc
        onExited: root.monitorsReady = true
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text.trim() || "[]");
                    root.monitors = Array.isArray(list) ? list : [];
                } catch (e) {
                    root.monitors = [];
                }
            }
        }
    }

    Process {
        id: monApplyProc
        stdout: StdioCollector { id: monOut }
        stderr: StdioCollector { id: monErr }
        onExited: (code) => {
            const out = (monOut.text || "").trim();
            const err = (monErr.text || "").trim();
            const ok = (code === 0 && !/error|unknown/i.test(out));
            root.monitorError = !ok;
            root.monitorStatus = ok ? "Display configuration updated" : (err || out || "Failed to update display");
            monRefreshTimer.restart();
            monNoteTimer.restart();
        }
    }

    Timer {
        id: monRefreshTimer
        interval: 220
        onTriggered: monitorsProc.running = true
    }

    Timer {
        id: monNoteTimer
        interval: 2200
        onTriggered: root.monitorStatus = ""
    }

    Process {
        id: brightnessProbe
        command: [
            "sh", "-c",
            "b=$(brightnessctl get 2>/dev/null) || exit 1; " +
            "m=$(cat /sys/class/backlight/*/max_brightness 2>/dev/null | head -1); " +
            "[ -z \"$m\" ] && exit 1; " +
            "echo $(( (b * 100 + m / 2) / m ))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = /([0-9]+)/.exec(text);
                if (!match) {
                    root.hasBacklight = false;
                    return;
                }
                root.hasBacklight = true;
                if (!root.draggingBrightness && !root.scrollingBrightness)
                    root.brightnessValue = Math.max(0.01, Math.min(1, parseInt(match[1], 10) / 100));
            }
        }
        onExited: (code) => {
            root.brightnessReady = true
            if (code !== 0) root.hasBacklight = false;
        }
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
        id: brightWriteTimer
        interval: 45
        onTriggered: brightnessWriter.running = true
    }

    Timer {
        id: brightScrollLock
        interval: 260
        onTriggered: {
            root.scrollingBrightness = false;
            brightnessProbe.running = true;
        }
    }

    Timer {
        id: tempApplyTimer
        interval: 60
        onTriggered: {
            const k = Math.round(2500 + root.tempSliderVal * 3500);
            ShellState.nightLightSetRequested(ShellState.nightEnabled, k);
        }
    }

    Column {
        id: content
        width: parent.width
        spacing: 14

        // ---------------- CONNECTED MONITORS ----------------
        SettingsCard {
            tint: "#6394ff"
            spacing: 12

            SettingsSectionHeader {
                title: "Connected Displays"

                Text {
                    visible: root.monitorStatus !== ""
                    text: root.monitorStatus
                    textFormat: Text.PlainText
                    color: root.monitorError ? "#FF6961" : "#30D158"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    renderType: Text.QtRendering
                }
            }

            Repeater {
                model: root.monitors

                delegate: Column {
                    id: monCol
                    required property var modelData
                    required property int index

                    readonly property var modes: {
                        const raw = Array.isArray(monCol.modelData.availableModes) ? monCol.modelData.availableModes : [];
                        const seen = {};
                        const uniq = [];
                        for (let i = 0; i < raw.length; i++) {
                            if (raw[i] && !seen[raw[i]]) {
                                seen[raw[i]] = true;
                                uniq.push(raw[i]);
                            }
                        }
                        if (uniq.length > 0)
                            return uniq.slice(0, 12);
                        return [
                            monCol.modelData.width + "x" + monCol.modelData.height + "@"
                            + Number(monCol.modelData.refreshRate || 60).toFixed(2) + "Hz"
                        ];
                    }

                    readonly property string currentModeStr: {
                        const curRes = monCol.modelData.width + "x" + monCol.modelData.height + "@";
                        const curHz = Number(monCol.modelData.refreshRate || 60);
                        let best = "";
                        let bestDiff = 9999;
                        for (let i = 0; i < modes.length; i++) {
                            if (!modes[i].startsWith(curRes)) continue;
                            const hz = parseFloat(modes[i].split("@")[1] || "60");
                            const diff = Math.abs(hz - curHz);
                            if (diff < bestDiff) {
                                bestDiff = diff;
                                best = modes[i];
                            }
                        }
                        return best || (curRes + curHz.toFixed(2) + "Hz");
                    }

                    width: parent.width
                    spacing: 10

                    Rectangle {
                        visible: monCol.index > 0
                        width: parent.width
                        height: 1
                        color: Theme.divider
                    }

                    Item {
                        width: parent.width
                        height: 52

                        Rectangle {
                            id: monIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 68
                            height: 44
                            radius: 6
                            color: "#13151e"
                            border.width: 1
                            border.color: "#5067758f"

                            Image {
                                anchors.fill: parent
                                anchors.margins: 3
                                source: Qt.resolvedUrl("../../assets/icons/custom/settings-display.svg")
                                sourceSize: Qt.size(248, 152)
                                smooth: true
                                mipmap: true
                            }
                        }

                        Column {
                            anchors.left: monIcon.right
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: monCol.modelData.name + (monCol.modelData.description ? (" — " + monCol.modelData.description) : "")
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                width: parent.width
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }

                            Text {
                                text: monCol.modelData.width + " × " + monCol.modelData.height
                                    + " @ " + Math.round(monCol.modelData.refreshRate) + " Hz  •  Scale "
                                    + Number(monCol.modelData.scale || 1).toFixed(2).replace(/\.00$/, "") + "×"
                                textFormat: Text.PlainText
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }
                    }

                    // Scale selector pills
                    Item {
                        width: parent.width
                        height: 28

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Display Scale"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            renderType: Text.QtRendering
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Repeater {
                                model: [1.0, 1.25, 1.5, 2.0]

                                delegate: Rectangle {
                                    id: scalePill
                                    required property real modelData
                                    readonly property bool active: Math.abs(Number(monCol.modelData.scale || 1) - modelData) < 0.03

                                    implicitWidth: scaleTxt.implicitWidth + 16
                                    height: 24
                                    radius: 7
                                    color: active
                                        ? Theme.accent
                                        : (scaleMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
                                    Behavior on color { ColorAnimation { duration: 110 } }

                                    Text {
                                        id: scaleTxt
                                        anchors.centerIn: parent
                                        text: String(scalePill.modelData) + "×"
                                        textFormat: Text.PlainText
                                        color: scalePill.active ? Theme.accentInk : Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        renderType: Text.QtRendering
                                    }

                                    MouseArea {
                                        id: scaleMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.applyMonitor(monCol.modelData, monCol.currentModeStr, scalePill.modelData)
                                    }
                                }
                            }
                        }
                    }

                    // Resolution / Refresh Rate pills
                    Item {
                        width: parent.width
                        height: Math.max(28, modeFlow.implicitHeight)

                        Text {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.topMargin: 5
                            text: "Resolution & Refresh"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            renderType: Text.QtRendering
                        }

                        Flow {
                            id: modeFlow
                            anchors.right: parent.right
                            width: parent.width - 140
                            spacing: 4
                            layoutDirection: Qt.RightToLeft

                            Repeater {
                                model: monCol.modes

                                delegate: Rectangle {
                                    id: modePill
                                    required property string modelData
                                    readonly property bool active: modelData === monCol.currentModeStr

                                    implicitWidth: modeTxt.implicitWidth + 14
                                    height: 24
                                    radius: 7
                                    color: active
                                        ? Theme.accent
                                        : (modeMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
                                    Behavior on color { ColorAnimation { duration: 110 } }

                                    Text {
                                        id: modeTxt
                                        anchors.centerIn: parent
                                        text: modePill.modelData.replace("Hz", " Hz").replace("@", " @ ")
                                        textFormat: Text.PlainText
                                        color: modePill.active ? Theme.accentInk : Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        renderType: Text.QtRendering
                                    }

                                    MouseArea {
                                        id: modeMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.applyMonitor(monCol.modelData, modePill.modelData, monCol.modelData.scale || 1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------- BRIGHTNESS ----------------
        SettingsCard {
            spacing: 10

            SettingsSectionHeader {
                title: "Brightness"
                icon: "sunHuge"
                ink: "#ffca68"

                Text {
                    visible: root.hasBacklight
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

            SettingsSlider {
                visible: root.hasBacklight
                width: parent.width
                minIcon: "sunSmall"
                maxIcon: "sunHuge"
                minRatio: 0.01
                value: root.brightnessValue
                onMoved: val => {
                    root.draggingBrightness = true;
                    root.brightnessValue = val;
                    brightWriteTimer.restart();
                }
                onReleased: {
                    root.draggingBrightness = false;
                    brightWriteTimer.stop();
                    brightnessWriter.running = true;
                }
                onScrolled: (dy, fine) => root.stepBrightness(dy, fine)
            }

            Text {
                visible: !root.hasBacklight
                text: "Built-in display backlight unavailable on this output."
                textFormat: Text.PlainText
                color: Theme.textTertiary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                renderType: Text.QtRendering
            }
        }

        // ---------------- NIGHT LIGHT ----------------
        SettingsCard {
            spacing: 10

            Item {
                width: parent.width
                height: 26

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    StatusIcons {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 15
                        height: 15
                        kind: "nightLight"
                        strokeColor: ShellState.nightEnabled ? Theme.amber : Theme.textSecondary
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Night Light"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(2500 + root.tempSliderVal * 3500) + "K"
                        textFormat: Text.PlainText
                        color: ShellState.nightEnabled ? Theme.nightInk : Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        renderType: Text.QtRendering
                    }

                    SettingsToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: ShellState.nightEnabled
                        onToggled: nextVal => {
                            const k = Math.round(2500 + root.tempSliderVal * 3500);
                            ShellState.nightLightSetRequested(nextVal, k);
                        }
                    }
                }
            }

            SettingsSlider {
                width: parent.width
                showEndpoints: false
                value: root.tempSliderVal
                onMoved: val => {
                    root.draggingTemp = true;
                    root.tempSliderVal = val;
                    tempApplyTimer.restart();
                }
                onReleased: {
                    root.draggingTemp = false;
                    tempApplyTimer.stop();
                    const k = Math.round(2500 + root.tempSliderVal * 3500);
                    ShellState.nightLightSetRequested(ShellState.nightEnabled, k);
                }
                onScrolled: (dy, fine) => {
                    const dir = dy > 0 ? 1 : -1;
                    const deltaK = dir * (fine ? 50 : 250);
                    const nextK = Math.max(2500, Math.min(6000, ShellState.nightTemp + deltaK));
                    root.tempSliderVal = (nextK - 2500) / 3500;
                    ShellState.nightLightSetRequested(ShellState.nightEnabled, nextK);
                }
            }

            Item {
                width: parent.width
                height: 16

                Text {
                    anchors.left: parent.left
                    text: "Warmer (2500K)"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }

                Text {
                    anchors.right: parent.right
                    text: "Cooler (6000K)"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }
            }
        }

        // ---------------- LOCK & SLEEP ----------------
        SettingsCard {
            spacing: 10

            SettingsSectionHeader {
                title: "Lock & Sleep"
                icon: "lock"
                ink: "#b5a4ff"
            }

            component IdleTimingRow: Column {
                id: timingRow
                required property string key
                required property string label
                required property int currentSecs
                required property var options
                signal picked(int secs)

                readonly property bool pickerOpen: root.openIdlePicker === timingRow.key
                width: parent.width
                spacing: pickerOpen ? 8 : 0

                Item {
                    width: parent.width
                    height: 30

                    Text {
                        anchors.left: parent.left
                        anchors.right: timingTrigger.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: timingRow.label
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        renderType: Text.QtRendering
                    }

                    Rectangle {
                        id: timingTrigger
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: timingRowContent.implicitWidth + 18
                        height: 26
                        radius: 8
                        color: timingRow.pickerOpen
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                            : (timingMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
                        border.width: 1
                        border.color: timingRow.pickerOpen ? Theme.accent : Qt.rgba(1, 1, 1, 0.08)
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Row {
                            id: timingRowContent
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.idleLabel(timingRow.currentSecs, timingRow.options)
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }

                            StatusIcons {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 10
                                height: 10
                                kind: "arrowRight"
                                rotation: timingRow.pickerOpen ? 90 : 0
                                strokeColor: Theme.textSecondary
                                Behavior on rotation { NumberAnimation { duration: 140 } }
                            }
                        }

                        MouseArea {
                            id: timingMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openIdlePicker = timingRow.pickerOpen ? "" : timingRow.key
                        }
                    }
                }

                Rectangle {
                    visible: timingRow.pickerOpen
                    width: parent.width
                    height: timingFlow.implicitHeight + 12
                    radius: 8
                    color: Qt.rgba(0, 0, 0, 0.24)
                    border.width: 1
                    border.color: Theme.divider

                    Flow {
                        id: timingFlow
                        x: 6
                        y: 6
                        width: parent.width - 12
                        spacing: 5

                        Repeater {
                            model: timingRow.options

                            delegate: Rectangle {
                                id: optPill
                                required property var modelData
                                readonly property bool selected: timingRow.currentSecs === modelData.secs

                                implicitWidth: optTxt.implicitWidth + 16
                                height: 24
                                radius: 6
                                color: selected
                                    ? Theme.accent
                                    : (optMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
                                Behavior on color { ColorAnimation { duration: 110 } }

                                Text {
                                    id: optTxt
                                    anchors.centerIn: parent
                                    text: optPill.modelData.label
                                    textFormat: Text.PlainText
                                    color: optPill.selected ? Theme.accentInk : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: optPill.selected ? Font.DemiBold : Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    renderType: Text.QtRendering
                                }

                                MouseArea {
                                    id: optMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        timingRow.picked(optPill.modelData.secs);
                                        root.openIdlePicker = "";
                                    }
                                }
                            }
                        }
                    }
                }
            }

            IdleTimingRow {
                key: "lock"
                label: "Lock screen after"
                currentSecs: IdleConfig.lockSecs
                options: root.lockOptions
                onPicked: secs => IdleConfig.lockSecs = secs
            }

            IdleTimingRow {
                key: "dim"
                label: "Dim display after"
                currentSecs: IdleConfig.offSecs
                options: root.dimOptions
                onPicked: secs => IdleConfig.offSecs = secs
            }

            IdleTimingRow {
                key: "suspend"
                label: "Suspend system after"
                currentSecs: IdleConfig.suspendSecs
                options: root.suspendOptions
                onPicked: secs => IdleConfig.suspendSecs = secs
            }

            Text {
                visible: IdleConfig.suspendSecs > 0 && IdleConfig.lockSecs > IdleConfig.suspendSecs
                width: parent.width
                text: "System locks automatically before suspending."
                textFormat: Text.PlainText
                color: Theme.textTertiary
                font.family: Theme.fontFamily
                font.pixelSize: 11
                renderType: Text.QtRendering
            }

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            Item {
                width: parent.width
                height: 26

                Text {
                    anchors.left: parent.left
                    anchors.right: fsToggle.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Keep awake during fullscreen apps"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    renderType: Text.QtRendering
                }

                SettingsToggle {
                    id: fsToggle
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    checked: IdleConfig.suppressOnFullscreen
                    onToggled: nextVal => IdleConfig.suppressOnFullscreen = nextVal
                }
            }

            Item {
                width: parent.width
                height: 26

                Text {
                    anchors.left: parent.left
                    anchors.right: mediaToggle.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Keep awake during media playback"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    renderType: Text.QtRendering
                }

                SettingsToggle {
                    id: mediaToggle
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    checked: IdleConfig.suppressOnMedia
                    onToggled: nextVal => IdleConfig.suppressOnMedia = nextVal
                }
            }
        }
    }
}
