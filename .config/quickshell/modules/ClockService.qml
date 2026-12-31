pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "./lock"

// Wall-clock synchronized time singleton that aligns ticks to exact minute
// boundaries and forces an immediate refresh on suspend resume, lock/unlock,
// and shell startup so clocks never lag behind CLOCK_REALTIME.
QtObject {
    id: root

    property date date: new Date()

    readonly property string dateShort: Qt.formatDateTime(date, "ddd d MMM")
    readonly property string timeHM: Qt.formatDateTime(date, "HH:mm")
    readonly property string hours: Qt.formatDateTime(date, "HH")
    readonly property string minutes: Qt.formatDateTime(date, "mm")
    readonly property string dateLong: Qt.formatDateTime(date, "dddd, MMMM d")
    readonly property int year: date.getFullYear()
    readonly property int month: date.getMonth()
    readonly property int day: date.getDate()
    readonly property double nowMs: date.getTime()

    function tickNow() {
        const now = new Date();
        root.date = now;
        const msIntoMin = now.getSeconds() * 1000 + now.getMilliseconds();
        minuteTimer.interval = Math.max(50, 60000 - msIntoMin + 40);
        minuteTimer.restart();
    }

    property Timer _minuteTimer: Timer {
        id: minuteTimer
        repeat: false
        onTriggered: root.tickNow()
    }

    // Re-sync shortly after resume in case RTC/NTP adjusts right after PrepareForSleep(false).
    property Timer _postWakeTimer: Timer {
        id: postWakeTimer
        interval: 1000
        repeat: false
        onTriggered: root.tickNow()
    }

    // Periodic lightweight sanity guard (5s) so external clock jumps or manual date changes
    // also converge quickly without relying solely on monotonic sleep across suspend.
    property Timer _driftGuard: Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            const now = new Date();
            if (now.getMinutes() !== root.date.getMinutes()
                || now.getHours() !== root.date.getHours()
                || now.getDate() !== root.date.getDate()) {
                root.tickNow();
            }
        }
    }

    property Connections _lockConn: Connections {
        target: LockState
        function onLockedChanged() {
            root.tickNow();
        }
    }

    property Timer _gdbusRestartTimer: Timer {
        id: gdbusRestartTimer
        interval: 5000
        repeat: false
        onTriggered: sleepMonitor.running = true
    }

    property Process _sleepMonitor: Process {
        id: sleepMonitor
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("PrepareForSleep") !== -1 && line.indexOf("false") !== -1) {
                    root.tickNow();
                    postWakeTimer.restart();
                }
            }
        }
        onExited: (code, status) => {
            gdbusRestartTimer.restart();
        }
    }

    Component.onCompleted: root.tickNow()
}
