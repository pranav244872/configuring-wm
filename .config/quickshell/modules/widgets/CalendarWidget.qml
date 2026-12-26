pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../topbar"

// macOS Tahoe glass Calendar widget that sits on the desktop above the wallpaper
// and behind normal windows while remaining interactive where the card is visible.
Scope {
    id: root

    readonly property var monthNames: [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]
    readonly property var weekdayLabels: ["S", "M", "T", "W", "T", "F", "S"]

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth()
    property var pendingPosition: null
    property bool dragged: false

    Component.onCompleted: {
        goToday();
        loadPositionProc.running = true;
    }

    readonly property bool isCurrentMonth: viewYear === clock.date.getFullYear()
        && viewMonth === clock.date.getMonth()
    readonly property int firstWeekday: new Date(viewYear, viewMonth, 1).getDay()
    readonly property int daysInMonth: new Date(viewYear, viewMonth + 1, 0).getDate()
    readonly property var cellModel: {
        const cells = [];
        for (let i = 0; i < 42; i++) {
            const day = i - firstWeekday + 1;
            cells.push(day >= 1 && day <= daysInMonth ? day : 0);
        }
        return cells;
    }

    function prevMonth() {
        if (viewMonth === 0) {
            viewMonth = 11;
            viewYear -= 1;
        } else {
            viewMonth -= 1;
        }
    }

    function nextMonth() {
        if (viewMonth === 11) {
            viewMonth = 0;
            viewYear += 1;
        } else {
            viewMonth += 1;
        }
    }

    function goToday() {
        const today = clock.date;
        viewYear = today.getFullYear();
        viewMonth = today.getMonth();
    }

    function clampPosition(px, py) {
        const maxX = Math.max(12, win.width - card.width - 12);
        const maxY = Math.max(44, win.height - card.height - 12);
        return {
            x: Math.max(12, Math.min(maxX, px)),
            y: Math.max(44, Math.min(maxY, py))
        };
    }

    function applyPendingPosition() {
        if (!pendingPosition || win.width <= 0 || win.height <= 0)
            return;
        const pos = clampPosition(pendingPosition.x, pendingPosition.y);
        pendingPosition = null;
        card.x = pos.x;
        card.y = pos.y;
    }

    function savePosition() {
        savePositionProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.cache/quickshell\" && printf %s \"$1\" > \"$HOME/.cache/quickshell/calendar-widget.json\"",
            "sh", JSON.stringify({ x: Math.round(card.x), y: Math.round(card.y) })
        ];
        savePositionProc.running = true;
    }

    function resetPosition() {
        const pos = clampPosition(win.width - card.width - 24, 52);
        card.x = pos.x;
        card.y = pos.y;
        savePosition();
    }


    Process {
        id: savePositionProc
    }

    Process {
        id: loadPositionProc
        command: ["sh", "-c", "cat \"$HOME/.cache/quickshell/calendar-widget.json\" 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            id: positionOut
            onStreamFinished: {
                try {
                    const data = JSON.parse(positionOut.text.trim() || "{}");
                    if (typeof data.x === "number" && typeof data.y === "number"
                        && !isNaN(data.x) && !isNaN(data.y)) {
                        root.pendingPosition = { x: data.x, y: data.y };
                        root.applyPendingPosition();
                    }
                } catch (e) {}
            }
        }
    }

    PanelWindow {
        id: win

        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:calendar-widget"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: -1

        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        onWidthChanged: root.applyPendingPosition()
        onHeightChanged: root.applyPendingPosition()

        // Fullscreen input catcher: widen the click mask while pressed/dragging so
        // fast pointer motion leaving the previous card rect never drops the drag.
        Item {
            id: grabAll
            anchors.fill: parent
        }

        mask: Region { item: (dragArea.drag.active || dragArea.pressed) ? grabAll : card }
        BackgroundEffect.blurRegion: Region { item: card; radius: 24 }

        Rectangle {
            id: card
            x: win.width - width - 24
            y: 52
            width: 276
            height: 286
            radius: 24
            color: Theme.panelBg
            clip: true
            scale: dragArea.drag.active ? 1.02 : 1.0

            Behavior on scale {
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }

            // Full-card drag surface underneath the header buttons and day grid.
            MouseArea {
                id: dragArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: (dragArea.drag.active || dragArea.pressed)
                    ? Qt.ClosedHandCursor
                    : Qt.OpenHandCursor
                drag.target: card
                drag.axis: Drag.XAndYAxis
                drag.threshold: 6
                drag.smoothed: true
                drag.filterChildren: true
                drag.minimumX: 12
                drag.maximumX: Math.max(12, win.width - card.width - 12)
                drag.minimumY: 44
                drag.maximumY: Math.max(44, win.height - card.height - 12)
                onPressed: root.dragged = false
                onPositionChanged: if (drag.active) root.dragged = true
                onReleased: {
                    if (root.dragged) {
                        root.dragged = false;
                        root.savePosition();
                    }
                }
                onCanceled: {
                    if (root.dragged) {
                        root.dragged = false;
                        root.savePosition();
                    }
                }
            }

            GlassRim {
                anchors.fill: parent
                radius: 24
                z: 10
            }

            // Header: month/year jump-to-today + compact Today pill + month chevrons.
            Item {
                id: header
                x: 16
                y: 14
                width: card.width - 32
                height: 30

                Item {
                    id: monthButton
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: monthRow.implicitWidth
                    height: 30

                    Row {
                        id: monthRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.monthNames[root.viewMonth]
                            textFormat: Text.PlainText
                            color: Theme.accent
                            Behavior on color { ColorAnimation { duration: 180 } }
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(root.viewYear)
                            textFormat: Text.PlainText
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }
                    }

                    MouseArea {
                        id: monthMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: root.isCurrentMonth ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: {
                            if (!root.isCurrentMonth)
                                root.goToday();
                        }
                        onDoubleClicked: root.resetPosition()
                    }
                }

                Rectangle {
                    id: todayPill
                    visible: !root.isCurrentMonth
                    anchors.right: prevButton.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: todayLabel.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: todayMouse.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Text {
                        id: todayLabel
                        anchors.centerIn: parent
                        text: "Today"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }

                    MouseArea {
                        id: todayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.goToday()
                    }
                }

                Rectangle {
                    id: prevButton
                    anchors.right: nextButton.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: 12
                    color: prevMouse.containsMouse ? Theme.hoverBg : "transparent"
                    Behavior on color { ColorAnimation { duration: 110 } }

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        kind: "chevron"
                        strokeColor: prevMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.prevMonth()
                    }
                }

                Rectangle {
                    id: nextButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: 12
                    color: nextMouse.containsMouse ? Theme.hoverBg : "transparent"
                    Behavior on color { ColorAnimation { duration: 110 } }

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        kind: "arrowRight"
                        strokeColor: nextMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextMonth()
                    }
                }
            }

            // Weekday labels aligned with the 7-column grid (238px / 7 = 34px per column).
            Item {
                id: weekdayRow
                x: 19
                y: 50
                width: 238
                height: 16

                Row {
                    anchors.fill: parent

                    Repeater {
                        model: root.weekdayLabels

                        delegate: Item {
                            id: weekdayCell
                            required property var modelData
                            width: 34
                            height: 16

                            Text {
                                anchors.centerIn: parent
                                text: weekdayCell.modelData
                                textFormat: Text.PlainText
                                color: Theme.textTertiary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }
                        }
                    }
                }
            }

            // 6 x 7 day grid. Each 28x28 highlight circle is centered on integer
            // coordinates inside its 34x28 cell so labels stay perfectly centered.
            Grid {
                id: dayGrid
                x: 19
                y: 73
                columns: 7
                rows: 6
                columnSpacing: 0
                rowSpacing: 5

                Repeater {
                    model: root.cellModel

                    delegate: Item {
                        id: dayCell
                        required property var modelData

                        readonly property int dayNumber: modelData
                        readonly property bool isToday: root.isCurrentMonth
                            && dayNumber === clock.date.getDate()

                        width: 34
                        height: 28

                        Rectangle {
                            id: dayCircle
                            x: 3
                            y: 0
                            width: 28
                            height: 28
                            radius: 14
                            color: dayCell.isToday
                                ? Theme.accent
                                : (dayHover.hovered ? Theme.hoverBg : "transparent")
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Text {
                                anchors.centerIn: parent
                                text: dayCell.dayNumber > 0 ? String(dayCell.dayNumber) : ""
                                textFormat: Text.PlainText
                                color: dayCell.isToday ? Theme.accentInk : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: dayCell.isToday ? Font.Bold : Font.Medium
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }

                        HoverHandler {
                            id: dayHover
                            enabled: dayCell.dayNumber > 0
                        }
                    }
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                property real accum: 0

                onWheel: event => {
                    event.accepted = true;
                    const dy = event.pixelDelta.y || event.pixelDelta.x;
                    accum += dy ? dy / 36 : (event.angleDelta.y || event.angleDelta.x) / 120;
                    const step = Math.trunc(accum);
                    if (step !== 0) {
                        accum -= step;
                        if (step > 0)
                            root.nextMonth();
                        else
                            root.prevMonth();
                    }
                }
            }
        }
    }
}
