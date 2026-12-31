pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../topbar"

// macOS Tahoe floating LocalSend window wrapping localgo-bin over IPC/SSE.
// Manual start/stop from inside the UI, always prompts Accept/Decline, clipboard auto-copy on.
Scope {
    id: root

    property bool opened: false
    property string selectedAlias: ""
    property string selectedIp: ""
    property bool showDirectIp: false
    property bool historyExpanded: false
    property string directIpText: ""

    readonly property bool hasSelection: selectedAlias.length > 0 || (showDirectIp && directIpText.trim().length > 0)
    readonly property string activeTargetAlias: showDirectIp && directIpText.trim().length > 0 ? "" : selectedAlias
    readonly property string activeTargetIp: showDirectIp ? directIpText.trim() : selectedIp

    function open() {
        root.opened = true;
        service.windowVisible = true;
        win.visible = true;
        service.probeStatus();
        service.loadHistory();
    }

    function close() {
        root.opened = false;
        service.windowVisible = false;
        root.showDirectIp = false;
        win.visible = false;
    }

    function toggle() {
        if (root.opened) close();
        else open();
    }

    function deviceIconKind(deviceType) {
        switch ((deviceType || "").toLowerCase()) {
        case "mobile":
        case "tablet":
            return "phone";
        case "laptop":
            return "laptop";
        case "desktop":
        case "server":
        case "headless":
            return "display";
        default:
            return "airdrop";
        }
    }

    function triggerSendFiles(peerAlias, peerIp) {
        const a = peerAlias !== undefined ? peerAlias : root.activeTargetAlias;
        const ip = peerIp !== undefined ? peerIp : (a ? "" : root.activeTargetIp);
        if (!a && !ip) {
            service.showToast("Pick a nearby device or enter an IP");
            return;
        }
        service.pickAndSendFiles(a, ip);
    }

    function triggerSendClipboard() {
        if (!root.activeTargetAlias && !root.activeTargetIp) {
            service.showToast("Pick a nearby device or enter an IP");
            return;
        }
        service.sendClipboard(root.activeTargetAlias, root.activeTargetAlias ? "" : root.activeTargetIp);
    }

    LocalSendService {
        id: service
    }

    // Keep selected peer valid if discovery updates
    Connections {
        target: service
        function onDevicesChanged() {
            if (!root.selectedAlias && service.devices.length === 1 && service.devices[0].available) {
                root.selectedAlias = service.devices[0].alias;
                root.selectedIp = service.devices[0].ip;
            }
        }
    }

    IpcHandler {
        target: "localgo"
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        function toggle(): void { root.toggle(); }
        function isOpen(): bool { return root.opened; }
        function start(): void { service.startServer(); }
        function stop(): void { service.stopServer(); }
        function sendFile(): void {
            if (!root.opened) root.open();
            root.triggerSendFiles();
        }
    }

    FloatingWindow {
        id: win
        title: "LocalSend"
        implicitWidth: 740
        implicitHeight: 540
        minimumSize: Qt.size(580, 440)
        visible: false
        color: "transparent"

        onClosed: {
            root.opened = false;
            service.windowVisible = false;
            win.visible = false;
        }

        Shortcut {
            sequence: "Escape"
            onActivated: {
                if (root.showDirectIp) {
                    root.showDirectIp = false;
                    root.directIpText = "";
                } else {
                    root.close();
                }
            }
        }
        Shortcut {
            sequence: "Ctrl+O"
            onActivated: if (service.running || root.hasSelection) root.triggerSendFiles()
        }
        Shortcut {
            sequence: "Ctrl+Shift+V"
            onActivated: if (root.hasSelection) root.triggerSendClipboard()
        }
        Shortcut {
            sequence: "Ctrl+R"
            onActivated: service.rescan()
        }

        Rectangle {
            id: card
            anchors.fill: parent
            readonly property int windowRadius: 16
            radius: windowRadius
            color: Qt.rgba(26 / 255, 26 / 255, 30 / 255, 0.96)
            clip: true

            GlassRim {
                anchors.fill: parent
                radius: card.windowRadius
                z: 20
            }

            // ---------------- TOP TITLEBAR ----------------
            Rectangle {
                id: titleBar
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 48
                color: Qt.rgba(19 / 255, 20 / 255, 24 / 255, 0.92)
                topLeftRadius: card.windowRadius
                topRightRadius: card.windowRadius

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: win.startSystemMove()
                }

                // Traffic lights
                Row {
                    z: 2
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Item {
                        width: 12
                        height: 12
                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: closeMouse.pressed ? "#D14D45" : "#FF5F57"
                            StatusIcons {
                                anchors.centerIn: parent
                                width: 9
                                height: 9
                                kind: "close"
                                strokeColor: Qt.rgba(0.32, 0.03, 0.03, 0.85)
                                opacity: closeMouse.containsMouse ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                            }
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.close()
                        }
                    }
                    Rectangle { width: 12; height: 12; radius: 6; color: Qt.rgba(1, 1, 1, 0.16) }
                    Rectangle { width: 12; height: 12; radius: 6; color: Qt.rgba(1, 1, 1, 0.16) }
                }

                // Centered title + status pill
                Row {
                    anchors.centerIn: parent
                    spacing: 8

                    StatusIcons {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        kind: "airdrop"
                        strokeColor: service.running ? Theme.accent : Theme.textSecondary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "LocalSend"
                        color: Theme.textPrimary
                        font.family: Theme.fontDisplay
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 20
                        radius: 10
                        width: statusPillRow.implicitWidth + 14
                        color: service.running
                            ? Qt.rgba(48 / 255, 209 / 255, 88 / 255, 0.16)
                            : Qt.rgba(1, 1, 1, 0.08)

                        Row {
                            id: statusPillRow
                            anchors.centerIn: parent
                            spacing: 5
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: service.running
                                    ? "#30D158"
                                    : (service.starting ? "#FF9F0A" : Qt.rgba(1, 1, 1, 0.35))
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: service.running ? "Receiving" : (service.starting ? "Starting…" : "Stopped")
                                color: service.running ? "#6FE38E" : Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                renderType: Text.QtRendering
                            }
                        }
                    }
                }

                // Right Stop pill (shown only while receiving/starting to avoid competing with hero CTA)
                Rectangle {
                    z: 2
                    visible: service.running || service.starting
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    height: 26
                    radius: 13
                    width: srvBtnText.implicitWidth + 24
                    color: srvMa.containsMouse ? Qt.rgba(1, 69 / 255, 58 / 255, 0.25) : Qt.rgba(1, 1, 1, 0.09)
                    border.width: 1
                    border.color: srvMa.containsMouse
                        ? Qt.rgba(1, 69 / 255, 58 / 255, 0.45)
                        : Qt.rgba(1, 1, 1, 0.12)

                    Text {
                        id: srvBtnText
                        anchors.centerIn: parent
                        text: service.starting && !service.running ? "Cancel" : "Stop"
                        color: srvMa.containsMouse ? "#FF7B73" : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }

                    MouseArea {
                        id: srvMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: service.stopServer()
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

            // ---------------- TOAST BAR ----------------
            Rectangle {
                id: toastPill
                z: 15
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                height: 32
                radius: 16
                width: toastText.implicitWidth + 28
                color: Qt.rgba(16 / 255, 16 / 255, 20 / 255, 0.94)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)
                visible: opacity > 0.01
                opacity: service.bannerToast.length > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve } }

                Text {
                    id: toastText
                    anchors.centerIn: parent
                    text: service.bannerToast
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                }
            }

            // ---------------- OFFLINE HERO STATE ----------------
            Item {
                anchors.top: titleBar.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                visible: !service.running

                Column {
                    anchors.centerIn: parent
                    width: Math.min(420, parent.width - 48)
                    spacing: 16

                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 124
                        height: 124

                        Rectangle {
                            anchors.centerIn: parent
                            width: 120
                            height: 120
                            radius: 60
                            color: "transparent"
                            border.width: 1
                            border.color: service.starting
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)
                                : Qt.rgba(1, 1, 1, 0.07)
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 88
                            height: 88
                            radius: 44
                            color: service.starting
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                : Qt.rgba(1, 1, 1, 0.055)
                            border.width: 1
                            border.color: service.starting
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.42)
                                : Qt.rgba(1, 1, 1, 0.10)

                            StatusIcons {
                                anchors.centerIn: parent
                                width: 48
                                height: 48
                                kind: "airdrop"
                                strokeColor: service.starting ? Theme.accent : Qt.rgba(1, 1, 1, 0.80)
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: service.starting ? "Starting LocalSend…" : "Ready to share nearby"
                            color: Theme.textPrimary
                            font.family: Theme.fontDisplay
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            renderType: Text.QtRendering
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: "Receiver stays off until you start it — zero background RAM. Incoming text auto-copies to your clipboard and files always ask before saving."
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            lineHeight: 1.35
                            renderType: Text.QtRendering
                        }
                    }

                    Rectangle {
                        visible: service.statusError.length > 0
                        width: parent.width
                        height: errHeroText.implicitHeight + 16
                        radius: 10
                        color: Qt.rgba(1, 69 / 255, 58 / 255, 0.14)
                        border.width: 1
                        border.color: Qt.rgba(1, 69 / 255, 58 / 255, 0.35)

                        Text {
                            id: errHeroText
                            anchors.centerIn: parent
                            width: parent.width - 20
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: service.statusError
                            textFormat: Text.PlainText
                            color: "#FF857D"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            renderType: Text.QtRendering
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10

                        Rectangle {
                            height: 36
                            radius: 18
                            width: startCtaRow.implicitWidth + 32
                            color: startCtaMa.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                            opacity: service.starting ? 0.65 : 1.0

                            Row {
                                id: startCtaRow
                                anchors.centerIn: parent
                                spacing: 7
                                StatusIcons {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    kind: "airdrop"
                                    strokeColor: Theme.accentInk
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: service.starting ? "Starting…" : "Start Receiving"
                                    color: Theme.accentInk
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    renderType: Text.QtRendering
                                }
                            }

                            MouseArea {
                                id: startCtaMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: !service.starting
                                onClicked: service.startServer()
                            }
                        }

                        Rectangle {
                            height: 36
                            radius: 18
                            width: dlOffRow.implicitWidth + 24
                            color: dlOffMa.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.075)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.10)

                            Row {
                                id: dlOffRow
                                anchors.centerIn: parent
                                spacing: 6
                                StatusIcons {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 13
                                    height: 13
                                    kind: "folder"
                                    strokeColor: Theme.textPrimary
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Downloads"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    renderType: Text.QtRendering
                                }
                            }
                            MouseArea {
                                id: dlOffMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: service.openFolder(service.downloadDir)
                            }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "LocalSend v2.2 · localgo"
                        color: Theme.textTertiary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        renderType: Text.QtRendering
                    }
                }
            }

            // ---------------- ACTIVE DASHBOARD ----------------
            Flickable {
                id: scroll
                anchors.top: titleBar.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 18
                contentWidth: width
                contentHeight: contentCol.implicitHeight + 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                visible: service.running

                Column {
                    id: contentCol
                    width: scroll.width
                    spacing: 14

                    // 1. Incoming Pending Approval Cards
                    Repeater {
                        model: service.pending
                        delegate: Rectangle {
                            id: pendCard
                            required property var modelData
                            readonly property string pid: modelData.pendingId || modelData.id || ""
                            readonly property string senderName: modelData.sender || modelData.alias || "Nearby device"
                            readonly property var fileList: Array.isArray(modelData.files) ? modelData.files : []
                            readonly property real totalSz: {
                                let sum = 0;
                                for (let i = 0; i < fileList.length; i++) sum += Number(fileList[i].size || 0);
                                return sum;
                            }

                            width: contentCol.width
                            height: pendCol.implicitHeight + 28
                            radius: 12
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                            border.width: 1
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                            Column {
                                id: pendCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 10

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    Rectangle {
                                        width: 36
                                        height: 36
                                        radius: 18
                                        color: Theme.accent
                                        StatusIcons {
                                            anchors.centerIn: parent
                                            width: 17
                                            height: 17
                                            kind: "download"
                                            strokeColor: Theme.accentInk
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 210
                                        spacing: 2
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: pendCard.senderName + " wants to share"
                                            textFormat: Text.PlainText
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            renderType: Text.QtRendering
                                        }
                                        Text {
                                            text: pendCard.fileList.length + (pendCard.fileList.length === 1 ? " item" : " items")
                                                + (pendCard.totalSz > 0 ? " · " + service.formatBytes(pendCard.totalSz) : "")
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.features: ({ "tnum": 1 })
                                            renderType: Text.QtRendering
                                        }
                                    }

                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Rectangle {
                                            height: 28
                                            radius: 14
                                            width: 72
                                            color: decMa.containsMouse ? Qt.rgba(1, 69 / 255, 58 / 255, 0.24) : Qt.rgba(1, 1, 1, 0.10)
                                            Text {
                                                anchors.centerIn: parent
                                                text: "Decline"
                                                color: decMa.containsMouse ? "#FF8A82" : Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                renderType: Text.QtRendering
                                            }
                                            MouseArea {
                                                id: decMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: service.rejectPending(pendCard.pid)
                                            }
                                        }

                                        Rectangle {
                                            height: 28
                                            radius: 14
                                            width: 74
                                            color: accMa.containsMouse ? "#42DF6A" : "#30D158"
                                            Text {
                                                anchors.centerIn: parent
                                                text: "Accept"
                                                color: "#0A1E10"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                renderType: Text.QtRendering
                                            }
                                            MouseArea {
                                                id: accMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: service.acceptPending(pendCard.pid)
                                            }
                                        }
                                    }
                                }

                                Flow {
                                    width: parent.width
                                    spacing: 6
                                    visible: pendCard.fileList.length > 0
                                    Repeater {
                                        model: pendCard.fileList.slice(0, 6)
                                        delegate: Rectangle {
                                            required property var modelData
                                            height: 22
                                            radius: 6
                                            width: Math.min(260, fileTagRow.implicitWidth + 14)
                                            color: Qt.rgba(0, 0, 0, 0.24)
                                            Row {
                                                id: fileTagRow
                                                anchors.centerIn: parent
                                                spacing: 5
                                                Text {
                                                    text: modelData.fileName || modelData.name || "file"
                                                    textFormat: Text.PlainText
                                                    elide: Text.ElideMiddle
                                                    maximumLineCount: 1
                                                    width: Math.min(180, implicitWidth)
                                                    color: Theme.textPrimary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 11
                                                    renderType: Text.QtRendering
                                                }
                                                Text {
                                                    visible: Number(modelData.size || 0) > 0
                                                    text: service.formatBytes(modelData.size || 0)
                                                    color: Theme.textTertiary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 10
                                                    font.features: ({ "tnum": 1 })
                                                    renderType: Text.QtRendering
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2. Identity & Quick Actions Card
                    Rectangle {
                        id: identityCard
                        width: contentCol.width
                        height: 68
                        radius: 12
                        color: Qt.rgba(1, 1, 1, 0.055)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.09)

                        Rectangle {
                            id: idAvatar
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            height: 40
                            radius: 20
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                            StatusIcons {
                                anchors.centerIn: parent
                                width: 22
                                height: 22
                                kind: "airdrop"
                                strokeColor: Theme.accent
                            }
                        }

                        Row {
                            id: idActions
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Rectangle {
                                height: 32
                                radius: 9
                                width: clipRow.implicitWidth + 20
                                color: root.hasSelection
                                    ? (clipMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.09))
                                    : Qt.rgba(1, 1, 1, 0.05)
                                border.width: 1
                                border.color: root.hasSelection ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)

                                Row {
                                    id: clipRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    StatusIcons {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 13
                                        height: 13
                                        kind: "clipboard"
                                        strokeColor: root.hasSelection ? Theme.textPrimary : Theme.textTertiary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Send Text"
                                        color: root.hasSelection ? Theme.textPrimary : Theme.textTertiary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        renderType: Text.QtRendering
                                    }
                                }
                                MouseArea {
                                    id: clipMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: root.hasSelection ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.triggerSendClipboard()
                                }
                            }

                            Rectangle {
                                height: 32
                                radius: 9
                                width: sendBtnRow.implicitWidth + 22
                                color: root.hasSelection
                                    ? (sendMa.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
                                    : Qt.rgba(1, 1, 1, 0.08)
                                border.width: root.hasSelection ? 0 : 1
                                border.color: Qt.rgba(1, 1, 1, 0.08)

                                Row {
                                    id: sendBtnRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    StatusIcons {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 13
                                        height: 13
                                        kind: "send"
                                        strokeColor: root.hasSelection ? Theme.accentInk : Theme.textTertiary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Send Files"
                                        color: root.hasSelection ? Theme.accentInk : Theme.textTertiary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        renderType: Text.QtRendering
                                    }
                                }
                                MouseArea {
                                    id: sendMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: root.hasSelection ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.triggerSendFiles()
                                }
                            }
                        }

                        Column {
                            anchors.left: idAvatar.right
                            anchors.leftMargin: 12
                            anchors.right: idActions.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: service.alias || "This Device"
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }

                            Row {
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: service.protocol.toUpperCase() + " :" + service.port + " · Clipboard on"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.features: ({ "tnum": 1 })
                                    renderType: Text.QtRendering
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 18
                                    radius: 5
                                    width: dlChipRow.implicitWidth + 10
                                    color: dlChipMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                                    Row {
                                        id: dlChipRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        StatusIcons {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 10
                                            height: 10
                                            kind: "folder"
                                            strokeColor: Theme.textSecondary
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: service.downloadDir.split("/").pop() || "Downloads"
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            renderType: Text.QtRendering
                                        }
                                    }
                                    MouseArea {
                                        id: dlChipMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: service.openFolder(service.downloadDir)
                                    }
                                }
                            }
                        }
                    }

                    // 3. Nearby Devices Section Header
                    Item {
                        width: contentCol.width
                        height: 26

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Nearby Devices"
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                height: 18
                                radius: 9
                                width: Math.max(18, devCountTxt.implicitWidth + 10)
                                color: Qt.rgba(1, 1, 1, 0.09)
                                Text {
                                    id: devCountTxt
                                    anchors.centerIn: parent
                                    text: String(service.devices.length)
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    renderType: Text.QtRendering
                                }
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                height: 24
                                radius: 12
                                width: ipToggleTxt.implicitWidth + 18
                                color: root.showDirectIp
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                    : (ipTogMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07))
                                Text {
                                    id: ipToggleTxt
                                    anchors.centerIn: parent
                                    text: root.showDirectIp ? "Hide IP" : "Send to IP…"
                                    color: root.showDirectIp ? Theme.accent : Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    renderType: Text.QtRendering
                                }
                                MouseArea {
                                    id: ipTogMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.showDirectIp = !root.showDirectIp;
                                        if (root.showDirectIp) directIpInput.forceActiveFocus();
                                    }
                                }
                            }

                            Rectangle {
                                height: 24
                                radius: 12
                                width: rescanRow.implicitWidth + 16
                                color: rescanMa.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.07)

                                Row {
                                    id: rescanRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    StatusIcons {
                                        id: rescanIcon
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 11
                                        height: 11
                                        kind: "refresh"
                                        strokeColor: Theme.textPrimary
                                        RotationAnimation on rotation {
                                            from: 0; to: 360; duration: 850
                                            loops: Animation.Infinite
                                            running: service.scanning
                                        }
                                        onRotationChanged: {
                                            if (!service.scanning && rotation !== 0) rotation = 0;
                                        }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: service.scanning ? "Scanning…" : "Rescan"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        renderType: Text.QtRendering
                                    }
                                }
                                MouseArea {
                                    id: rescanMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: service.rescan()
                                }
                            }
                        }
                    }

                    // Optional direct IP fallback bar
                    Rectangle {
                        visible: root.showDirectIp
                        width: contentCol.width
                        height: 44
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: directIpInput.activeFocus ? Theme.accent : Qt.rgba(1, 1, 1, 0.10)

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            TextInput {
                                id: directIpInput
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 110
                                color: Theme.textPrimary
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.accentInk
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.features: ({ "tnum": 1 })
                                text: root.directIpText
                                onTextChanged: root.directIpText = text
                                onAccepted: root.triggerSendFiles("", root.directIpText.trim())

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: directIpInput.text.length === 0
                                    text: "Enter IP or host (e.g. 192.168.1.42:53317)"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    renderType: Text.QtRendering
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                height: 26
                                radius: 7
                                width: 88
                                color: root.directIpText.trim().length > 0 ? Theme.accent : Qt.rgba(1, 1, 1, 0.09)
                                Text {
                                    anchors.centerIn: parent
                                    text: "Send Files"
                                    color: root.directIpText.trim().length > 0 ? Theme.accentInk : Theme.textTertiary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    renderType: Text.QtRendering
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: root.directIpText.trim().length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.triggerSendFiles("", root.directIpText.trim())
                                }
                            }
                        }
                    }

                    // Devices empty state with calm breathing radar rings
                    Rectangle {
                        id: emptyDevicesCard
                        visible: service.devices.length === 0
                        width: contentCol.width
                        height: (service.transfers.length === 0 && service.pending.length === 0) ? 240 : 120
                        radius: 12
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.07)
                        clip: true

                        Column {
                            anchors.centerIn: parent
                            spacing: 10

                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 88
                                height: 88
                                visible: emptyDevicesCard.height >= 200

                                Rectangle {
                                    id: radarRing1
                                    anchors.centerIn: parent
                                    width: 84; height: 84; radius: 42
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.accent
                                    opacity: 0.0
                                    scale: 0.45
                                    ParallelAnimation {
                                        running: emptyDevicesCard.visible && emptyDevicesCard.height >= 200 && root.opened && service.running
                                        loops: Animation.Infinite
                                        NumberAnimation { target: radarRing1; property: "scale"; from: 0.42; to: 1.15; duration: 2400; easing.type: Easing.OutCubic }
                                        SequentialAnimation {
                                            NumberAnimation { target: radarRing1; property: "opacity"; from: 0.0; to: 0.34; duration: 450 }
                                            NumberAnimation { target: radarRing1; property: "opacity"; from: 0.34; to: 0.0; duration: 1950 }
                                        }
                                    }
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 54; height: 54; radius: 27
                                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)

                                    StatusIcons {
                                        anchors.centerIn: parent
                                        width: 28; height: 28
                                        kind: "airdrop"
                                        strokeColor: Theme.accent
                                    }
                                }
                            }

                            Column {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 4
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: service.scanning ? "Looking for LocalSend devices…" : "Listening for nearby devices"
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    renderType: Text.QtRendering
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Open LocalSend on your phone or another device on the same Wi-Fi"
                                    color: Theme.textTertiary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    renderType: Text.QtRendering
                                }
                            }
                        }
                    }

                    // Devices 2-column grid
                    Grid {
                        visible: service.devices.length > 0
                        width: contentCol.width
                        columns: contentCol.width >= 600 ? 2 : 1
                        columnSpacing: 10
                        rowSpacing: 10

                        Repeater {
                            model: service.devices
                            delegate: Rectangle {
                                id: peerCard
                                required property var modelData
                                readonly property bool selected: !root.showDirectIp && root.selectedAlias === modelData.alias
                                readonly property bool online: modelData.available !== false

                                width: contentCol.width >= 600 ? Math.floor((contentCol.width - 10) / 2) : contentCol.width
                                height: 64
                                radius: 12
                                color: peerCard.selected
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                                    : (peerMa.containsMouse ? Qt.rgba(1, 1, 1, 0.085) : Qt.rgba(1, 1, 1, 0.055))
                                border.width: 1
                                border.color: peerCard.selected
                                    ? Theme.accent
                                    : (peerMa.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.09))

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 11

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 38
                                        height: 38
                                        radius: 19
                                        color: peerCard.selected
                                            ? Theme.accent
                                            : Qt.rgba(1, 1, 1, 0.09)

                                        StatusIcons {
                                            anchors.centerIn: parent
                                            width: 18
                                            height: 18
                                            kind: root.deviceIconKind(peerCard.modelData.deviceType)
                                            strokeColor: peerCard.selected ? Theme.accentInk : Theme.textPrimary
                                        }

                                        Rectangle {
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            width: 9
                                            height: 9
                                            radius: 4.5
                                            color: peerCard.online ? "#30D158" : Qt.rgba(1, 1, 1, 0.30)
                                            border.width: 1.5
                                            border.color: Qt.rgba(26 / 255, 26 / 255, 30 / 255, 0.96)
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 118
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: peerCard.modelData.alias
                                            textFormat: Text.PlainText
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            renderType: Text.QtRendering
                                        }
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: peerCard.online
                                                ? peerCard.modelData.ip
                                                : (peerCard.modelData.ip + " · Open LocalSend")
                                            textFormat: Text.PlainText
                                            color: peerCard.online ? Theme.textTertiary : "#FF9F0A"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.features: ({ "tnum": 1 })
                                            renderType: Text.QtRendering
                                        }
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 26
                                        radius: 13
                                        width: 56
                                        visible: peerCard.online && (peerCard.selected || peerMa.containsMouse)
                                        color: sendPeerMa.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Qt.rgba(1, 1, 1, 0.12)
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Send"
                                            color: sendPeerMa.containsMouse ? Theme.accentInk : Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            renderType: Text.QtRendering
                                        }
                                        MouseArea {
                                            id: sendPeerMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.selectedAlias = peerCard.modelData.alias;
                                                root.selectedIp = peerCard.modelData.ip;
                                                root.showDirectIp = false;
                                                root.triggerSendFiles(peerCard.modelData.alias, "");
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: peerMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    z: -1
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.showDirectIp = false;
                                        root.selectedAlias = peerCard.modelData.alias;
                                        root.selectedIp = peerCard.modelData.ip;
                                    }
                                    onDoubleClicked: {
                                        if (peerCard.online) {
                                            root.showDirectIp = false;
                                            root.selectedAlias = peerCard.modelData.alias;
                                            root.selectedIp = peerCard.modelData.ip;
                                            root.triggerSendFiles(peerCard.modelData.alias, "");
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 4. Live Session Transfers
                    Column {
                        visible: service.transfers.length > 0
                        width: contentCol.width
                        spacing: 8

                        Item {
                            width: parent.width
                            height: 22
                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Transfers"
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Clear"
                                color: clrTrMa.containsMouse ? Theme.textPrimary : Theme.textTertiary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                renderType: Text.QtRendering
                                MouseArea {
                                    id: clrTrMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: service.clearFinishedTransfers()
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: trListCol.implicitHeight + 16
                            radius: 12
                            color: Qt.rgba(1, 1, 1, 0.055)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.09)

                            Column {
                                id: trListCol
                                x: 12
                                y: 8
                                width: parent.width - 24
                                spacing: 8

                                Repeater {
                                    model: service.transfers
                                    delegate: Column {
                                        required property var modelData
                                        width: trListCol.width
                                        spacing: 4

                                        Row {
                                            width: parent.width
                                            spacing: 8
                                            StatusIcons {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 13
                                                height: 13
                                                kind: modelData.direction === "in" ? "download" : "send"
                                                strokeColor: modelData.status === "failed"
                                                    ? "#FF6961"
                                                    : (modelData.status === "done" ? "#30D158" : Theme.accent)
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - 140
                                                elide: Text.ElideMiddle
                                                text: modelData.label + "  ·  " + modelData.peer
                                                textFormat: Text.PlainText
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                renderType: Text.QtRendering
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 108
                                                horizontalAlignment: Text.AlignRight
                                                text: {
                                                    if (modelData.status === "done") return "Done";
                                                    if (modelData.status === "failed") return "Failed";
                                                    if (modelData.status === "declined") return "Declined";
                                                    if (modelData.status === "waiting") return "Waiting…";
                                                    return Math.round((modelData.progress || 0) * 100) + "%";
                                                }
                                                color: modelData.status === "done"
                                                    ? "#6FE38E"
                                                    : (modelData.status === "failed" ? "#FF857D" : Theme.textSecondary)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.features: ({ "tnum": 1 })
                                                renderType: Text.QtRendering
                                            }
                                        }

                                        Rectangle {
                                            visible: modelData.status === "waiting" || modelData.status === "active"
                                            width: parent.width
                                            height: 4
                                            radius: 2
                                            color: Qt.rgba(1, 1, 1, 0.10)
                                            Rectangle {
                                                height: parent.height
                                                radius: 2
                                                width: Math.max(8, parent.width * Math.min(1, Math.max(0.04, modelData.progress || 0)))
                                                color: Theme.accent
                                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                            }
                                        }

                                        Text {
                                            visible: modelData.status === "failed" && modelData.error && modelData.error.length > 0
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: modelData.error
                                            textFormat: Text.PlainText
                                            color: "#FF857D"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            renderType: Text.QtRendering
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 5. Recent History (collapsible)
                    Rectangle {
                        visible: service.history.length > 0
                        width: contentCol.width
                        height: histCol.implicitHeight + 20
                        radius: 12
                        color: Qt.rgba(1, 1, 1, 0.045)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.08)

                        Column {
                            id: histCol
                            x: 12
                            y: 10
                            width: parent.width - 24
                            spacing: 8

                            Item {
                                width: parent.width
                                height: 22
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.historyExpanded = !root.historyExpanded
                                }
                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6
                                    StatusIcons {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 11
                                        height: 11
                                        kind: "arrowRight"
                                        strokeColor: Theme.textSecondary
                                        rotation: root.historyExpanded ? 90 : 0
                                        Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Recent History"
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        renderType: Text.QtRendering
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "(" + service.history.length + ")"
                                        color: Theme.textTertiary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.features: ({ "tnum": 1 })
                                        renderType: Text.QtRendering
                                    }
                                }
                            }

                            Column {
                                visible: root.historyExpanded
                                width: parent.width
                                spacing: 4
                                Repeater {
                                    model: service.history.slice(0, 8)
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: histCol.width
                                        height: 30
                                        radius: 8
                                        color: hRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 6
                                            anchors.rightMargin: 6
                                            spacing: 8
                                            StatusIcons {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 12
                                                height: 12
                                                kind: (modelData.direction || "receive") === "send" ? "send" : "download"
                                                strokeColor: Theme.textSecondary
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - 170
                                                elide: Text.ElideMiddle
                                                text: modelData.filename || modelData.file || modelData.path || "item"
                                                textFormat: Text.PlainText
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                renderType: Text.QtRendering
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 68
                                                horizontalAlignment: Text.AlignRight
                                                text: service.formatBytes(modelData.size || 0)
                                                color: Theme.textTertiary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.features: ({ "tnum": 1 })
                                                renderType: Text.QtRendering
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 58
                                                horizontalAlignment: Text.AlignRight
                                                text: service.formatRel(modelData.timestamp || modelData.time || "")
                                                color: Theme.textTertiary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.features: ({ "tnum": 1 })
                                                renderType: Text.QtRendering
                                            }
                                        }

                                        MouseArea {
                                            id: hRowMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: service.openFolder(service.downloadDir)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
