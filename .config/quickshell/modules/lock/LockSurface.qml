import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

// Per-output WlSessionLockSurface combining sharp backdrop + macOS Tahoe login UI
// with smooth entrance and unlock animations.
WlSessionLockSurface {
    id: root

    required property var lock
    required property LockAuth auth
    signal suspendRequested()
    signal finishUnlock()

    property bool unlocking: false

    color: "transparent"

    function playUnlock() {
        if (root.unlocking)
            return;
        root.unlocking = true;
        enterAnim.stop();
        unlockAnim.restart();
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation {
            target: uiLayer; property: "opacity"; from: 0; to: 1; duration: 320
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
        NumberAnimation {
            target: uiLayer; property: "scale"; from: 1.05; to: 1.0; duration: 400
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: enterTranslate; property: "y"; from: -18; to: 0; duration: 420
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: unlockAnim
        NumberAnimation { target: uiLayer; property: "opacity"; to: 0; duration: 200; easing.type: Easing.InCubic }
        NumberAnimation { target: uiLayer; property: "scale";   to: 0.96; duration: 200; easing.type: Easing.InCubic }
        NumberAnimation { target: bgLayer; property: "opacity"; to: 0; duration: 240; easing.type: Easing.InCubic }
        onFinished: {
            root.unlocking = false;
            root.finishUnlock();
        }
    }

    Component.onCompleted: enterAnim.restart()

    LockBackdrop {
        id: bgLayer
        anchors.fill: parent
    }

    MouseArea {
        anchors.fill: parent
        onPressed: uiLayer.forceInputFocus()
    }

    LockContent {
        id: uiLayer
        anchors.fill: parent
        backdropItem: bgLayer
        auth: root.auth
        unlocking: root.unlocking
        opacity: 0
        scale: 1.05
        transform: Translate { id: enterTranslate; y: -18 }
        onSuspendRequested: root.suspendRequested()
        onRebootRequested: Quickshell.execDetached(["systemctl", "reboot"])
        onShutdownRequested: Quickshell.execDetached(["systemctl", "poweroff"])
    }

    Connections {
        target: root.lock
        function onSecureStateChanged() {
            if (root.lock.secure)
                uiLayer.forceInputFocus();
        }
    }

    Connections {
        target: root.auth
        function onUnlocked() { root.playUnlock(); }
    }

    Timer {
        interval: 200
        running: !root.unlocking
        repeat: true
        onTriggered: uiLayer.forceInputFocus()
    }
}
