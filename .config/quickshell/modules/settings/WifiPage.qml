pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../topbar"

// macOS Tahoe Wi-Fi preference pane powered by nmcli (argument arrays, zero shell injection).
Item {
    id: root

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight

    property bool wifiEnabled: false
    property string wifiIface: ""
    property string activeSsid: ""
    property int activeSignal: 0
    property string activeSecurity: ""
    property string activeBand: ""
    property string ipAddress: ""
    property string gateway: ""
    property string dnsServers: ""
    property bool detailsOpen: false
    property bool knownOpen: false
    property bool copiedIp: false

    property bool busy: false
    property bool scanning: false
    property bool _radioLoaded: false
    property bool _listLoaded: false
    readonly property bool initialLoading: !root._radioLoaded || (root.wifiEnabled && !root._listLoaded)
    readonly property string wifiState: root.initialLoading
        ? ""
        : (!root.wifiEnabled ? "off" : (root.activeSsid ? "connected" : "disconnected"))
    property string statusNote: ""
    property string errorNote: ""

    property string pskTargetSsid: ""
    property bool pskShow: false
    property string pskError: ""

    property var savedProfiles: []     // [ { name, ssid, inRange, connected, signal } ]
    property var nearbyNetworks: []    // [ { ssid, signal, security, band, connected, known } ]

    function splitNmcli(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const ch = line.charAt(i);
            if (ch === "\\" && i + 1 < line.length && line.charAt(i + 1) === ":") {
                cur += ":";
                i++;
            } else if (ch === ":") {
                out.push(cur);
                cur = "";
            } else {
                cur += ch;
            }
        }
        out.push(cur);
        return out;
    }

    function bandFromFreq(freqStr) {
        const mhz = parseInt(freqStr, 10);
        if (isNaN(mhz) || mhz <= 0) return "";
        if (mhz >= 5925) return "6 GHz";
        if (mhz >= 4900) return "5 GHz";
        return "2.4 GHz";
    }

    function refreshAll() {
        radioProc.running = true;
        devStatusProc.running = true;
        savedProc.running = true;
        wifiListProc.running = true;
    }

    function rescan() {
        if (!root.wifiEnabled || root.scanning)
            return;
        root.scanning = true;
        root.errorNote = "";
        rescanProc.running = true;
    }

    function toggleWifi(nextState) {
        root.busy = true;
        root.errorNote = "";
        root.pskTargetSsid = "";
        radioSetProc.command = ["nmcli", "radio", "wifi", nextState ? "on" : "off"];
        radioSetProc.running = true;
    }

    function disconnectActive() {
        if (!root.wifiIface) return;
        root.busy = true;
        root.errorNote = "";
        actionProc.command = ["nmcli", "device", "disconnect", root.wifiIface];
        actionProc.running = true;
    }

    function connectSavedProfile(name) {
        root.busy = true;
        root.errorNote = "";
        root.pskTargetSsid = "";
        actionProc.command = ["nmcli", "connection", "up", name];
        actionProc.running = true;
    }

    function forgetProfile(name) {
        root.busy = true;
        root.errorNote = "";
        actionProc.command = ["nmcli", "connection", "delete", name];
        actionProc.running = true;
    }

    function clickNetwork(net) {
        if (!net || root.busy)
            return;
        if (net.connected)
            return;
        const sec = String(net.security || "").trim();
        const isOpen = (sec === "" || sec === "--");
        if (net.known || isOpen) {
            root.pskTargetSsid = "";
            root.pskError = "";
            root.busy = true;
            root.errorNote = "";
            actionProc.command = ["nmcli", "device", "wifi", "connect", net.ssid];
            actionProc.running = true;
        } else {
            root.pskTargetSsid = net.ssid;
            root.pskShow = false;
            root.pskError = "";
        }
    }

    function submitPsk(ssid, psk) {
        if (!ssid || !psk) {
            root.pskError = "Password cannot be empty.";
            return;
        }
        root.busy = true;
        root.pskError = "";
        pskConnectProc.command = ["nmcli", "device", "wifi", "connect", ssid, "password", psk];
        pskConnectProc.running = true;
    }

    function copyIp() {
        if (!root.ipAddress) return;
        const clean = root.ipAddress.split("/")[0];
        Quickshell.execDetached(["wl-copy", clean]);
        root.copiedIp = true;
        copiedResetTimer.restart();
    }

    Component.onCompleted: refreshAll()
    Component.onDestruction: {
        pollTimer.stop();
        copiedResetTimer.stop();
    }

    Timer {
        id: pollTimer
        interval: 5000
        repeat: true
        running: root.visible
        onTriggered: root.refreshAll()
    }

    Timer {
        id: copiedResetTimer
        interval: 1400
        onTriggered: root.copiedIp = false
    }

    Process {
        id: radioProc
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = (text.trim() === "enabled");
                root._radioLoaded = true;
            }
        }
        onExited: root._radioLoaded = true
    }

    Process {
        id: devStatusProc
        command: ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                let iface = "";
                let conn = "";
                for (let i = 0; i < lines.length; i++) {
                    if (!lines[i]) continue;
                    const p = root.splitNmcli(lines[i]);
                    if (p[1] === "wifi") {
                        iface = p[0] || "";
                        if (p[2] === "connected")
                            conn = p[3] || "";
                        break;
                    }
                }
                root.wifiIface = iface;
                if (iface && conn) {
                    detailsProc.command = [
                        "nmcli", "-t", "-f",
                        "GENERAL.DEVICE,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS",
                        "device", "show", iface
                    ];
                    detailsProc.running = true;
                } else {
                    root.ipAddress = "";
                    root.gateway = "";
                    root.dnsServers = "";
                }
            }
        }
    }

    Process {
        id: detailsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                let ip = "";
                let gw = "";
                const dns = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    if (!line) continue;
                    const idx = line.indexOf(":");
                    if (idx < 0) continue;
                    const k = line.slice(0, idx);
                    const v = line.slice(idx + 1).replace(/\\:/g, ":").trim();
                    if (!v || v === "--") continue;
                    if (k.startsWith("IP4.ADDRESS") && !ip) ip = v;
                    else if (k.startsWith("IP4.GATEWAY") && !gw) gw = v;
                    else if (k.startsWith("IP4.DNS")) dns.push(v);
                }
                root.ipAddress = ip;
                root.gateway = gw;
                root.dnsServers = dns.join(", ");
            }
        }
    }

    property var _rawSavedNames: []
    property var _rawScanLines: []

    function rebuildLists() {
        const knownSet = {};
        for (let i = 0; i < _rawSavedNames.length; i++)
            knownSet[_rawSavedNames[i]] = true;

        const bySsid = {};
        let actSsid = "";
        let actSig = 0;
        let actSec = "";
        let actBand = "";

        for (let i = 0; i < _rawScanLines.length; i++) {
            const p = _rawScanLines[i];
            if (p.length < 4) continue;
            const inUse = (p[0] === "*");
            const ssid = (p[1] || "").trim();
            if (!ssid) continue;
            const sig = Math.max(0, Math.min(100, parseInt(p[2], 10) || 0));
            const sec = (p[3] || "").trim();
            const band = root.bandFromFreq(p[4] || "");

            if (inUse) {
                actSsid = ssid;
                actSig = sig;
                actSec = sec === "" || sec === "--" ? "Open" : sec;
                actBand = band;
            }

            const prev = bySsid[ssid];
            if (!prev || inUse || (!prev.connected && sig > prev.signal)) {
                bySsid[ssid] = {
                    ssid: ssid,
                    signal: sig,
                    security: sec,
                    band: band,
                    connected: inUse,
                    known: !!knownSet[ssid]
                };
            }
        }

        const nets = Object.values(bySsid);
        nets.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return b.signal - a.signal;
        });

        const saved = [];
        for (let i = 0; i < _rawSavedNames.length; i++) {
            const nm = _rawSavedNames[i];
            const scanMatch = bySsid[nm];
            saved.push({
                name: nm,
                connected: actSsid === nm,
                inRange: !!scanMatch,
                signal: scanMatch ? scanMatch.signal : 0
            });
        }
        saved.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.inRange !== b.inRange) return a.inRange ? -1 : 1;
            return a.name.localeCompare(b.name);
        });

        root.activeSsid = actSsid;
        root.activeSignal = actSig;
        root.activeSecurity = actSec;
        root.activeBand = actBand;
        root.nearbyNetworks = nets;
        root.savedProfiles = saved;
    }

    Process {
        id: savedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const list = [];
                for (let i = 0; i < lines.length; i++) {
                    if (!lines[i]) continue;
                    const p = root.splitNmcli(lines[i]);
                    if (p[1] === "802-11-wireless" && p[0])
                        list.push(p[0]);
                }
                root._rawSavedNames = list;
                root.rebuildLists();
            }
        }
    }

    Process {
        id: wifiListProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,FREQ", "device", "wifi", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const parsed = [];
                for (let i = 0; i < lines.length; i++) {
                    if (!lines[i]) continue;
                    parsed.push(root.splitNmcli(lines[i]));
                }
                root._rawScanLines = parsed;
                root.rebuildLists();
                root._listLoaded = true;
            }
        }
        onExited: root._listLoaded = true
    }

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
        onExited: {
            root.scanning = false;
            root.refreshAll();
        }
    }

    Process {
        id: radioSetProc
        stderr: StdioCollector { id: radioErr }
        onExited: (code) => {
            root.busy = false;
            if (code !== 0)
                root.errorNote = radioErr.text.trim() || "Failed to toggle Wi-Fi.";
            root.refreshAll();
        }
    }

    Process {
        id: actionProc
        stderr: StdioCollector { id: actionErr }
        onExited: (code) => {
            root.busy = false;
            if (code !== 0)
                root.errorNote = actionErr.text.trim() || "Wi-Fi operation failed.";
            root.refreshAll();
        }
    }

    Process {
        id: pskConnectProc
        stderr: StdioCollector { id: pskErr }
        onExited: (code) => {
            root.busy = false;
            if (code === 0) {
                root.pskTargetSsid = "";
                root.pskError = "";
            } else {
                root.pskError = pskErr.text.trim() || "Incorrect password or connection timed out.";
            }
            root.refreshAll();
        }
    }

    component SmallPillBtn: Rectangle {
        id: btn
        property string label: ""
        property bool destructive: false
        property bool accentStyle: false
        signal clicked()

        implicitWidth: btnTxt.implicitWidth + 18
        height: 24
        radius: 12
        color: accentStyle
            ? (btnMa.containsMouse ? Theme.accentHover : Theme.accent)
            : (destructive
                ? (btnMa.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.26) : Qt.rgba(1, 0.27, 0.23, 0.14))
                : (btnMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg))
        Behavior on color { ColorAnimation { duration: 110 } }

        Text {
            id: btnTxt
            anchors.centerIn: parent
            text: btn.label
            textFormat: Text.PlainText
            color: btn.accentStyle
                ? Theme.accentInk
                : (btn.destructive ? "#FF6961" : Theme.textPrimary)
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    Column {
        id: content
        width: parent.width
        spacing: 14

        // ---------------- HEADER STATUS CARD ----------------
        SettingsCard {
            tint: root.wifiEnabled ? "#378eff" : "transparent"
            spacing: 12

            Item {
                width: parent.width
                height: 48

                Rectangle {
                    id: headerIcon
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48
                    height: 48
                    radius: 24
                    color: (!root.initialLoading && root.wifiEnabled) ? "#28499bf9" : Theme.pillInactiveBg
                    border.width: 1
                    border.color: "#2757b4ff"

                    SequentialAnimation on opacity {
                        running: root.initialLoading
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.45; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) headerIcon.opacity = 1.0
                    }

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        kind: "wifi"
                        wifiState: root.wifiState
                        enabledState: root.initialLoading ? true : root.wifiEnabled
                        level: (!root.initialLoading && root.activeSsid) ? root.activeSignal / 100 : 1.0
                        strokeColor: (!root.initialLoading && root.wifiEnabled) ? "#88c9ff" : Theme.textSecondary
                    }
                }

                Column {
                    anchors.left: headerIcon.right
                    anchors.leftMargin: 12
                    anchors.right: headerRight.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: root.initialLoading
                            ? (!root._radioLoaded ? "Checking Wi-Fi…" : "Loading Networks…")
                            : (!root.wifiEnabled
                                ? "Wi-Fi is Off"
                                : (root.activeSsid ? root.activeSsid : "Not Connected"))
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }

                    Text {
                        width: parent.width
                        text: root.initialLoading
                            ? "Reading wireless status and nearby networks"
                            : (!root.wifiEnabled
                                ? "Turn on Wi-Fi to view nearby networks"
                                : (root.activeSsid
                                    ? ("Connected • " + root.activeSignal + "%"
                                       + (root.activeBand ? (" • " + root.activeBand) : "")
                                       + (root.activeSecurity ? (" • " + root.activeSecurity) : ""))
                                    : "Select a network below to connect"))
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: (!root.initialLoading && root.activeSsid) ? "#87ceff" : Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        renderType: Text.QtRendering
                    }
                }

                Row {
                    id: headerRight
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    SmallPillBtn {
                        visible: !root.initialLoading && root.wifiEnabled && root.activeSsid !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        label: "Disconnect"
                        onClicked: root.disconnectActive()
                    }

                    SettingsToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: root._radioLoaded
                        checked: root.wifiEnabled
                        busy: root.busy
                        onToggled: nextVal => root.toggleWifi(nextVal)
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

            Rectangle {
                visible: root.wifiEnabled && root.activeSsid !== ""
                width: parent.width
                height: 1
                color: Theme.divider
            }

            // Collapsible Connection Details row
            Column {
                visible: root.wifiEnabled && root.activeSsid !== ""
                width: parent.width
                spacing: 8

                Item {
                    width: parent.width
                    height: 24

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Connection Details"
                        textFormat: Text.PlainText
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        renderType: Text.QtRendering
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        SmallPillBtn {
                            visible: root.ipAddress !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            label: root.copiedIp ? "Copied" : (root.ipAddress.split("/")[0] + "  Copy")
                            onClicked: root.copyIp()
                        }

                        StatusIcons {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            kind: "arrowRight"
                            rotation: root.detailsOpen ? 90 : 0
                            strokeColor: Theme.textTertiary
                            Behavior on rotation { NumberAnimation { duration: 140 } }
                        }
                    }

                    MouseArea {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width - 140
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.detailsOpen = !root.detailsOpen
                    }
                }

                Column {
                    visible: root.detailsOpen
                    width: parent.width
                    spacing: 5

                    Repeater {
                        model: [
                            { k: "Interface",   v: root.wifiIface || "—" },
                            { k: "IPv4 Address", v: root.ipAddress || "—" },
                            { k: "Router",      v: root.gateway || "—" },
                            { k: "DNS",         v: root.dnsServers || "—" }
                        ]
                        delegate: Item {
                            id: detailRow
                            required property var modelData
                            width: parent.width
                            height: 20

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: detailRow.modelData.k
                                textFormat: Text.PlainText
                                color: Theme.textTertiary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                renderType: Text.QtRendering
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: detailRow.modelData.v
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }
                    }
                }
            }
        }

        // ---------------- AVAILABLE NETWORKS ----------------
        SettingsCard {
            visible: root.initialLoading || root.wifiEnabled
            spacing: 10

            SettingsSectionHeader {
                title: "Available Networks"

                Rectangle {
                    id: rescanPillBtn
                    implicitWidth: rescanPillRow.implicitWidth + 18
                    height: 24
                    radius: 12
                    opacity: root._radioLoaded && root.wifiEnabled ? 1.0 : 0.65
                    color: rescanBtnMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Row {
                        id: rescanPillRow
                        anchors.centerIn: parent
                        spacing: 6

                        StatusIcons {
                            id: wifiRefreshGlyph
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            kind: "refresh"
                            strokeColor: Theme.textPrimary

                            RotationAnimation on rotation {
                                running: root.scanning || root.initialLoading
                                from: 0
                                to: 360
                                duration: 700
                                loops: Animation.Infinite
                                onRunningChanged: if (!running) wifiRefreshGlyph.rotation = 0
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (root.scanning || root.initialLoading) ? "Scanning…" : "Rescan"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            renderType: Text.QtRendering
                        }
                    }

                    MouseArea {
                        id: rescanBtnMa
                        anchors.fill: parent
                        enabled: root._radioLoaded && root.wifiEnabled
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.rescan()
                    }
                }
            }

            Column {
                id: netListCol
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.nearbyNetworks

                    delegate: Column {
                        id: netWrap
                        required property var modelData
                        readonly property bool askingPsk: root.pskTargetSsid === modelData.ssid
                        readonly property bool secured: modelData.security !== "" && modelData.security !== "--"

                        width: netListCol.width
                        spacing: 6

                        Item {
                            id: netRow
                            width: parent.width
                            height: netWrap.modelData.connected ? 46 : 40

                            Rectangle {
                                x: -6
                                width: netRow.width + 12
                                height: netRow.height
                                radius: 8
                                color: netRowMa.containsMouse ? Theme.tileHoverBg : "transparent"
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            Rectangle {
                                id: netDot
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                color: netWrap.modelData.connected ? Theme.accent : Theme.pillInactiveBg

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 14
                                    kind: "wifiSignal"
                                    level: netWrap.modelData.signal / 100
                                    strokeColor: netWrap.modelData.connected ? Theme.accentInk : Theme.textSecondary
                                }
                            }

                            Column {
                                anchors.left: netDot.right
                                anchors.leftMargin: 10
                                anchors.right: netMetaRow.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1

                                Text {
                                    width: parent.width
                                    text: netWrap.modelData.ssid
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: netWrap.modelData.connected ? Font.DemiBold : Font.Normal
                                    renderType: Text.QtRendering
                                }

                                Row {
                                    visible: netWrap.modelData.connected
                                    spacing: 5

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: "#30D158"
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Connected"
                                        textFormat: Text.PlainText
                                        color: "#30D158"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        renderType: Text.QtRendering
                                    }
                                }
                            }

                            Row {
                                id: netMetaRow
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Rectangle {
                                    visible: netWrap.modelData.band !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitWidth: bandTxt.implicitWidth + 10
                                    height: 18
                                    radius: 5
                                    color: Theme.badgeBg

                                    Text {
                                        id: bandTxt
                                        anchors.centerIn: parent
                                        text: netWrap.modelData.band
                                        textFormat: Text.PlainText
                                        color: Theme.textTertiary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        renderType: Text.QtRendering
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 30
                                    horizontalAlignment: Text.AlignRight
                                    text: netWrap.modelData.signal + "%"
                                    textFormat: Text.PlainText
                                    color: Theme.textTertiary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.features: ({ "tnum": 1 })
                                    renderType: Text.QtRendering
                                }

                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12
                                    height: 12

                                    StatusIcons {
                                        visible: netWrap.secured
                                        anchors.centerIn: parent
                                        width: 11
                                        height: 11
                                        kind: "lock"
                                        strokeColor: Theme.textTertiary
                                    }
                                }
                            }

                            MouseArea {
                                id: netRowMa
                                x: -6
                                width: netRow.width + 12
                                height: netRow.height
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.clickNetwork(netWrap.modelData)
                            }
                        }

                        // Inline password prompt card inside that network's slot
                        Rectangle {
                            visible: netWrap.askingPsk
                            width: parent.width
                            height: pskCol.implicitHeight + 20
                            radius: 8
                            color: Qt.rgba(0, 0, 0, 0.28)
                            border.width: 1
                            border.color: root.pskError !== "" ? Qt.rgba(1, 0.27, 0.23, 0.65) : Theme.divider

                            Column {
                                id: pskCol
                                x: 10
                                y: 10
                                width: parent.width - 20
                                spacing: 8

                                Row {
                                    width: parent.width
                                    spacing: 8

                                    Rectangle {
                                        width: parent.width - cancelPskBtn.width - joinPskBtn.width - 16
                                        height: 28
                                        radius: 7
                                        color: Theme.inputBg
                                        border.width: 1
                                        border.color: pskField.activeFocus ? Theme.accent : Theme.divider

                                        TextInput {
                                            id: pskField
                                            anchors.left: parent.left
                                            anchors.right: eyeBtn.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            anchors.leftMargin: 9
                                            anchors.rightMargin: 4
                                            verticalAlignment: TextInput.AlignVCenter
                                            echoMode: root.pskShow ? TextInput.Normal : TextInput.Password
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            clip: true

                                            onVisibleChanged: {
                                                if (visible && netWrap.askingPsk) {
                                                    text = "";
                                                    Qt.callLater(() => forceActiveFocus());
                                                }
                                            }
                                            Keys.onReturnPressed: root.submitPsk(netWrap.modelData.ssid, pskField.text)
                                            Keys.onEnterPressed: root.submitPsk(netWrap.modelData.ssid, pskField.text)
                                            Keys.onEscapePressed: root.pskTargetSsid = ""

                                            Text {
                                                anchors.fill: parent
                                                verticalAlignment: Text.AlignVCenter
                                                visible: pskField.text.length === 0
                                                text: "Enter Wi-Fi password"
                                                textFormat: Text.PlainText
                                                color: Theme.textTertiary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                renderType: Text.QtRendering
                                            }
                                        }

                                        Item {
                                            id: eyeBtn
                                            anchors.right: parent.right
                                            anchors.rightMargin: 4
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 22
                                            height: 22

                                            StatusIcons {
                                                anchors.centerIn: parent
                                                width: 13
                                                height: 13
                                                kind: root.pskShow ? "eyeOff" : "eye"
                                                strokeColor: eyeMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                                            }

                                            MouseArea {
                                                id: eyeMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.pskShow = !root.pskShow
                                            }
                                        }
                                    }

                                    SmallPillBtn {
                                        id: cancelPskBtn
                                        anchors.verticalCenter: parent.verticalCenter
                                        label: "Cancel"
                                        onClicked: root.pskTargetSsid = ""
                                    }

                                    SmallPillBtn {
                                        id: joinPskBtn
                                        anchors.verticalCenter: parent.verticalCenter
                                        label: "Join"
                                        accentStyle: true
                                        onClicked: root.submitPsk(netWrap.modelData.ssid, pskField.text)
                                    }
                                }

                                Text {
                                    visible: root.pskError !== ""
                                    width: parent.width
                                    text: root.pskError
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    color: "#FF6961"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    renderType: Text.QtRendering
                                }
                            }
                        }
                    }
                }

                // Skeleton rows while initial nmcli status + scan results are loading
                Column {
                    visible: root.initialLoading && root.nearbyNetworks.length === 0
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: [0.46, 0.34, 0.40]

                        delegate: Item {
                            id: skelRow
                            required property real modelData
                            width: parent.width
                            height: 40

                            SequentialAnimation on opacity {
                                running: skelRow.visible
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.75; to: 0.32; duration: 700; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.32; to: 0.75; duration: 700; easing.type: Easing.InOutSine }
                            }

                            Rectangle {
                                id: skelCircle
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                color: Qt.rgba(1, 1, 1, 0.08)
                            }

                            Rectangle {
                                anchors.left: skelCircle.right
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.round(parent.width * skelRow.modelData)
                                height: 11
                                radius: 5.5
                                color: Qt.rgba(1, 1, 1, 0.09)
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 72
                                height: 16
                                radius: 5
                                color: Qt.rgba(1, 1, 1, 0.06)
                            }
                        }
                    }
                }

                Text {
                    visible: !root.initialLoading && root.nearbyNetworks.length === 0
                    width: parent.width
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: root.scanning ? "Scanning for networks…" : "No networks found"
                    textFormat: Text.PlainText
                    color: Theme.textTertiary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    renderType: Text.QtRendering
                }
            }
        }

        // ---------------- KNOWN / SAVED NETWORKS (COLLAPSIBLE) ----------------
        SettingsCard {
            visible: root.wifiEnabled && !root.initialLoading
            spacing: root.knownOpen ? 10 : 0

            Item {
                width: parent.width
                height: 24

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Known Networks"
                    textFormat: Text.PlainText
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    renderType: Text.QtRendering
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: knownCountTxt.implicitWidth + 12
                        height: 18
                        radius: 9
                        color: Theme.badgeBg

                        Text {
                            id: knownCountTxt
                            anchors.centerIn: parent
                            text: String(root.savedProfiles.length)
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                    }

                    StatusIcons {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12
                        height: 12
                        kind: "arrowRight"
                        rotation: root.knownOpen ? 90 : 0
                        strokeColor: Theme.textTertiary
                        Behavior on rotation { NumberAnimation { duration: 140 } }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.knownOpen = !root.knownOpen
                }
            }

            Column {
                id: savedCol
                visible: root.knownOpen
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.savedProfiles

                    delegate: Item {
                        id: savedRow
                        required property var modelData
                        width: savedCol.width
                        height: 38

                        Rectangle {
                            x: -6
                            width: savedRow.width + 12
                            height: savedRow.height
                            radius: 8
                            color: savedMa.containsMouse ? Theme.tileHoverBg : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        MouseArea {
                            id: savedMa
                            x: -6
                            width: savedRow.width + 12
                            height: savedRow.height
                            hoverEnabled: true
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.right: savedActions.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: savedRow.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: savedRow.modelData.connected ? Font.DemiBold : Font.Normal
                            renderType: Text.QtRendering
                        }

                        Row {
                            id: savedActions
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            SmallPillBtn {
                                visible: !savedRow.modelData.connected && savedRow.modelData.inRange
                                anchors.verticalCenter: parent.verticalCenter
                                label: "Connect"
                                onClicked: root.connectSavedProfile(savedRow.modelData.name)
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                color: wifiForgetMa.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.22) : Theme.badgeBg
                                Behavior on color { ColorAnimation { duration: 110 } }

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    kind: "trash"
                                    strokeColor: wifiForgetMa.containsMouse ? "#FF6961" : Theme.textSecondary
                                }

                                MouseArea {
                                    id: wifiForgetMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.forgetProfile(savedRow.modelData.name)
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.savedProfiles.length === 0
                    width: parent.width
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: "No saved Wi-Fi networks"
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
