pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import ".."
import "../topbar"

// macOS Tahoe Bluetooth preference pane powered by bluetoothctl (safe subprocess wrapper).
Item {
    id: root
    property bool initialLoading: true

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight

    property bool btPowered: false
    property bool scanning: false
    property bool showUnnamed: false
    property string busyMac: ""
    property string errorNote: ""

    property var pairedDevices: []
    property var nearbyDevices: []

    readonly property string _btProbeScript: [
        "import json, re, subprocess",
        "def run(args):",
        "    return subprocess.run(args, capture_output=True, text=True, check=False).stdout",
        "show = run(['bluetoothctl', 'show'])",
        "powered = 'Powered: yes' in show",
        "paired_lines = run(['bluetoothctl', 'devices', 'Paired']).splitlines()",
        "all_lines = run(['bluetoothctl', 'devices']).splitlines()",
        "paired_macs = []",
        "paired_set = set()",
        "for line in paired_lines:",
        "    m = re.match(r'^Device\\s+([0-9A-Fa-f:]{17})\\s*(.*)$', line.strip())",
        "    if m:",
        "        paired_macs.append((m.group(1), m.group(2).strip()))",
        "        paired_set.add(m.group(1))",
        "def parse_info(mac, fallback_name):",
        "    txt = run(['bluetoothctl', 'info', mac])",
        "    name = fallback_name",
        "    icon = ''",
        "    connected = 'Connected: yes' in txt",
        "    battery = -1",
        "    for l in txt.splitlines():",
        "        s = l.strip()",
        "        if s.startswith('Name:'):",
        "            name = s.split(':', 1)[1].strip() or name",
        "        elif s.startswith('Alias:') and not name:",
        "            name = s.split(':', 1)[1].strip()",
        "        elif s.startswith('Icon:'):",
        "            icon = s.split(':', 1)[1].strip()",
        "        elif s.startswith('Battery Percentage:'):",
        "            bm = re.search(r'\\((\\d+)\\)', s)",
        "            if bm: battery = int(bm.group(1))",
        "    return {'mac': mac, 'name': name or mac, 'icon': icon, 'connected': connected, 'battery': battery}",
        "paired = [parse_info(m, n) for m, n in paired_macs]",
        "paired.sort(key=lambda d: (not d['connected'], d['name'].lower()))",
        "nearby = []",
        "mac_re = re.compile(r'^[0-9A-Fa-f]{2}([-:][0-9A-Fa-f]{2}){5}$')",
        "for line in all_lines:",
        "    m = re.match(r'^Device\\s+([0-9A-Fa-f:]{17})\\s*(.*)$', line.strip())",
        "    if not m or m.group(1) in paired_set: continue",
        "    mac = m.group(1)",
        "    name = m.group(2).strip() or mac",
        "    nearby.append({'mac': mac, 'name': name, 'unnamed': bool(mac_re.match(name))})",
        "nearby.sort(key=lambda d: (d['unnamed'], d['name'].lower()))",
        "print(json.dumps({'powered': powered, 'paired': paired, 'nearby': nearby}))"
    ].join("\n")

    readonly property var filteredNearby: {
        if (root.showUnnamed)
            return root.nearbyDevices;
        return root.nearbyDevices.filter(d => !d.unnamed);
    }

    function iconKindForDevice(iconStr) {
        const s = String(iconStr || "").toLowerCase();
        if (s.includes("headphone") || s.includes("headset")) return "headphones";
        if (s.includes("speaker") || s.includes("audio")) return "speaker";
        if (s.includes("mouse")) return "mouse";
        if (s.includes("keyboard")) return "keyboard";
        if (s.includes("phone")) return "phone";
        return "bluetooth";
    }

    function refreshAll() {
        if (!probeProc.running)
            probeProc.running = true;
    }

    function togglePower(nextVal) {
        root.errorNote = "";
        root.busyMac = "__power__";
        if (!nextVal && root.scanning)
            scanProc.running = false;
        powerProc.command = ["bluetoothctl", "power", nextVal ? "on" : "off"];
        powerProc.intendedOn = nextVal;
        powerProc.running = true;
    }

    function toggleScan() {
        if (!root.btPowered) return;
        root.errorNote = "";
        if (root.scanning) {
            scanProc.running = false;
            root.scanning = false;
        } else {
            root.scanning = true;
            scanProc.running = true;
        }
    }

    function toggleConnect(dev) {
        if (!dev || root.busyMac !== "") return;
        root.errorNote = "";
        root.busyMac = dev.mac;
        deviceActionProc.command = ["bluetoothctl", dev.connected ? "disconnect" : "connect", dev.mac];
        deviceActionProc.running = true;
    }

    function forgetDevice(mac) {
        if (!mac || root.busyMac !== "") return;
        root.errorNote = "";
        root.busyMac = mac;
        deviceActionProc.command = ["bluetoothctl", "remove", mac];
        deviceActionProc.running = true;
    }

    function pairAndConnect(mac) {
        if (!mac || root.busyMac !== "") return;
        root.errorNote = "";
        root.busyMac = mac;
        pairFlowProc.targetMac = mac;
        pairFlowProc.command = [
            "python3", "-c",
            "import subprocess, sys; m = sys.argv[1]\n" +
            "for cmd in (['bluetoothctl', 'pair', m], ['bluetoothctl', 'trust', m], ['bluetoothctl', 'connect', m]):\n" +
            "    r = subprocess.run(cmd, capture_output=True, text=True)\n" +
            "    if r.returncode != 0:\n" +
            "        sys.stderr.write((r.stderr or r.stdout).strip())\n" +
            "        sys.exit(r.returncode)",
            mac
        ];
        pairFlowProc.running = true;
    }

    Component.onCompleted: refreshAll()
    Component.onDestruction: {
        pollTimer.stop();
        scanProc.running = false;
    }

    Timer {
        id: pollTimer
        interval: root.scanning ? 2000 : 5000
        repeat: true
        running: root.visible
        onTriggered: root.refreshAll()
    }

    Process {
        id: probeProc
        onExited: root.initialLoading = false
        command: ["python3", "-c", root._btProbeScript]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text.trim() || "{}");
                    root.btPowered = !!data.powered;
                    root.pairedDevices = Array.isArray(data.paired) ? data.paired : [];
                    root.nearbyDevices = Array.isArray(data.nearby) ? data.nearby : [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: powerProc
        property bool intendedOn: false
        stderr: StdioCollector { id: pwrErr }
        onExited: (code) => {
            if (code !== 0 && intendedOn) {
                rfkillProc.running = true;
            } else {
                root.busyMac = "";
                if (code !== 0)
                    root.errorNote = pwrErr.text.trim() || "Failed to toggle Bluetooth.";
                root.refreshAll();
            }
        }
    }

    Process {
        id: rfkillProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: {
            rfkillRetryProc.command = ["bluetoothctl", "power", "on"];
            rfkillRetryProc.running = true;
        }
    }

    Process {
        id: rfkillRetryProc
        stderr: StdioCollector { id: retryErr }
        onExited: (code) => {
            root.busyMac = "";
            if (code !== 0)
                root.errorNote = retryErr.text.trim() || "Could not unblock Bluetooth controller.";
            root.refreshAll();
        }
    }

    Process {
        id: scanProc
        command: ["bluetoothctl", "--timeout", "15", "scan", "on"]
        onExited: {
            root.scanning = false;
            root.refreshAll();
        }
    }

    Process {
        id: deviceActionProc
        stderr: StdioCollector { id: devActErr }
        stdout: StdioCollector { id: devActOut }
        onExited: (code) => {
            root.busyMac = "";
            if (code !== 0)
                root.errorNote = (devActErr.text || devActOut.text).trim() || "Bluetooth action failed.";
            root.refreshAll();
        }
    }

    Process {
        id: pairFlowProc
        property string targetMac: ""
        stderr: StdioCollector { id: pairErr }
        onExited: (code) => {
            root.busyMac = "";
            if (code !== 0)
                root.errorNote = pairErr.text.trim() || ("Failed to pair " + targetMac);
            root.refreshAll();
        }
    }

    component PillAction: Rectangle {
        id: pBtn
        property string label: ""
        property bool destructive: false
        property bool accentStyle: false
        property bool busy: false
        signal clicked()

        implicitWidth: pTxt.implicitWidth + 18
        height: 24
        radius: 12
        opacity: enabled ? 1.0 : 0.5
        color: accentStyle
            ? (pMa.containsMouse ? Theme.accentHover : Theme.accent)
            : (destructive
                ? (pMa.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.26) : Qt.rgba(1, 0.27, 0.23, 0.14))
                : (pMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg))
        Behavior on color { ColorAnimation { duration: 110 } }

        Text {
            id: pTxt
            anchors.centerIn: parent
            text: pBtn.busy ? "Working…" : pBtn.label
            textFormat: Text.PlainText
            color: pBtn.accentStyle
                ? Theme.accentInk
                : (pBtn.destructive ? "#FF6961" : Theme.textPrimary)
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }

        MouseArea {
            id: pMa
            anchors.fill: parent
            enabled: pBtn.enabled && !pBtn.busy
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pBtn.clicked()
        }
    }

    Column {
        id: content
        width: parent.width
        spacing: 14

        // ---------------- POWER & DISCOVERY CARD ----------------
        SettingsCard {
            tint: root.btPowered ? "#378eff" : "transparent"
            spacing: 10

            Item {
                width: parent.width
                height: 48

                Rectangle {
                    id: btBadge
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48
                    height: 48
                    radius: 24
                    color: root.btPowered ? "#28499bf9" : Theme.pillInactiveBg
                    border.width: 1
                    border.color: "#2757b4ff"

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        kind: "bluetooth"
                        strokeColor: root.btPowered ? "#88c9ff" : Theme.textSecondary
                    }
                }

                Column {
                    anchors.left: btBadge.right
                    anchors.leftMargin: 12
                    anchors.right: btControls.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: "Bluetooth"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.btPowered
                            ? (root.scanning ? "Discovering nearby devices…" : "Discoverable while scanning")
                            : "Turn on Bluetooth to connect devices"
                        textFormat: Text.PlainText
                        color: root.scanning ? Theme.accent : Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }
                }

                Row {
                    id: btControls
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    PillAction {
                        visible: root.btPowered
                        anchors.verticalCenter: parent.verticalCenter
                        label: root.scanning ? "Stop Scan" : "Scan"
                        accentStyle: root.scanning
                        onClicked: root.toggleScan()
                    }

                    SettingsToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: root.btPowered
                        busy: root.busyMac === "__power__"
                        onToggled: nextVal => root.togglePower(nextVal)
                    }
                }
            }

            Text {
                visible: root.errorNote !== ""
                width: parent.width
                text: root.errorNote
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: "#FF6961"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                renderType: Text.QtRendering
            }
        }

        // ---------------- MY DEVICES (PAIRED) ----------------
        SettingsCard {
            visible: root.btPowered
            spacing: 10

            SettingsSectionHeader {
                title: "My Devices"
            }

            Column {
                id: pairedCol
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.pairedDevices

                    delegate: Item {
                        id: devRow
                        required property var modelData
                        readonly property bool rowBusy: root.busyMac === modelData.mac

                        width: pairedCol.width
                        height: 44

                        Rectangle {
                            x: -6
                            width: devRow.width + 12
                            height: devRow.height
                            radius: 8
                            color: devMa.containsMouse ? Theme.tileHoverBg : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        MouseArea {
                            id: devMa
                            x: -6
                            width: devRow.width + 12
                            height: devRow.height
                            hoverEnabled: true
                        }

                        Rectangle {
                            id: devCircle
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28
                            height: 28
                            radius: 14
                            color: devRow.modelData.connected ? Theme.accent : Theme.pillInactiveBg

                            StatusIcons {
                                anchors.centerIn: parent
                                width: 15
                                height: 15
                                kind: root.iconKindForDevice(devRow.modelData.icon)
                                strokeColor: devRow.modelData.connected ? Theme.accentInk : Theme.textSecondary
                            }
                        }

                        Column {
                            anchors.left: devCircle.right
                            anchors.leftMargin: 10
                            anchors.right: devActions.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: devRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: devRow.modelData.connected ? Font.DemiBold : Font.Normal
                                renderType: Text.QtRendering
                            }

                            Text {
                                text: devRow.modelData.connected ? "Connected" : "Not Connected"
                                textFormat: Text.PlainText
                                color: devRow.modelData.connected ? "#30D158" : Theme.textTertiary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                renderType: Text.QtRendering
                            }
                        }

                        Row {
                            id: devActions
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                visible: devRow.modelData.battery >= 0
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: batBadgeTxt.implicitWidth + 12
                                height: 20
                                radius: 10
                                color: devRow.modelData.battery <= 20
                                    ? Qt.rgba(1, 0.27, 0.23, 0.18)
                                    : Theme.badgeBg

                                Text {
                                    id: batBadgeTxt
                                    anchors.centerIn: parent
                                    text: devRow.modelData.battery + "%"
                                    textFormat: Text.PlainText
                                    color: devRow.modelData.battery <= 20 ? "#FF6961" : Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    renderType: Text.QtRendering
                                }
                            }

                            PillAction {
                                anchors.verticalCenter: parent.verticalCenter
                                label: devRow.modelData.connected ? "Disconnect" : "Connect"
                                busy: devRow.rowBusy
                                onClicked: root.toggleConnect(devRow.modelData)
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                color: forgetMa.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.22) : Theme.badgeBg
                                Behavior on color { ColorAnimation { duration: 110 } }

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    kind: "trash"
                                    strokeColor: forgetMa.containsMouse ? "#FF6961" : Theme.textSecondary
                                }

                                MouseArea {
                                    id: forgetMa
                                    anchors.fill: parent
                                    enabled: !devRow.rowBusy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.forgetDevice(devRow.modelData.mac)
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.pairedDevices.length === 0
                    width: parent.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: "No paired Bluetooth devices"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    renderType: Text.QtRendering
                }
            }
        }

        // ---------------- NEARBY DEVICES (DISCOVERED, UNPAIRED) ----------------
        SettingsCard {
            visible: root.btPowered
            spacing: 10

            SettingsSectionHeader {
                title: "Nearby Devices"

                PillAction {
                    label: root.showUnnamed ? "Hide Unnamed" : "Show Unnamed"
                    onClicked: root.showUnnamed = !root.showUnnamed
                }
            }

            Column {
                id: nearbyCol
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.filteredNearby

                    delegate: Item {
                        id: nearRow
                        required property var modelData
                        readonly property bool rowBusy: root.busyMac === modelData.mac

                        width: nearbyCol.width
                        height: 40

                        Rectangle {
                            x: -6
                            width: nearRow.width + 12
                            height: nearRow.height
                            radius: 8
                            color: nearMa.containsMouse ? Theme.tileHoverBg : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        MouseArea {
                            id: nearMa
                            x: -6
                            width: nearRow.width + 12
                            height: nearRow.height
                            hoverEnabled: true
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.right: pairBtn.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: nearRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                renderType: Text.QtRendering
                            }

                            Text {
                                visible: nearRow.modelData.name !== nearRow.modelData.mac
                                text: nearRow.modelData.mac
                                textFormat: Text.PlainText
                                color: Theme.textTertiary
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }

                        PillAction {
                            id: pairBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            label: "Pair & Connect"
                            busy: nearRow.rowBusy
                            onClicked: root.pairAndConnect(nearRow.modelData.mac)
                        }
                    }
                }

                Text {
                    visible: root.filteredNearby.length === 0
                    width: parent.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: root.scanning ? "Looking for nearby devices…" : "Click Scan to find nearby devices."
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
