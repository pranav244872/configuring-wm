pragma Singleton
import QtQuick
import Quickshell.Io

// Persistent idle, lock, display dim, and suspend configuration (~/.cache/quickshell/idle.json).
QtObject {
    id: root

    property int lockSecs: 180              // 0 = Never
    property int offSecs: 300               // 0 = Never
    property int suspendSecs: 600           // 0 = Never
    property bool suppressOnMedia: true
    property bool suppressOnFullscreen: true

    property bool _ready: false

    function _normSecs(v, fallback) {
        const n = Number(v);
        if (isNaN(n) || n < 0) return fallback;
        return Math.round(n);
    }

    function scheduleSave() {
        if (root._ready)
            saveTimer.restart();
    }

    onLockSecsChanged: scheduleSave()
    onOffSecsChanged: scheduleSave()
    onSuspendSecsChanged: scheduleSave()
    onSuppressOnMediaChanged: scheduleSave()
    onSuppressOnFullscreenChanged: scheduleSave()

    readonly property Timer saveTimer: Timer {
        interval: 120
        onTriggered: {
            saveProc.command = [
                "sh", "-c",
                "mkdir -p \"$HOME/.cache/quickshell\" && printf %s \"$1\" > \"$HOME/.cache/quickshell/idle.json\"",
                "sh",
                JSON.stringify({
                    lockSecs: root.lockSecs,
                    offSecs: root.offSecs,
                    suspendSecs: root.suspendSecs,
                    suppressOnMedia: root.suppressOnMedia,
                    suppressOnFullscreen: root.suppressOnFullscreen
                })
            ];
            saveProc.running = true;
        }
    }

    readonly property Process saveProc: Process {}

    readonly property Process loadProc: Process {
        command: ["sh", "-c", "cat \"$HOME/.cache/quickshell/idle.json\" 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim() || "{}");
                    if (d.lockSecs !== undefined) root.lockSecs = root._normSecs(d.lockSecs, 180);
                    if (d.offSecs !== undefined) root.offSecs = root._normSecs(d.offSecs, 300);
                    if (d.suspendSecs !== undefined) root.suspendSecs = root._normSecs(d.suspendSecs, 600);
                    if (typeof d.suppressOnMedia === "boolean") root.suppressOnMedia = d.suppressOnMedia;
                    if (typeof d.suppressOnFullscreen === "boolean") root.suppressOnFullscreen = d.suppressOnFullscreen;
                } catch (e) {}
                root._ready = true;
            }
        }
    }

    Component.onCompleted: loadProc.running = true
}
