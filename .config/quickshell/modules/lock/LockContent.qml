import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import ".."
import "../topbar"

// Shared macOS Tahoe lock screen layout: frosted Liquid Glass hero clock at top,
// minimal Tahoe glass battery pill top-right, avatar + frosted password pill + quick
// sleep/restart/shutdown icons at bottom.
FocusScope {
    id: root

    required property LockAuth auth
    property Item backdropItem: null
    property bool unlocking: false
    signal suspendRequested()
    signal rebootRequested()
    signal shutdownRequested()

    readonly property bool hasAuth: root.auth !== null
    readonly property string rawUser: Quickshell.env("USER") || "user"
    readonly property string displayName: rawUser.length > 0
        ? (rawUser.charAt(0).toUpperCase() + rawUser.slice(1))
        : "User"
    readonly property string initialLetter: displayName.charAt(0).toUpperCase()

    // Pick the best verified installed display font so Qt never silently falls back to DejaVu Sans.
    readonly property string clockFont: {
        const installed = Qt.fontFamilies();
        const prefs = [
            "SF Pro Rounded",
            "SF Pro Display",
            "Inter Display",
            "Inter",
            "Plus Jakarta Sans",
            "Manrope",
            "Rubik",
            "Cantarell"
        ];
        for (let i = 0; i < prefs.length; i++) {
            if (installed.indexOf(prefs[i]) >= 0)
                return prefs[i];
        }
        return Theme.fontDisplay;
    }

    property string hoursText: "--"
    property string minutesText: "--"
    property string dateText: ""
    property int batteryPct: -1
    property string batteryStatus: ""
    property string facePath: ""

    readonly property real layoutScale: Math.max(0.75, Math.min(1.15, height / 1080))
    readonly property bool hasAuthError: root.hasAuth && root.auth.state !== LockAuth.State.None

    focus: true

    function tickClock() {
        const now = new Date();
        root.hoursText = Qt.formatDateTime(now, "HH");
        root.minutesText = Qt.formatDateTime(now, "mm");
        root.dateText = Qt.formatDateTime(now, "dddd, MMMM d");
    }

    function statusText() {
        if (!root.hasAuth)
            return "";
        if (root.auth.busy)
            return "Unlocking…";
        if (root.auth.lockMessage !== "")
            return root.auth.lockMessage;
        if (root.auth.state === LockAuth.State.Failed)
            return "Incorrect password";
        if (root.auth.state === LockAuth.State.Error)
            return "Authentication error";
        if (root.auth.state === LockAuth.State.MaxTries)
            return "Too many attempts";
        return "";
    }

    function forceInputFocus() {
        if (!root.unlocking && passInput.enabled)
            passInput.forceActiveFocus();
    }

    function shake() {
        shakeAnim.restart();
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: root.tickClock()
    }

    Process {
        id: batProbe
        command: ["sh", "-c", "cap=$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1); st=$(cat /sys/class/power_supply/BAT*/status 2>/dev/null | head -n1); [ -n \"$cap\" ] && printf '%s|%s' \"$cap\" \"$st\" || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim();
                if (!s) {
                    root.batteryPct = -1;
                    return;
                }
                const parts = s.split("|");
                const n = parseInt(parts[0], 10);
                root.batteryPct = isNaN(n) ? -1 : n;
                root.batteryStatus = parts[1] || "";
            }
        }
        Component.onCompleted: running = true
    }

    Process {
        id: faceProbe
        command: ["sh", "-c", "[ -f \"$HOME/.face\" ] && printf '%s' \"$HOME/.face\" || true"]
        stdout: StdioCollector {
            onStreamFinished: root.facePath = text.trim()
        }
        Component.onCompleted: running = true
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: batProbe.running = true
    }

    Component.onCompleted: {
        root.tickClock();
        passInput.forceActiveFocus();
    }

    Connections {
        target: root.auth
        function onFlashMsg() {
            root.shake();
            root.forceInputFocus();
        }
    }

    // Top-right Tahoe glass battery pill
    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 22
        anchors.rightMargin: 26
        implicitWidth: statusRow.implicitWidth + 20
        implicitHeight: 28
        radius: 14
        color: Qt.rgba(22/255, 24/255, 30/255, 0.34)
        visible: root.batteryPct >= 0

        GlassRim {
            anchors.fill: parent
            radius: 14
        }

        Row {
            id: statusRow
            anchors.centerIn: parent
            spacing: 7

            // Minimal battery pill glyph
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 11

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 19
                    height: 11
                    radius: 3
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.80)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(2, Math.round(15 * Math.max(0, Math.min(100, root.batteryPct)) / 100))
                        height: 7
                        radius: 1.5
                        color: root.batteryStatus === "Charging"
                            ? "#30D158"
                            : (root.batteryPct <= 15 ? "#FF453A" : "#FFFFFF")
                    }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2
                    height: 5
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.65)
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.batteryPct + "%"
                textFormat: Text.PlainText
                color: Qt.rgba(1, 1, 1, 0.92)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                renderType: Text.QtRendering
            }
        }
    }

    // Top-center macOS Tahoe Liquid Glass hero clock
    Column {
        id: clockCol
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(parent.height * 0.08)
        spacing: 4

        Text {
            id: dateLabel
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateText
            textFormat: Text.PlainText
            color: Qt.rgba(1, 1, 1, 0.95)
            opacity: 0.92
            font.family: Theme.fontDisplay
            font.pixelSize: Math.round(22 * root.layoutScale)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.2
            renderType: Text.QtRendering

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.34)
                shadowBlur: 0.55
                shadowVerticalOffset: 2
            }
        }

        Item {
            id: clockContainer
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property int digitSize: Math.round(142 * Math.max(0.70, Math.min(1.12, root.height / 1080)))
            readonly property real trackSpacing: -4 * root.layoutScale
            implicitWidth: clockRow.implicitWidth
            implicitHeight: clockRow.implicitHeight
            width: implicitWidth
            height: implicitHeight

            // Opaque white glyph mask used to carve blurred wallpaper refraction into the clock digits.
            Item {
                id: clockMaskItem
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                layer.textureSize: Qt.size(
                    Math.max(1, Math.ceil(width * (Screen.devicePixelRatio || 1))),
                    Math.max(1, Math.ceil(height * (Screen.devicePixelRatio || 1)))
                )

                Row {
                    anchors.centerIn: parent
                    spacing: 0

                    Text {
                        text: root.hoursText
                        textFormat: Text.PlainText
                        color: "#FFFFFF"
                        font.family: root.clockFont
                        font.pixelSize: clockContainer.digitSize
                        font.weight: Font.Bold
                        font.letterSpacing: clockContainer.trackSpacing
                        font.features: ({ "tnum": 1 })
                        renderType: Text.CurveRendering
                    }

                    Text {
                        text: ":"
                        textFormat: Text.PlainText
                        color: "#FFFFFF"
                        font.family: root.clockFont
                        font.pixelSize: clockContainer.digitSize
                        font.weight: Font.Bold
                        font.letterSpacing: clockContainer.trackSpacing
                        font.features: ({ "tnum": 1 })
                        renderType: Text.CurveRendering
                        transform: Translate { y: -Math.round(clockContainer.digitSize * 0.08) }
                    }

                    Text {
                        text: root.minutesText
                        textFormat: Text.PlainText
                        color: "#FFFFFF"
                        font.family: root.clockFont
                        font.pixelSize: clockContainer.digitSize
                        font.weight: Font.Bold
                        font.letterSpacing: clockContainer.trackSpacing
                        font.features: ({ "tnum": 1 })
                        renderType: Text.CurveRendering
                    }
                }
            }

            // Bounded backdrop crop behind clockRow for Liquid Glass digit refraction.
            ShaderEffectSource {
                id: clockBackdropSrc
                anchors.fill: parent
                visible: false
                live: true
                sourceItem: root.backdropItem
                sourceRect: Qt.rect(
                    Math.max(0, (root.width - clockContainer.width) / 2),
                    Math.max(0, clockCol.y + clockContainer.y),
                    Math.max(1, clockContainer.width),
                    Math.max(1, clockContainer.height)
                )
            }

            MultiEffect {
                anchors.fill: parent
                visible: root.backdropItem !== null && clockContainer.width > 0 && clockContainer.height > 0
                source: clockBackdropSrc
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 0.45
                blurMax: 32
                brightness: 0.22
                saturation: 0.25
                maskEnabled: true
                maskSource: clockMaskItem
                maskThresholdMin: 0.35
                maskSpreadAtMin: 0.65
            }

            // Luminous specular overlay + soft elevation shadow.
            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: 0

                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.28)
                    shadowBlur: 0.70
                    shadowVerticalOffset: 4
                }

                Text {
                    text: root.hoursText
                    textFormat: Text.PlainText
                    color: root.backdropItem !== null ? Qt.rgba(1, 1, 1, 0.68) : Qt.rgba(1, 1, 1, 0.84)
                    font.family: root.clockFont
                    font.pixelSize: clockContainer.digitSize
                    font.weight: Font.Bold
                    font.letterSpacing: clockContainer.trackSpacing
                    font.features: ({ "tnum": 1 })
                    renderType: Text.CurveRendering
                }

                Text {
                    text: ":"
                    textFormat: Text.PlainText
                    color: root.backdropItem !== null ? Qt.rgba(1, 1, 1, 0.68) : Qt.rgba(1, 1, 1, 0.84)
                    font.family: root.clockFont
                    font.pixelSize: clockContainer.digitSize
                    font.weight: Font.Bold
                    font.letterSpacing: clockContainer.trackSpacing
                    font.features: ({ "tnum": 1 })
                    renderType: Text.CurveRendering
                    transform: Translate { y: -Math.round(clockContainer.digitSize * 0.08) }
                }

                Text {
                    text: root.minutesText
                    textFormat: Text.PlainText
                    color: root.backdropItem !== null ? Qt.rgba(1, 1, 1, 0.68) : Qt.rgba(1, 1, 1, 0.84)
                    font.family: root.clockFont
                    font.pixelSize: clockContainer.digitSize
                    font.weight: Font.Bold
                    font.letterSpacing: clockContainer.trackSpacing
                    font.features: ({ "tnum": 1 })
                    renderType: Text.CurveRendering
                }
            }
        }
    }

    // Bottom-center macOS Tahoe Login Stack
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(46 * root.layoutScale)
        spacing: Math.round(11 * root.layoutScale)

        // Circular user avatar (uses ~/.face if present, else frosted monogram) with GlassRim
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(68 * root.layoutScale)
            height: width

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.rgba(22/255, 24/255, 30/255, 0.28)

                Text {
                    anchors.centerIn: parent
                    text: root.initialLetter
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(28 * root.layoutScale)
                    font.weight: Font.DemiBold
                    visible: faceImg.status !== Image.Ready
                    renderType: Text.QtRendering
                }
            }

            Item {
                id: faceMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.samples: 4
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#FFFFFF"
                }
            }

            Image {
                id: faceImg
                anchors.fill: parent
                source: root.facePath !== "" ? ("file://" + root.facePath) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                visible: root.facePath !== "" && status === Image.Ready
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: faceMask
                }
            }

            GlassRim {
                anchors.fill: parent
                radius: width / 2
                z: 5
            }
        }

        // User display name
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.displayName
            textFormat: Text.PlainText
            color: Qt.rgba(1, 1, 1, 0.94)
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(16 * root.layoutScale)
            font.weight: Font.DemiBold
            renderType: Text.QtRendering

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.42)
                shadowBlur: 0.4
                shadowVerticalOffset: 1
            }
        }

        // Frosted expanding password pill with GlassRim + shake-on-failure
        Rectangle {
            id: passPill
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round((passInput.text.length > 0 ? 252 : 224) * Math.max(0.92, root.layoutScale))
            height: 38
            radius: 19
            color: Qt.rgba(22/255, 24/255, 30/255, 0.46)

            Behavior on width {
                NumberAnimation {
                    duration: 260
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.spatialCurve
                }
            }

            GlassRim {
                anchors.fill: parent
                radius: 19
                topColor: root.hasAuthError ? Qt.rgba(1.0, 0.27, 0.23, 0.85) : Theme.glassRimTop
                bottomColor: root.hasAuthError ? Qt.rgba(1.0, 0.27, 0.23, 0.45) : Theme.glassRimBottom
                z: 10
            }

            transform: Translate { id: shakeOffset; x: 0 }

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shakeOffset; property: "x"; to: -10; duration: 48; easing.type: Easing.OutQuad }
                NumberAnimation { target: shakeOffset; property: "x"; to:  10; duration: 64; easing.type: Easing.InOutQuad }
                NumberAnimation { target: shakeOffset; property: "x"; to:  -7; duration: 58; easing.type: Easing.InOutQuad }
                NumberAnimation { target: shakeOffset; property: "x"; to:   7; duration: 52; easing.type: Easing.InOutQuad }
                NumberAnimation { target: shakeOffset; property: "x"; to:   0; duration: 48; easing.type: Easing.OutQuad }
            }

            TextInput {
                id: passInput
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 38
                verticalAlignment: TextInput.AlignVCenter
                focus: true
                clip: true
                enabled: root.hasAuth && !root.auth.busy && root.auth.state !== LockAuth.State.MaxTries && !root.unlocking
                echoMode: TextInput.Password
                passwordCharacter: "•"
                cursorVisible: text.length > 0
                color: "#FFFFFF"
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentInk
                font.family: Theme.fontFamily
                font.pixelSize: 14
                font.letterSpacing: 2
                font.features: ({ "liga": 0, "calt": 0, "clig": 0 })
                text: root.hasAuth ? root.auth.buffer : ""

                onTextChanged: {
                    if (root.hasAuth && root.auth.buffer !== text)
                        root.auth.buffer = text;
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        if (root.hasAuth)
                            root.auth.buffer = "";
                        passInput.text = "";
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (root.hasAuth)
                            root.auth.submit();
                        event.accepted = true;
                    }
                }

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: "Enter Password"
                    textFormat: Text.PlainText
                    color: Qt.rgba(1, 1, 1, 0.56)
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    font.letterSpacing: 0
                    visible: passInput.text.length === 0
                    renderType: Text.QtRendering
                }
            }

            // Right circular submit arrow button: fades & scales in only when text is entered
            Rectangle {
                id: submitBtn
                readonly property bool hasText: passInput.text.length > 0 || (root.hasAuth && root.auth.busy)
                anchors.right: parent.right
                anchors.rightMargin: 5
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: 14
                color: submitMa.containsMouse ? Theme.accentHover : Theme.accent
                opacity: hasText ? 1.0 : 0.0
                scale: hasText ? 1.0 : 0.70
                visible: opacity > 0.01

                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.fadeDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.effectsCurve
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.fadeDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.effectsCurve
                    }
                }

                StatusIcons {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    kind: "arrowRight"
                    strokeColor: Theme.accentInk
                }

                MouseArea {
                    id: submitMa
                    anchors.fill: parent
                    enabled: submitBtn.hasText
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.hasAuth)
                            root.auth.submit();
                        root.forceInputFocus();
                    }
                }
            }
        }

        // Fixed-height feedback line so the login stack never jumps
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 18
            verticalAlignment: Text.AlignVCenter
            text: root.statusText()
            textFormat: Text.PlainText
            color: (root.hasAuth && root.auth.busy)
                ? Qt.rgba(1, 1, 1, 0.85)
                : "#FF6961"
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }

        // Minimal macOS Tahoe Lock Screen power buttons (Sleep / Restart / Shut Down)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 6
            spacing: 26

            Repeater {
                model: [
                    { kind: "suspend",  label: "Sleep" },
                    { kind: "reboot",   label: "Restart" },
                    { kind: "shutdown", label: "Shut Down" }
                ]

                delegate: Column {
                    id: pBtn
                    required property var modelData
                    spacing: 6

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 36
                        height: 36
                        radius: 18
                        color: pMa.containsMouse
                            ? Qt.rgba(1, 1, 1, 0.22)
                            : Qt.rgba(22/255, 24/255, 30/255, 0.34)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        GlassRim {
                            anchors.fill: parent
                            radius: 18
                        }

                        PowerIcon {
                            anchors.centerIn: parent
                            kind: pBtn.modelData.kind
                            strokeColor: "#F5F5F7"
                        }

                        MouseArea {
                            id: pMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (pBtn.modelData.kind === "suspend")
                                    root.suspendRequested();
                                else if (pBtn.modelData.kind === "reboot")
                                    root.rebootRequested();
                                else
                                    root.shutdownRequested();
                            }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: pBtn.modelData.label
                        textFormat: Text.PlainText
                        color: Qt.rgba(1, 1, 1, pMa.containsMouse ? 0.96 : 0.78)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        renderType: Text.QtRendering

                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Qt.rgba(0, 0, 0, 0.55)
                            shadowBlur: 0.45
                            shadowVerticalOffset: 1
                        }
                    }
                }
            }
        }
    }
}
