import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import ".."

// Center workspace indicator: 1..5 persistent, >5 shown when occupied (or active).
Item {
    id: root

    property var screen: null
    property bool forceDarkPill: false
    property int seededWsId: 1
    property var seededOccupied: ({})
    property bool hasLiveWs: false
    property bool hasLiveOcc: false

    readonly property var _monitors: Hyprland.monitors?.values ?? []
    readonly property var _workspaces: Hyprland.workspaces?.values ?? []
    readonly property var _toplevels: Hyprland.toplevels?.values ?? []

    readonly property int liveWsId: {
        const mons = root._monitors;
        const scrName = root.screen ? root.screen.name : "";
        for (let i = 0; i < mons.length; ++i) {
            if (mons[i] && mons[i].name === scrName && mons[i].activeWorkspace)
                return mons[i].activeWorkspace.id;
        }
        return Hyprland.focusedWorkspace?.id ?? -1;
    }

    readonly property int activeWsId: root.liveWsId > 0 ? root.liveWsId : root.seededWsId

    readonly property var occupiedSet: {
        const set = {};
        const tops = root._toplevels;
        for (let i = 0; i < tops.length; ++i) {
            const ws = tops[i]?.workspace;
            if (ws && ws.id > 0) set[ws.id] = true;
            const ipcWs = tops[i]?.lastIpcObject?.workspace?.id;
            if (ipcWs > 0) set[ipcWs] = true;
        }
        const wss = root._workspaces;
        for (let i = 0; i < wss.length; ++i) {
            const w = wss[i];
            if (w && w.id > 0 && (w.toplevels?.values?.length ?? 0) > 0)
                set[w.id] = true;
        }
        if (!root.hasLiveOcc && Object.keys(set).length === 0)
            return root.seededOccupied;
        return set;
    }

    readonly property var wsList: {
        const base = [1, 2, 3, 4, 5];
        const extra = [];
        if (root.activeWsId > 5)
            extra.push(root.activeWsId);

        const occ = root.occupiedSet;
        for (const key in occ) {
            const id = Number(key);
            if (id > 5 && !extra.includes(id))
                extra.push(id);
        }
        extra.sort((a, b) => a - b);
        return base.concat(extra);
    }

    function focusWorkspace(id) {
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
    }

    function syncAll() {
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    // Seed immediate startup state from hyprctl before any IPC event fires.
    Process {
        id: seedProc
        command: ["sh", "-c", "printf '%s\\n---\\n%s' \"$(hyprctl monitors -j)\" \"$(hyprctl workspaces -j)\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\n---\n");
                try {
                    const mons = JSON.parse(parts[0] || "[]");
                    const scrName = root.screen ? root.screen.name : "";
                    const m = mons.find(x => x.name === scrName) || mons.find(x => x.focused) || mons[0];
                    if (m && m.activeWorkspace && m.activeWorkspace.id > 0)
                        root.seededWsId = m.activeWorkspace.id;
                } catch (e) {}
                try {
                    const wss = JSON.parse(parts[1] || "[]");
                    const occ = {};
                    for (let i = 0; i < wss.length; ++i) {
                        if (wss[i].id > 0 && wss[i].windows > 0)
                            occ[wss[i].id] = true;
                    }
                    root.seededOccupied = occ;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name;
            if (n === "workspace" || n === "workspacev2" || n === "focusedmon" || n === "focusedmonv2") {
                root.hasLiveWs = true;
                root.syncAll();
            } else if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
                    || n === "createworkspace" || n === "destroyworkspace") {
                root.hasLiveOcc = true;
                root.syncAll();
            }
        }
    }

    Component.onCompleted: syncAll()

    implicitWidth: row.implicitWidth
    implicitHeight: 24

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
                Hyprland.dispatch("hl.dsp.focus({ workspace = " + (step < 0 ? "\"e+1\"" : "\"e-1\"") + " })");
            }
        }
    }

    readonly property int activeSlotIndex: {
        const list = root.wsList;
        const id = root.activeWsId;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] === id)
                return i;
        }
        return -1;
    }

    readonly property real activePillX: {
        const idx = root.activeSlotIndex;
        if (idx < 0)
            return 0;
        const list = root.wsList;
        let px = row.x;
        for (let i = 0; i < idx; ++i)
            px += (list[i] >= 10 ? 28 : 24) + row.spacing;
        return px;
    }

    readonly property real activePillW: root.activeSlotIndex >= 0
        ? (root.wsList[root.activeSlotIndex] >= 10 ? 28 : 24)
        : 0

    // macOS NSSegmentedControl-style single sliding glass capsule behind workspace slots.
    Rectangle {
        id: activePill
        z: 0
        visible: root.activeSlotIndex >= 0 && width > 0
        x: root.activePillX
        width: root.activePillW
        height: 20
        radius: 10
        anchors.verticalCenter: row.verticalCenter
        color: root.forceDarkPill ? Qt.rgba(1, 1, 1, 0.20) : Theme.topCenterPillActive

        GlassRim {
            visible: root.forceDarkPill
            anchors.fill: parent
            radius: 10
            topColor: Qt.rgba(1, 1, 1, 0.22)
            bottomColor: Qt.rgba(1, 1, 1, 0.04)
        }

        Behavior on x {
            NumberAnimation {
                duration: 240
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.spatialCurve
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: 240
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.spatialCurve
            }
        }
    }

    Row {
        id: row
        z: 1
        anchors.centerIn: parent
        spacing: 4

        Repeater {
            model: root.wsList

            delegate: Item {
                id: slot
                required property int modelData

                readonly property int wsId: modelData
                readonly property bool active: root.activeWsId === wsId
                readonly property bool occupied: !!root.occupiedSet[wsId]

                width: wsId >= 10 ? 28 : 24
                height: 20
                scale: ma.pressed ? 0.92 : 1.0

                Behavior on scale {
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.effectsCurve
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: root.forceDarkPill
                        ? (ma.containsMouse && !slot.active ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                        : (slot.active
                            ? "transparent"
                            : (ma.containsMouse
                                ? Theme.topCenterPillHover
                                : (slot.occupied ? Theme.topCenterPillOcc : Theme.topCenterPillIdle)))
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Text {
                    anchors.fill: parent
                    anchors.verticalCenterOffset: (root.forceDarkPill && slot.occupied && !slot.active) ? -2 : 0
                    text: String(slot.wsId)
                    textFormat: Text.PlainText
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: slot.active ? Font.DemiBold : (slot.occupied ? Font.Medium : Font.Normal)
                    font.features: ({ "tnum": 1 })
                    color: root.forceDarkPill
                        ? (slot.active
                            ? "#FFFFFF"
                            : (slot.occupied ? Qt.rgba(1, 1, 1, 0.86) : Qt.rgba(1, 1, 1, 0.36)))
                        : (slot.active
                            ? Theme.topCenterPillActiveInk
                            : (slot.occupied ? Theme.topCenterInk : Theme.topCenterInkMuted))
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    renderType: Text.QtRendering
                }

                // Centered integer micro-pill occupancy indicator under occupied inactive numbers.
                Rectangle {
                    visible: root.forceDarkPill && slot.occupied && !slot.active
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    width: 4
                    height: 2
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.55)
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.focusWorkspace(slot.wsId)
                }
            }
        }
    }
}
