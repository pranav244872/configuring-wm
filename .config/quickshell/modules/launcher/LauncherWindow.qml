import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "../topbar"
import "AppSearch.js" as AppSearch

Scope {
    id: root

    property bool opened: false
    property var appEntries: []
    property var appUsage: ({})
    property int currentIdx: 0
    property bool closing: false
    property string query: ""

    readonly property var results: AppSearch.filter(root.appEntries, root.query, root.appUsage, 40)

    function refreshApps() {
        const now = DesktopEntries.applications.values;
        if (now.length !== appEntries.length || now.some((e, i) => e !== appEntries[i]))
            appEntries = Array.from(now);
    }

    function open() {
        if (root.opened && !root.closing) {
            win.focusInput();
            return;
        }
        win.chosenScreen = win.focusedScreen();
        root.closing = false;
        root.query = "";
        root.currentIdx = 0;
        root.opened = true;
        win.startOpen();
    }

    function close() {
        if (!root.opened || root.closing)
            return;
        root.closing = true;
        win.startClose();
    }

    function finishClose() {
        root.opened = false;
        root.closing = false;
        root.query = "";
        root.currentIdx = 0;
    }

    function toggle() {
        if (root.opened && !root.closing)
            close();
        else
            open();
    }

    function launchAt(idx) {
        const entry = root.results[idx];
        if (!entry || typeof entry.execute !== "function")
            return;

        const key = entry.id || entry.name;
        if (key) {
            const next = Object.assign({}, root.appUsage);
            next[key] = (next[key] || 0) + 1;
            root.appUsage = next;
            saveUsage.command = [
                "sh", "-c",
                "mkdir -p \"$HOME/.cache/quickshell\" && printf %s \"$1\" > \"$HOME/.cache/quickshell/launcher-usage.json\"",
                "sh", JSON.stringify(next)
            ];
            saveUsage.running = true;
        }

        entry.execute();
        close();
    }

    function moveSelection(delta) {
        const n = root.results.length;
        if (n === 0) return;
        root.currentIdx = (root.currentIdx + delta + n) % n;
    }

    Component.onCompleted: {
        refreshApps();
        loadUsage.running = true;
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { Qt.callLater(root.refreshApps); }
    }

    Process {
        id: loadUsage
        command: ["sh", "-c", "cat \"$HOME/.cache/quickshell/launcher-usage.json\" 2>/dev/null || echo '{}'"]
        stdout: StdioCollector { id: loadUsageOut }
        onExited: {
            try {
                root.appUsage = JSON.parse(loadUsageOut.text.trim() || "{}");
            } catch (e) {
                root.appUsage = ({});
            }
        }
    }

    Process { id: saveUsage }

    IpcHandler {
        target: "launcher"
        function toggle(): void { root.toggle(); }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        function isOpen(): bool { return root.opened && !root.closing; }
    }

    PanelWindow {
        id: win

        readonly property bool presented: root.opened || hideAnim.running
        visible: presented
        color: "transparent"

        property var chosenScreen: focusedScreen()
        screen: Quickshell.screens.includes(chosenScreen) ? chosenScreen : Quickshell.screens[0]

        function focusedScreen() {
            const focused = Hyprland.focusedMonitor;
            if (focused) {
                const match = Quickshell.screens.find(s => s.name === focused.name);
                if (match) return match;
            }
            return Quickshell.screens[0];
        }

        readonly property int stageW: screen ? screen.width : 1920
        readonly property int stageH: screen ? screen.height : 1080
        readonly property int visibleRows: Math.min(Theme.maxVisibleRows, root.results.length)
        readonly property int listHeight: visibleRows > 0
            ? visibleRows * (Theme.rowHeight + Theme.rowSpacing) - Theme.rowSpacing + 24
            : (root.query.trim().length > 0 ? 64 : 0)
        readonly property int cardHeight: Theme.headerHeight + (listHeight > 0 ? 1 + listHeight : 0)
        readonly property int maxCardHeight: Theme.headerHeight + 1
            + (Theme.maxVisibleRows * (Theme.rowHeight + Theme.rowSpacing) - Theme.rowSpacing + 24)

        property bool allowHeightAnim: false

        // Fixed layer height avoids Wayland surface resizes while typing; mask keeps below-card click-through.
        implicitWidth: Math.min(Theme.panelWidth, stageW - 32)
        implicitHeight: maxCardHeight
        mask: Region { item: card }
        BackgroundEffect.blurRegion: Region { item: card; radius: Theme.panelRadius }

        // Upper-center macOS Tahoe Spotlight placement.
        anchors { top: true }
        margins { top: Math.max(48, Math.round(stageH * 0.18)) }
        exclusiveZone: -1
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:launcher"
        WlrLayershell.keyboardFocus: root.opened && !root.closing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        HyprlandFocusGrab {
            windows: [win]
            active: root.opened && !root.closing
            onCleared: root.close()
        }

        function startOpen() {
            win.allowHeightAnim = false;
            hideAnim.stop();
            searchInput.text = "";
            showAnim.restart();
            Qt.callLater(function() {
                win.allowHeightAnim = true;
                focusInput();
            });
        }

        function startClose() {
            win.allowHeightAnim = false;
            showAnim.stop();
            hideAnim.restart();
        }

        function focusInput() {
            searchInput.forceActiveFocus();
        }

        ParallelAnimation {
            id: showAnim
            NumberAnimation {
                target: card; property: "opacity"; from: 0; to: 1; duration: Theme.fadeDuration
                easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
            }
            NumberAnimation {
                target: card; property: "scale"; from: 0.96; to: 1.0; duration: Theme.panelOpenDuration
                easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
            }
            NumberAnimation {
                target: card; property: "y"; from: -8; to: 0; duration: Theme.panelOpenDuration
                easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spatialCurve
            }
        }

        SequentialAnimation {
            id: hideAnim
            ParallelAnimation {
                NumberAnimation { target: card; property: "opacity"; to: 0; duration: Theme.panelCloseDuration; easing.type: Easing.InCubic }
                NumberAnimation { target: card; property: "scale"; to: 0.96; duration: Theme.panelCloseDuration; easing.type: Easing.InCubic }
                NumberAnimation { target: card; property: "y"; to: -6; duration: Theme.panelCloseDuration; easing.type: Easing.InCubic }
            }
            ScriptAction { script: root.finishClose() }
        }

        Rectangle {
            id: card
            anchors.left: parent.left
            anchors.right: parent.right
            y: 0
            height: win.cardHeight
            radius: Theme.panelRadius
            color: Theme.panelBg
            clip: true
            opacity: 0
            transformOrigin: Item.Top

            GlassRim {
                anchors.fill: parent
                radius: Theme.panelRadius
                z: 20
            }

            Behavior on height {
                enabled: win.allowHeightAnim && root.opened && !root.closing
                NumberAnimation {
                    duration: 240
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.spatialCurve
                }
            }

            // Spotlight search bar header.
            Item {
                id: header
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Theme.headerHeight

                StatusIcons {
                    id: magIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    kind: "search"
                    strokeColor: searchInput.activeFocus ? Theme.textPrimary : Theme.textSecondary
                }

                Text {
                    anchors.left: magIcon.right
                    anchors.leftMargin: 14
                    anchors.right: clearBtn.visible ? clearBtn.left : parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    visible: searchInput.text.length === 0
                    text: "Spotlight Search"
                    textFormat: Text.PlainText
                    font.family: Theme.fontDisplay
                    font.pixelSize: 22
                    font.weight: Font.Normal
                    color: Theme.textTertiary
                    elide: Text.ElideRight
                    renderType: Text.QtRendering
                }

                TextInput {
                    id: searchInput
                    anchors.left: magIcon.right
                    anchors.leftMargin: 14
                    anchors.right: clearBtn.visible ? clearBtn.left : parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontDisplay
                    font.pixelSize: 22
                    font.weight: Font.Normal
                    color: Theme.textPrimary
                    selectionColor: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                    selectedTextColor: Theme.textPrimary
                    renderType: Text.QtRendering
                    clip: true
                    onTextChanged: {
                        root.query = text;
                        root.currentIdx = 0;
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            root.close();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down || (event.modifiers === Qt.ControlModifier && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                            root.moveSelection(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up || (event.modifiers === Qt.ControlModifier && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                            root.moveSelection(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.launchAt(root.currentIdx);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            const top = root.results[root.currentIdx];
                            if (top && top.name) {
                                searchInput.text = top.name;
                                searchInput.cursorPosition = searchInput.text.length;
                            }
                            event.accepted = true;
                        }
                    }
                }

                Rectangle {
                    id: clearBtn
                    visible: searchInput.text.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    radius: 11
                    color: clearMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.11)
                    Behavior on color { ColorAnimation { duration: 110 } }

                    StatusIcons {
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        kind: "close"
                        strokeColor: Theme.textSecondary
                    }

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            searchInput.text = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            Rectangle {
                id: headerDivider
                visible: win.listHeight > 0
                anchors.top: header.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                height: 1
                color: Theme.divider
            }

            Item {
                id: resultsBox
                visible: card.height > (Theme.headerHeight + 4)
                anchors.top: headerDivider.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                clip: true

                Text {
                    anchors.centerIn: parent
                    visible: root.results.length === 0
                    text: "No matching apps"
                    textFormat: Text.PlainText
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    color: Theme.textSecondary
                    renderType: Text.QtRendering
                }

                ListView {
                    id: listView
                    property real lastHoverX: -1
                    property real lastHoverY: -1

                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: Theme.rowSpacing
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    visible: root.results.length > 0
                    model: root.results
                    currentIndex: root.currentIdx
                    keyNavigationEnabled: false
                    highlightFollowsCurrentItem: true
                    highlightMoveDuration: 0

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index

                        readonly property bool selected: row.index === root.currentIdx
                        readonly property string subtitle: (row.modelData.genericName || "").trim()
                        readonly property string iconPath: modelData.icon
                            ? Quickshell.iconPath(modelData.icon, "application-x-executable")
                            : Quickshell.iconPath("application-x-executable")

                        width: listView.width
                        height: Theme.rowHeight

                        // Borderless macOS Spotlight selection pill (synced with text fade, zero arrow-key lag).
                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.rowRadius
                            color: row.selected ? Theme.accent : "transparent"
                            Behavior on color {
                                ColorAnimation {
                                    duration: 120
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.effectsCurve
                                }
                            }
                        }

                        Image {
                            id: appIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32
                            height: 32
                            source: row.iconPath
                            sourceSize: Qt.size(64, 64)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                            mipmap: true
                        }

                        Column {
                            anchors.left: appIcon.right
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: row.modelData.name || ""
                                textFormat: Text.PlainText
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                color: row.selected ? Theme.accentInk : Theme.textPrimary
                                elide: Text.ElideRight
                                renderType: Text.QtRendering
                                Behavior on color {
                                    ColorAnimation {
                                        duration: 120
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.effectsCurve
                                    }
                                }
                            }

                            Text {
                                visible: row.subtitle.length > 0
                                width: parent.width
                                text: row.subtitle
                                textFormat: Text.PlainText
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: row.selected
                                    ? Qt.rgba(Theme.accentInk.r, Theme.accentInk.g, Theme.accentInk.b, 0.78)
                                    : Theme.textSecondary
                                elide: Text.ElideRight
                                renderType: Text.QtRendering
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => {
                                const p = mapToItem(listView, mouse.x, mouse.y);
                                if (Math.abs(p.x - listView.lastHoverX) > 1 || Math.abs(p.y - listView.lastHoverY) > 1) {
                                    listView.lastHoverX = p.x;
                                    listView.lastHoverY = p.y;
                                    root.currentIdx = row.index;
                                }
                            }
                            onClicked: root.launchAt(row.index)
                        }
                    }
                }
            }
        }
    }
}
