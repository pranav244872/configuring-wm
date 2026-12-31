import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland
import Quickshell.Widgets
import ".."
import "../topbar"
import "../notifications"

// Single continuous morphing OLED-black Dynamic Island owning all 4 states:
// idle (compact workspace pill) -> peek (hovered with bell/DND) -> toast -> expanded (Notification Center).
Scope {
    id: root

    readonly property bool hasPopup: NotificationService.popups.count > 0
    readonly property bool centerOpen: NotificationService.centerOpen
    readonly property int totalNotifs: NotificationService.popups.count + NotificationService.history.length
    readonly property bool fullscreenOn: {
        const ws = Hyprland.focusedWorkspace;
        if (!ws || !ws.hasFullscreen)
            return false;
        return ws.toplevels.values.some(t => t.lastIpcObject && t.lastIpcObject.fullscreen > 1);
    }

    onFullscreenOnChanged: {
        if (fullscreenOn && centerOpen)
            NotificationService.closeCenter();
    }

    Connections {
        target: Hyprland.focusedWorkspace ?? null
        function onHasFullscreenChanged() {
            Hyprland.refreshToplevels();
        }
    }

    // Active top popup snapshot (plain data from ListModel, safe across updates).
    readonly property var topPopup: {
        if (NotificationService.popups.count <= 0)
            return null;
        return NotificationService.copyRow(NotificationService.popups.get(0));
    }

    // Keep last popup snapshot alive briefly during toast fade-out so content never blanks mid-transition.
    property var cachedPopup: null
    onTopPopupChanged: {
        if (topPopup !== null)
            cachedPopup = topPopup;
    }

    // Keep relative timestamps synchronized immediately on minute rollovers and wakeups.
    property double nowMs: ClockService.nowMs
    Timer {
        interval: 30000
        repeat: true
        running: root.centerOpen
        triggeredOnStart: true
        onTriggered: root.nowMs = Date.now()
    }
    Connections {
        target: ClockService
        function onDateChanged() {
            root.nowMs = ClockService.nowMs;
        }
    }

    function formatRel(ts) {
        if (!ts)
            return "now";
        const diff = Math.max(0, Math.round((root.nowMs - ts) / 1000));
        if (diff < 60) return "now";
        if (diff < 3600) return Math.floor(diff / 60) + "m";
        return Qt.formatDateTime(new Date(ts), "HH:mm");
    }

    IpcHandler {
        target: "notifications"
        function toggleCenter(): void { NotificationService.toggleCenter(); }
        function openCenter(): void { NotificationService.openCenter(); }
        function closeCenter(): void { NotificationService.closeCenter(); }
        function toggleDnd(): void { NotificationService.toggleDnd(); }
        function setDnd(v: bool): void { NotificationService.setDnd(v); }
        function dndState(): bool { return NotificationService.doNotDisturb; }
        function dismissAll(): void { NotificationService.dismissAll(); }
        function clearHistory(): void { NotificationService.clearHistory(); }
        function count(): int { return NotificationService.popups.count; }
        function historyCount(): int { return NotificationService.history.length; }
    }

    IpcHandler {
        target: "island"
        function toggle(): void { NotificationService.toggleCenter(); }
        function open(): void { NotificationService.openCenter(); }
        function close(): void { NotificationService.closeCenter(); }
    }

    PanelWindow {
        id: win

        screen: {
            const focused = Hyprland.focusedMonitor;
            if (focused) {
                const match = Quickshell.screens.find(s => s.name === focused.name);
                if (match) return match;
            }
            return Quickshell.screens[0];
        }

        // Fixed always-mapped Wayland buffer so morphing never flickers or resizes the surface.
        visible: true
        color: "transparent"
        exclusiveZone: -1
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:island"
        WlrLayershell.keyboardFocus: root.centerOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        implicitWidth: 440
        implicitHeight: 520
        anchors { top: true }
        margins { top: 2 }
        mask: Region { item: islandCard }

        // Logical target state and slightly delayed geometric collapse state so outgoing
        // toast/center text fades out cleanly BEFORE the OLED pill shrinks back down.
        readonly property string desiredMode: root.centerOpen
            ? "expanded"
            : (root.hasPopup ? "toast" : (cardHover.hovered ? "peek" : "idle"))
        property string shellMode: "idle"

        onDesiredModeChanged: {
            const wasBig = (shellMode === "toast" || shellMode === "expanded");
            const nowBig = (desiredMode === "toast" || desiredMode === "expanded");
            if (wasBig && !nowBig) {
                shrinkDelayTimer.restart();
            } else {
                shrinkDelayTimer.stop();
                shellMode = desiredMode;
            }
            if (desiredMode === "toast")
                root.nowMs = Date.now();
        }

        Timer {
            id: shrinkDelayTimer
            interval: 85
            repeat: false
            onTriggered: win.shellMode = win.desiredMode
        }

        // Arm HyprlandFocusGrab only after Wayland commits Exclusive focus when
        // transitioning from an already-mapped surface (keyboardFocus None -> Exclusive).
        property bool grabArmed: false
        Timer {
            id: grabArmTimer
            interval: 160
            repeat: false
            onTriggered: if (root.centerOpen) win.grabArmed = true
        }
        Connections {
            target: root
            function onCenterOpenChanged() {
                grabArmTimer.stop();
                win.grabArmed = false;
                if (root.centerOpen)
                    grabArmTimer.start();
            }
        }

        HyprlandFocusGrab {
            windows: [win]
            active: root.centerOpen && win.grabArmed
            onCleared: NotificationService.closeCenter()
        }

        // Silent expiry countdown for the visible top popup toast (paused on hover or while center is open).
        property int activeDuration: 0
        property real remainingMs: 0
        property int activeNotifKey: -999999
        property int activeTimestamp: 0

        function syncToastTimer() {
            const p = root.topPopup;
            if (!p) {
                activeDuration = 0;
                remainingMs = 0;
                activeNotifKey = -999999;
                toastTick.stop();
                return;
            }
            if (p.notifId === activeNotifKey && p.timestamp === activeTimestamp)
                return;
            activeNotifKey = p.notifId;
            activeTimestamp = p.timestamp;
            activeDuration = NotificationService.durationFor(p.urgency, p.expireTimeout);
            remainingMs = activeDuration;
            if (activeDuration > 0)
                toastTick.restart();
            else
                toastTick.stop();
        }

        Connections {
            target: NotificationService.popups
            function onCountChanged() { Qt.callLater(win.syncToastTimer); }
            function onDataChanged() { Qt.callLater(win.syncToastTimer); }
        }

        Timer {
            id: toastTick
            interval: 100
            repeat: true
            onTriggered: {
                if (win.activeDuration <= 0 || root.centerOpen || cardHover.hovered)
                    return;
                win.remainingMs -= interval;
                if (win.remainingMs <= 0) {
                    toastTick.stop();
                    NotificationService.expirePopup(0);
                }
            }
        }

        // Single continuous OLED-black Dynamic Island surface.
        Rectangle {
            id: islandCard
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter

            readonly property bool topCritical: win.desiredMode === "toast"
                && root.topPopup !== null
                && root.topPopup.urgency === NotificationUrgency.Critical
            readonly property bool hasCompactBadge: NotificationService.doNotDisturb || root.totalNotifs > 0
            readonly property int idleContentWidth: workspacesItem.implicitWidth + (hasCompactBadge ? 24 : 0)
            readonly property int idleWidth: idleContentWidth + 8
            readonly property int peekWidth: workspacesItem.implicitWidth + 32
            readonly property int targetWidth: {
                if (win.shellMode === "expanded") return 404;
                if (win.shellMode === "toast") return 376;
                if (win.shellMode === "peek") return peekWidth;
                return idleWidth;
            }
            readonly property int targetHeight: {
                if (win.shellMode === "expanded") return Math.min(460, Math.max(140, centerCol.implicitHeight + 24));
                if (win.shellMode === "toast") return Math.min(118, Math.max(72, toastCol.implicitHeight + 24));
                return 28;
            }
            readonly property int targetRadius: {
                if (win.shellMode === "expanded") return 26;
                if (win.shellMode === "toast") return 24;
                return 14;
            }
            readonly property int morphDuration: (win.shellMode === "peek" && win.desiredMode === "peek") ? 320 : Theme.spatialDuration

            width: targetWidth
            height: targetHeight
            radius: targetRadius
            color: "#050507"
            clip: true
            focus: root.centerOpen

            GlassRim {
                anchors.fill: parent
                radius: islandCard.radius
                topColor: islandCard.topCritical
                    ? Qt.rgba(1.0, 0.27, 0.23, 0.78)
                    : (win.shellMode === "expanded" ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.16))
                bottomColor: islandCard.topCritical
                    ? Qt.rgba(1.0, 0.27, 0.23, 0.42)
                    : (win.shellMode === "expanded" ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04))
                z: 10
            }

            Behavior on width {
                NumberAnimation {
                    duration: islandCard.morphDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.spatialCurve
                }
            }
            Behavior on height {
                NumberAnimation {
                    duration: islandCard.morphDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.spatialCurve
                }
            }
            Behavior on radius {
                NumberAnimation {
                    duration: islandCard.morphDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.spatialCurve
                }
            }

            Keys.onEscapePressed: NotificationService.closeCenter()
            HoverHandler { id: cardHover }

            // ------------------------------------------------ Idle / Peek Pill Mode
            Item {
                id: pillView
                anchors.fill: parent
                readonly property bool showSelf: win.desiredMode === "idle" || win.desiredMode === "peek"
                opacity: showSelf ? 1 : 0
                visible: opacity > 0.01

                Behavior on opacity {
                    NumberAnimation {
                        duration: pillView.showSelf ? 160 : 90
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.effectsCurve
                    }
                }

                // Clicking pill background outside workspace buttons toggles Notification Center.
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.toggleCenter()
                }

                Row {
                    id: pillRow
                    anchors.centerIn: parent
                    spacing: 4

                    Workspaces {
                        id: workspacesItem
                        anchors.verticalCenter: parent.verticalCenter
                        screen: win.screen
                        forceDarkPill: true
                    }

                    // Compact 20x20 (r=10) concentric status pill when idle; hidden in peek (bell replaces it).
                    Rectangle {
                        id: compactBadge
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property bool hasState: NotificationService.doNotDisturb || root.totalNotifs > 0
                        visible: hasState && win.desiredMode === "idle"
                        width: 20
                        height: 20
                        radius: 10
                        color: NotificationService.doNotDisturb
                            ? Qt.rgba(94/255, 92/255, 230/255, 0.28)
                            : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                        Rectangle {
                            visible: !NotificationService.doNotDisturb && root.totalNotifs > 0
                            anchors.centerIn: parent
                            width: 6
                            height: 6
                            radius: 3
                            color: Theme.accent
                        }

                        StatusIcons {
                            visible: NotificationService.doNotDisturb
                            anchors.centerIn: parent
                            width: 11
                            height: 11
                            kind: "moon"
                            strokeColor: "#C7C5FF"
                        }
                    }

                    // Notification Center bell button (20x20, r=10) revealed concentrically in peek state.
                    Item {
                        id: bellWrap
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property bool expandedBell: win.desiredMode === "peek"
                        width: expandedBell ? 20 : 0
                        height: 20
                        opacity: expandedBell ? 1 : 0
                        visible: width > 0.5 || expandedBell
                        clip: false

                        Behavior on width {
                            NumberAnimation {
                                duration: 280
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.spatialCurve
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: 150
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.effectsCurve
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            clip: true
                            color: bellMa.containsMouse
                                ? Qt.rgba(1, 1, 1, 0.22)
                                : (NotificationService.doNotDisturb ? Qt.rgba(94/255, 92/255, 230/255, 0.34) : Qt.rgba(1, 1, 1, 0.11))
                            Behavior on color { ColorAnimation { duration: 120 } }

                            StatusIcons {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                kind: NotificationService.doNotDisturb ? "moon" : "bell"
                                strokeColor: NotificationService.doNotDisturb ? "#C7C5FF" : "#FAFAFA"
                            }
                        }

                        // Compact unread dot when notifications exist and DND is off.
                        Rectangle {
                            visible: root.totalNotifs > 0 && !NotificationService.doNotDisturb
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 0
                            anchors.rightMargin: 0
                            width: 6
                            height: 6
                            radius: 3
                            color: Theme.accent
                        }

                        MouseArea {
                            id: bellMa
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NotificationService.toggleCenter()
                        }
                    }
                }
            }

            // ------------------------------------------------ Toast Mode (staged reveal: 90ms delay in, instant fade out)
            Item {
                id: toastView
                anchors.fill: parent
                readonly property bool showSelf: win.desiredMode === "toast" && root.cachedPopup !== null
                readonly property var popupData: root.topPopup !== null ? root.topPopup : root.cachedPopup
                opacity: 0
                visible: opacity > 0.01

                onShowSelfChanged: {
                    if (showSelf) {
                        toastFadeOut.stop();
                        toastFadeIn.restart();
                    } else {
                        toastFadeIn.stop();
                        toastFadeOut.restart();
                    }
                }

                SequentialAnimation {
                    id: toastFadeIn
                    PauseAnimation { duration: 90 }
                    NumberAnimation {
                        target: toastView; property: "opacity"; to: 1; duration: Theme.fadeDuration
                        easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
                    }
                }
                NumberAnimation {
                    id: toastFadeOut
                    target: toastView; property: "opacity"; to: 0; duration: 80
                    easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
                }

                // Card click invokes default action (declared BEFORE close button).
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.invokeDefault(0)
                }

                Row {
                    id: toastCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    // Icon circle or smoothly clipped 10px rounded thumbnail
                    Item {
                        width: 40
                        height: 40
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: islandCard.topCritical
                                ? Qt.rgba(1.0, 0.27, 0.23, 0.22)
                                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                            border.width: 1
                            border.color: islandCard.topCritical
                                ? Qt.rgba(1.0, 0.27, 0.23, 0.40)
                                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.32)
                        }

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 10
                            color: "transparent"
                            visible: toastImg.status === Image.Ready

                            Image {
                                id: toastImg
                                anchors.fill: parent
                                source: (toastView.popupData && toastView.popupData.image) ? toastView.popupData.image : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            visible: toastImg.status !== Image.Ready
                            kind: (toastView.popupData && toastView.popupData.app === "Battery") ? "batteryLow" : "bell"
                            strokeColor: islandCard.topCritical ? "#FF6961" : Theme.accent
                        }
                    }

                    Column {
                        width: parent.width - 40 - 12 - (toastCloseBtn.visible ? 34 : 0)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Row {
                            width: parent.width
                            spacing: 6

                            Text {
                                text: (toastView.popupData && toastView.popupData.app) ? toastView.popupData.app : "Notification"
                                textFormat: Text.PlainText
                                color: islandCard.topCritical ? "#FF6961" : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                renderType: Text.QtRendering
                            }

                            Text {
                                visible: NotificationService.popups.count > 1
                                text: "+" + (NotificationService.popups.count - 1)
                                textFormat: Text.PlainText
                                color: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }

                        Text {
                            width: parent.width
                            text: toastView.popupData ? toastView.popupData.summary : ""
                            textFormat: Text.PlainText
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            visible: text !== ""
                            renderType: Text.QtRendering
                        }

                        Text {
                            width: parent.width
                            text: toastView.popupData ? toastView.popupData.body : ""
                            textFormat: Text.PlainText
                            color: "#C4C4CC"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            visible: text !== ""
                            renderType: Text.QtRendering
                        }
                    }

                    // Hover-revealed macOS dismiss button
                    Rectangle {
                        id: toastCloseBtn
                        width: 24
                        height: 24
                        radius: 12
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: cardHover.hovered ? 1 : 0
                        visible: opacity > 0.01
                        color: toastCloseMa.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.10)
                        Behavior on opacity { NumberAnimation { duration: 120 } }

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 10
                            height: 10
                            kind: "close"
                            strokeColor: "#F5F5F7"
                        }

                        MouseArea {
                            id: toastCloseMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NotificationService.dismissPopup(0)
                        }
                    }
                }
            }

            // -------------------------------------- Expanded Notification Center Mode
            Column {
                id: centerCol
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 12
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10
                readonly property bool showSelf: win.desiredMode === "expanded"
                opacity: 0
                visible: opacity > 0.01

                onShowSelfChanged: {
                    if (showSelf) {
                        centerFadeOut.stop();
                        centerFadeIn.restart();
                    } else {
                        centerFadeIn.stop();
                        centerFadeOut.restart();
                    }
                }

                SequentialAnimation {
                    id: centerFadeIn
                    PauseAnimation { duration: 85 }
                    NumberAnimation {
                        target: centerCol; property: "opacity"; to: 1; duration: Theme.fadeDuration
                        easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
                    }
                }
                NumberAnimation {
                    id: centerFadeOut
                    target: centerCol; property: "opacity"; to: 0; duration: 80
                    easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
                }

                // Header
                Item {
                    width: parent.width
                    height: 30

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Notifications"
                            textFormat: Text.PlainText
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            renderType: Text.QtRendering
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.totalNotifs > 0
                            implicitWidth: cntText.implicitWidth + 10
                            height: 18
                            radius: 9
                            color: Qt.rgba(1, 1, 1, 0.14)

                            Text {
                                id: cntText
                                anchors.centerIn: parent
                                text: String(root.totalNotifs)
                                textFormat: Text.PlainText
                                color: "#E5E5EA"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        // DND pill (macOS Indigo #5E5CE6 when active)
                        Rectangle {
                            implicitWidth: dndRow.implicitWidth + 14
                            height: 24
                            radius: 12
                            color: NotificationService.doNotDisturb
                                ? Theme.indigo
                                : (dndMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: dndRow
                                anchors.centerIn: parent
                                spacing: 4
                                StatusIcons {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 11
                                    height: 11
                                    kind: NotificationService.doNotDisturb ? "moon" : "bell"
                                    strokeColor: NotificationService.doNotDisturb ? "#FFFFFF" : "#E5E5EA"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "DND"
                                    textFormat: Text.PlainText
                                    color: NotificationService.doNotDisturb ? "#FFFFFF" : "#E5E5EA"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    renderType: Text.QtRendering
                                }
                            }

                            MouseArea {
                                id: dndMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NotificationService.toggleDnd()
                            }
                        }

                        // Clear all
                        Rectangle {
                            visible: root.totalNotifs > 0
                            implicitWidth: clrText.implicitWidth + 14
                            height: 24
                            radius: 12
                            color: clrMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                id: clrText
                                anchors.centerIn: parent
                                text: "Clear"
                                textFormat: Text.PlainText
                                color: "#E5E5EA"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                renderType: Text.QtRendering
                            }

                            MouseArea {
                                id: clrMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    NotificationService.dismissAll();
                                    NotificationService.clearHistory();
                                }
                            }
                        }
                    }
                }

                // Empty state
                Column {
                    width: parent.width
                    topPadding: 18
                    bottomPadding: 22
                    spacing: 7
                    visible: root.totalNotifs === 0

                    StatusIcons {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 24
                        height: 24
                        kind: NotificationService.doNotDisturb ? "moon" : "bell"
                        strokeColor: NotificationService.doNotDisturb ? Theme.indigo : "#6E6E77"
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: NotificationService.doNotDisturb ? "Do Not Disturb is on" : "No Notifications"
                        textFormat: Text.PlainText
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        renderType: Text.QtRendering
                    }
                }

                // Scrollable notification list (live popups + history)
                Flickable {
                    id: listFlick
                    width: parent.width
                    height: Math.min(392, listCol.implicitHeight)
                    contentHeight: listCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    visible: root.totalNotifs > 0

                    Column {
                        id: listCol
                        width: listFlick.width
                        spacing: 6

                        Repeater {
                            model: NotificationService.popups
                            delegate: NotificationRow {
                                required property int index
                                required property int notifId
                                required property string app
                                required property string summary
                                required property string body
                                required property int urgency
                                required property double timestamp
                                width: listCol.width
                                isLive: true
                                rowIndex: index
                                rowId: notifId
                                rowApp: app
                                rowSummary: summary
                                rowBody: body
                                rowUrgency: urgency
                                rowTs: timestamp
                            }
                        }

                        Repeater {
                            model: NotificationService.history
                            delegate: NotificationRow {
                                required property var modelData
                                width: listCol.width
                                isLive: false
                                rowId: modelData.notifId ?? 0
                                rowApp: modelData.app ?? ""
                                rowSummary: modelData.summary ?? ""
                                rowBody: modelData.body ?? ""
                                rowUrgency: modelData.urgency ?? 1
                                rowTs: modelData.timestamp ?? 0
                            }
                        }
                    }
                }
            }
        }
    }

    component NotificationRow: Rectangle {
        id: rowItem
        property bool isLive: false
        property int rowIndex: -1
        property int rowId: 0
        property string rowApp: ""
        property string rowSummary: ""
        property string rowBody: ""
        property int rowUrgency: 1
        property double rowTs: 0

        readonly property bool isCrit: rowUrgency === NotificationUrgency.Critical

        height: Math.max(54, rCol.implicitHeight + 16)
        radius: 14
        color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06)
        border.width: 1
        border.color: isCrit ? Qt.rgba(1.0, 0.27, 0.23, 0.45) : Qt.rgba(1, 1, 1, 0.06)
        Behavior on color { ColorAnimation { duration: 110 } }

        HoverHandler { id: rowHover }

        Column {
            id: rCol
            anchors.left: parent.left
            anchors.right: rmBtn.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 2

            Row {
                width: parent.width
                spacing: 6

                Text {
                    text: rowItem.rowApp !== "" ? rowItem.rowApp : "Notification"
                    textFormat: Text.PlainText
                    color: rowItem.isCrit ? "#FF6961" : "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    renderType: Text.QtRendering
                }

                Text {
                    text: root.formatRel(rowItem.rowTs)
                    textFormat: Text.PlainText
                    color: "#6E6E77"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                    renderType: Text.QtRendering
                }
            }

            Text {
                width: parent.width
                text: rowItem.rowSummary
                textFormat: Text.PlainText
                color: "#F5F5F7"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                visible: text !== ""
                renderType: Text.QtRendering
            }

            Text {
                width: parent.width
                text: rowItem.rowBody
                textFormat: Text.PlainText
                color: "#B0B0B6"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: text !== ""
                renderType: Text.QtRendering
            }
        }

        Rectangle {
            id: rmBtn
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            opacity: rowHover.hovered ? 1 : 0
            visible: opacity > 0.01
            color: rmMa.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.09)
            Behavior on opacity { NumberAnimation { duration: 110 } }

            StatusIcons {
                anchors.centerIn: parent
                width: 9
                height: 9
                kind: "close"
                strokeColor: "#F5F5F7"
            }

            MouseArea {
                id: rmMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (rowItem.isLive)
                        NotificationService.dismissPopup(rowItem.rowIndex);
                    else
                        NotificationService.removeHistory(rowItem.rowId, rowItem.rowTs);
                }
            }
        }
    }
}
