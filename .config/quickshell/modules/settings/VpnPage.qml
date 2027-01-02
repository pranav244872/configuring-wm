pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import ".."
import "../topbar"

Column {
    id: root
    spacing: 14
    property bool adding: false
    property var rows: []
    property var items: []
    property string expanded: ""
    property string deleting: ""
    property string notice: ""
    property bool failed: false
    property string pasted: ""
    property string operation: ""
    property string payload: ""
    property string health: ""
    property string current: ""
    readonly property color mint: "#73edc3"
    property bool initialLoading: true
    property bool unavailable: false
    readonly property string routeWarnings: active ? ["4", "6"].filter(v => active.routes[v] !== "tunnelled")
        .map(v => "IPv" + v + " " + active.routes[v]).join("   ·   ") : ""
    readonly property string helper: Quickshell.shellDir + "/modules/settings/vpn.py"
    property bool verified: false
    property double since: Date.now()
    property int elapsed: 0
    Timer {
        running: !!root.active && root.expanded === root.current
        interval: 1000
        triggeredOnStart: true
        repeat: true
        onTriggered: root.elapsed = Math.floor((Date.now() - root.since) / 1000)
    }

    function bytes(value) {
        if (value == null) return "—"
        const unit = Math.min(4, Math.floor(Math.log2(Math.max(value, 1)) / 10))
        return (value / Math.pow(1024, unit)).toFixed(unit ? 1 : 0) + " " + ["B", "KiB", "MiB", "GiB", "TiB"][unit]
    }
    function checkIp() {
        if (!current || checkWorker.running) return
        checkWorker.uuid = current
        checkWorker.stdinEnabled = true
        checkWorker.running = true
    }
    Process {
        id: checkWorker
        property string uuid
        command: ["timeout", "12", "python3", root.helper]
        onStarted: {
            write(JSON.stringify({op: "check", uuid: uuid}))
            stdinEnabled = false
        }
        stdout: StdioCollector { id: checkOutput }
        onExited: {
            if (uuid !== root.current) {
                if (root.current) checkSoon.restart()
                return
            }
            let result = {}
            try { result = JSON.parse(checkOutput.text) } catch (e) {}
            root.verified = !!result.address
            root.health = result.address ? "Exit IP   " + result.address : result.health || "Couldn’t verify the exit IP"
        }
    }
    readonly property bool busy: operation !== ""
    readonly property var active: unavailable ? undefined : rows.find(p => p.device)
    readonly property bool ready: items.some(i => !i.error)

    function send(op, args = {}) {
        if (busy) return
        if (op !== "list") notice = ""
        operation = op
        payload = JSON.stringify(Object.assign({op: op}, args))
        worker.stdinEnabled = true
        worker.running = true
    }
    function cancel() {
        adding = false
        editor.clear()
        pasted = ""
        items = []
    }
    function submit() {
        if (!items.length) send("preview", {text: editor.text})
        else if (ready) send("add", {text: editor.text, items: items})
    }
    function finish(result) {
        const op = operation
        operation = ""
        payload = ""
        if (op === "list") {
            if (unavailable && !result.error) notice = ""
            unavailable = !!result.error
        }
        if (result.error) {
            failed = true
            notice = result.error
            if (op === "list") {
                current = ""
                initialLoading = false
            } else if (!adding) refresh.restart()
            return
        }
        if (op === "list") {
            rows = result.rows
            const id = active?.uuid || ""
            if (current !== id) {
                since = Date.now()
                current = id
                verified = false
                health = ""
                if (id) checkSoon.restart()
            }
            initialLoading = false
        } else if (op === "preview") {
            if (adding) { notice = ""; items = result.items }
        } else if (op === "file") {
            if (adding && result.text) editor.text = result.text
        } else {
            if (op === "add") {
                if (pasted && Quickshell.clipboardText === pasted) Quickshell.clipboardText = ""
                cancel()
            }
            expanded = ""
            deleting = ""
            notice = result.message
            failed = false
            toast.restart()
            refresh.restart()
        }
    }

    Process {
        id: worker
        command: ["timeout", "130", "python3", root.helper]
        onStarted: {
            write(root.payload)
            stdinEnabled = false
        }
        stdout: StdioCollector { id: output }
        onExited: {
            let result
            try { result = JSON.parse(output.text) }
            catch (e) { result = {error: "VPN helper failed. Check python-gobject and libnm."} }
            root.finish(result)
        }
    }
    Component.onCompleted: send("list")
    Timer { id: refresh; interval: 100; onTriggered: root.send("list") }
    Timer { id: toast; interval: 4000; onTriggered: if (!root.failed) root.notice = "" }
    Timer { interval: 5000; running: !root.adding; repeat: true; onTriggered: root.send("list") }
    Timer {
        id: checkSoon
        interval: 150
        onTriggered: root.checkIp()
    }
    Shortcut { sequence: "Ctrl+Return"; enabled: root.adding && !root.busy; onActivated: root.submit() }

    component LabelText: Text {
        width: parent.width
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: 12
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
    component Pill: Button {
        id: button
        property bool primary: false
        property bool danger: false
        enabled: !root.busy
        opacity: enabled || root.operation === "list" ? 1 : 0.55
        horizontalPadding: 13
        implicitHeight: 30
        contentItem: Text {
            text: button.text
            color: button.primary ? Theme.accentInk : button.danger ? "#ff827b" : Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 15
            color: button.primary ? Theme.accent : button.hovered ? Theme.hoverBgStrong : Theme.badgeBg
        }
    }
    component Field: TextField {
        width: parent.width
        color: Theme.textPrimary
        padding: 9
        placeholderTextColor: Theme.textSecondary
        background: Rectangle { radius: 8; color: "#32000000" }
    }

    component Glyph: StatusIcons {
        width: 16
        height: width
        anchors.verticalCenter: parent.verticalCenter
        strokeColor: Theme.textSecondary
    }
    component IconButton: Button {
        id: tool
        required property string kind
        required property string hint
        implicitWidth: 28
        implicitHeight: 28
        enabled: !root.busy
        Accessible.name: hint
        ToolTip.text: hint
        ToolTip.visible: hovered
        ToolTip.delay: 450
        background: Rectangle {
            radius: 14
            color: tool.hovered ? Theme.hoverBgStrong : "transparent"
            StatusIcons {
                anchors.centerIn: parent
                width: 15
                height: 15
                kind: tool.kind
                strokeColor: tool.hovered ? Theme.textPrimary : Theme.textSecondary
            }
        }
    }
    component Metric: Row {
        id: metric
        required property string kind
        required property string value
        property int angle: 0
        spacing: 5
        Glyph { kind: metric.kind; rotation: metric.angle; strokeColor: root.mint }
        LabelText { width: implicitWidth; text: metric.value; color: Theme.textPrimary }
    }
    component Rule: Rectangle {
        width: parent.width
        height: 1
        color: Theme.divider
    }

    SettingsCard {
        visible: !root.adding
        spacing: 12
        border.color: root.active ? "#395ee5b5" : Theme.divider
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.active ? "#213c37" : "#30313a" }
            GradientStop { position: 1; color: root.active ? "#232d30" : "#27282e" }
        }
        Row {
            width: parent.width
            spacing: 12
            Rectangle {
                width: 52; height: 52; radius: 26
                color: root.active ? "#175be4b0" : Theme.badgeBg
                border.color: root.active ? "#3469eaca" : Theme.divider
                StatusIcons {
                    anchors.centerIn: parent
                    width: 36; height: 36
                    kind: root.active ? "vpnConnected" : "vpnIdle"
                    strokeColor: root.active ? root.mint : Theme.textSecondary
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 64 - (disconnectBtn.visible ? disconnectBtn.width + 12 : 0)
                spacing: 3
                LabelText {
                    text: root.unavailable ? "Status unavailable" : root.active ? "Connected" : "Disconnected"
                    color: Theme.textPrimary
                    font.family: Theme.fontDisplay
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
                LabelText {
                    text: root.unavailable ? "Check NetworkManager and refresh." : root.active ? root.active.name + "   ·   WireGuard"
                                      : root.rows.length ? "Choose a profile to connect." : "Add a WireGuard configuration to begin."
                    color: root.active ? root.mint : Theme.textSecondary
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }
            Pill {
                id: disconnectBtn
                anchors.verticalCenter: parent.verticalCenter
                visible: !!root.active
                text: root.operation === "down" ? "Disconnecting…" : "Disconnect"
                onClicked: root.send("down", {uuid: root.current})
            }
        }
        Rule { visible: !!root.active }
        Item {
            visible: !!root.active
            width: parent.width
            height: 24
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.width < 430 ? 9 : 18
                Metric { kind: "vpnTransfer"; value: root.bytes(root.active?.rx) }
                Metric { kind: "vpnTransfer"; angle: 180; value: root.bytes(root.active?.tx) }
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Repeater {
                    model: ["4", "6"]
                    delegate: Row {
                        id: route
                        required property string modelData
                        readonly property string state: root.active?.routes[modelData] || ""
                        spacing: 3
                        Glyph {
                            width: 13
                            kind: route.state === "tunnelled" ? "check" : "close"
                            strokeColor: route.state === "tunnelled" ? root.mint : "#ffbd62"
                        }
                        LabelText {
                            width: implicitWidth
                            text: "IPv" + route.modelData
                            color: Theme.textPrimary
                        }
                    }
                }
            }
        }
        Row {
            visible: !!root.active
            width: parent.width
            spacing: 6
            Glyph { kind: "vpnWorld" }
            LabelText {
                width: parent.width - 56
                anchors.verticalCenter: parent.verticalCenter
                text: checkWorker.running ? "Checking exit IP…" : root.health
                color: root.verified ? Theme.textSecondary : "#ffca80"
            }
            IconButton {
                kind: "refresh"
                hint: "Check exit IP"
                enabled: !checkWorker.running && !root.busy
                onClicked: root.checkIp()
            }
        }
        LabelText {
            visible: root.routeWarnings.length > 0
            text: root.routeWarnings
            color: "#ffca80"
        }
    }
    LabelText {
        visible: text.length > 0
        text: root.operation === "up" ? (root.active ? "Switching VPN…" : "Connecting…") : root.notice
        color: root.failed ? "#ff827b" : Theme.textPrimary
    }
    SettingsSectionHeader {
        title: root.adding ? "New WireGuard Profile" : "WireGuard Profiles"
        IconButton {
            visible: !root.adding
            kind: "refresh"
            hint: "Refresh profiles"
            onClicked: root.send("list")
        }
        Pill {
            text: root.adding ? "Cancel" : "+  Add VPN"
            primary: !root.adding
            onClicked: {
                if (root.adding) root.cancel()
                else {
                    root.notice = ""
                    root.adding = true
                    editor.forceActiveFocus()
                }
            }
        }
    }
    SettingsCard {
        visible: root.adding
        LabelText { text: "WireGuard configuration  ·  Keep private keys confidential" }
        Flow {
            width: parent.width
            spacing: 6
            Pill {
                text: "Paste from clipboard"
                onClicked: {
                    root.pasted = Quickshell.clipboardText
                    editor.text = root.pasted
                }
            }
            Pill { text: "Open .conf"; onClicked: root.send("file") }
        }
        ScrollView {
            width: parent.width
            height: 142
            clip: true
            background: Rectangle { radius: 8; color: "#32000000" }
            TextArea {
                id: editor
                color: Theme.textPrimary
                font.family: "monospace"
                font.pixelSize: 12
                padding: 10
                placeholderText: "[Interface]\n…\n[Peer]"
                placeholderTextColor: Theme.textSecondary
                textFormat: TextEdit.PlainText
                readOnly: root.busy
                onTextChanged: root.items = []
            }
        }
        Repeater {
            model: root.items
            delegate: Column {
                id: preview
                required property int index
                required property var modelData
                width: parent.width
                spacing: 8
                readonly property var match: root.rows.find(p => p.name === profileName.text.trim())
                Field {
                    id: profileName
                    visible: !preview.modelData.error
                    text: preview.modelData.name || ""
                    onTextEdited: {
                        root.items[preview.index].name = text
                        replace.checked = false
                        root.items[preview.index].replaceId = ""
                    }
                }
                LabelText {
                    text: preview.modelData.error || preview.modelData.summary
                    color: preview.modelData.error ? "#ff827b" : Theme.textSecondary
                }
                CheckBox {
                    visible: !!preview.modelData.offer
                    text: "Route IPv6 to VPN to prevent bypass (::/0)"
                    palette.windowText: Theme.textPrimary
                    checked: !!preview.modelData.block
                    onToggled: root.items[preview.index].block = checked
                }
                CheckBox {
                    id: replace
                    visible: !!preview.match
                    text: "Replace existing profile after import"
                    palette.windowText: Theme.textPrimary
                    onToggled: root.items[preview.index].replaceId = checked ? preview.match.uuid : ""
                }
            }
        }
        Pill {
            primary: true
            text: root.items.length ? "Add valid profiles" : "Preview profiles"
            enabled: !root.busy && (root.items.length ? root.ready : !!editor.text.trim())
            onClicked: root.submit()
        }
    }

    SettingsCard {
        visible: !root.adding && root.rows.length > 0
        cardPadding: 0
        spacing: 0
        Repeater {
            model: root.rows.length
            delegate: Column {
                id: card
                required property int index
                readonly property var entry: root.rows[index] || {}
                readonly property bool open: root.expanded === entry.uuid
                width: parent.width
                Rule { visible: card.index > 0; x: 58; width: parent.width - x }
                Rectangle {
                    width: parent.width
                    height: 62
                    topLeftRadius: card.index === 0 ? 12 : 0
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: card.index === root.rows.length - 1 && !card.open ? 12 : 0
                    bottomRightRadius: bottomLeftRadius
                    color: rowMouse.containsMouse ? Theme.tileBg : card.entry.device ? "#0e69eaca" : "transparent"
                    Behavior on color { ColorAnimation { duration: 130 } }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.expanded = card.open ? "" : card.entry.uuid
                            root.deleting = ""
                            rename.text = card.entry.name
                        }
                    }
                    Item {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36; height: 36
                        Rectangle {
                            anchors.fill: parent
                            radius: 18
                            color: card.entry.device ? "#2273edc3" : Theme.badgeBg
                            StatusIcons {
                                anchors.centerIn: parent
                                width: 22
                                height: 22
                                kind: card.entry.device ? "vpnConnected" : "vpnWorld"
                                strokeColor: card.entry.device ? root.mint : Theme.textSecondary
                            }
                        }
                    }
                    Column {
                        x: 58
                        width: parent.width - x - actions.width - 26
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        LabelText {
                            text: card.entry.name || ""
                            color: Theme.textPrimary
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }
                        LabelText {
                            text: "WireGuard" + (card.entry.auto ? "  ·  Auto-connect" : "")
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }
                    }
                    Row {
                        id: actions
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 15
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: card.entry.uuid === root.current
                            spacing: 6
                            Rectangle {
                                width: 7; height: 7; radius: 4
                                color: root.mint
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            LabelText { width: implicitWidth; text: "Active"; color: root.mint }
                        }
                        Pill {
                            visible: card.entry.uuid !== root.current
                            text: card.entry.device ? "Disconnect" : "Connect"
                            onClicked: root.send(card.entry.device ? "down" : "up", {uuid: card.entry.uuid})
                        }
                        Glyph {
                            width: 14
                            kind: "chevron"
                            rotation: card.open ? -90 : -180
                            Behavior on rotation { NumberAnimation { duration: 140 } }
                        }
                    }
                }
                Column {
                    x: 16
                    width: parent.width - 32
                    visible: card.open
                    spacing: 12
                    Rule {}
                    LabelText { text: card.entry.details || "" }
                    LabelText {
                        visible: card.entry.uuid === root.current
                        text: "Observed on this page for " + Math.floor(root.elapsed / 60) + "m " + root.elapsed % 60 + "s"
                    }
                    Row {
                        spacing: 10
                        SettingsToggle {
                            checked: !!card.entry.auto
                            busy: root.busy
                            onToggled: value => root.send("auto", {uuid: card.entry.uuid, value: value})
                        }
                        LabelText { width: implicitWidth; text: "Auto-connect only this VPN"; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        width: parent.width
                        spacing: 8
                        Field {
                            id: rename
                            width: parent.width - save.width - remove.width - 16
                            placeholderText: "Profile name"
                        }
                        Pill {
                            id: save
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Rename"
                            onClicked: root.send("rename", {uuid: card.entry.uuid, items: [{name: rename.text}]})
                        }
                        Pill {
                            id: remove
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.deleting === card.entry.uuid ? "Cancel" : "Delete"
                            danger: true
                            onClicked: root.deleting = root.deleting === card.entry.uuid ? "" : card.entry.uuid
                        }
                    }
                    Pill {
                        visible: root.deleting === card.entry.uuid
                        text: card.entry.device ? "Confirm disconnect and delete" : "Confirm deletion"
                        danger: true
                        onClicked: root.send("delete", {uuid: card.entry.uuid})
                    }
                    Item { width: 1; height: 3 }
                }
            }
        }
    }
}
