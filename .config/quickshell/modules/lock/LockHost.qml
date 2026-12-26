import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Real WlSessionLock host + staged IdleService + safe TTY-recoverable IPC.
// Note: host id must not be named `lock` or `auth` (would shadow surface props).
Scope {
    id: host

    WlSessionLock {
        id: sessionLock

        LockSurface {
            lock: sessionLock
            auth: authState
            onSuspendRequested: host.lockAndSuspend()
            onFinishUnlock: host.disengage()
        }
    }

    LockAuth {
        id: authState
    }

    IdleService {
        id: idleService
        onLockRequested: host.engage()
        onSuspendRequested: host.lockAndSuspend()
    }

    Connections {
        target: sessionLock
        function onSecureStateChanged() {
            if (sessionLock.secure)
                authState.reset();
        }
    }

    function engage() {
        authState.reset();
        sessionLock.locked = true;
        LockState.locked = true;
    }

    function disengage() {
        authState.reset();
        sessionLock.locked = false;
        LockState.locked = false;
    }

    function lockAndSuspend() {
        if (!sessionLock.locked)
            host.engage();
        suspendDelay.restart();
    }

    Timer {
        id: suspendDelay
        interval: 250
        repeat: false
        onTriggered: idleService.suspendNow()
    }

    // Backstop in case WlSessionLock drops a lockedChanged notify on unlock.
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (LockState.locked !== sessionLock.locked)
                LockState.locked = sessionLock.locked;
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { host.engage(); }
        function unlock(): void { host.disengage(); }
        function suspend(): void { host.lockAndSuspend(); }
        function isLocked(): bool { return sessionLock.locked; }
        function status(): string { return idleService.statusSummary(); }
    }
}
