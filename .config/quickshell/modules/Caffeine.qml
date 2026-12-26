pragma Singleton
import QtQuick

// Temporary keep-awake flag with optional countdown presets (resets off on restart).
// IdleService and TopBar IdleInhibitor read Caffeine.enabled directly.
QtObject {
    id: root

    property bool enabled: false
    property int durationMinutes: 0    // 0 = indefinite when enabled
    property int remainingSeconds: 0

    readonly property string statusText: {
        if (!root.enabled)
            return "Off";
        if (root.durationMinutes <= 0 || root.remainingSeconds <= 0)
            return "Indefinite";
        const rem = root.remainingSeconds;
        const h = Math.floor(rem / 3600);
        const m = Math.floor((rem % 3600) / 60);
        const s = rem % 60;
        if (h > 0)
            return h + "h " + m + "m left";
        if (m > 0)
            return m + "m " + s + "s left";
        return s + "s left";
    }

    readonly property Timer countdownTimer: Timer {
        interval: 1000
        repeat: true
        running: root.enabled && root.durationMinutes > 0
        onTriggered: {
            if (root.remainingSeconds > 1) {
                root.remainingSeconds -= 1;
            } else {
                root.remainingSeconds = 0;
                root.durationMinutes = 0;
                root.enabled = false;
            }
        }
    }

    function toggle() {
        setEnabled(!root.enabled);
    }

    function setEnabled(value) {
        const next = !!value;
        root.durationMinutes = 0;
        root.remainingSeconds = 0;
        root.enabled = next;
    }

    function setPreset(minutes) {
        if (minutes < 0) {
            root.enabled = false;
            root.durationMinutes = 0;
            root.remainingSeconds = 0;
        } else if (minutes === 0) {
            root.durationMinutes = 0;
            root.remainingSeconds = 0;
            root.enabled = true;
        } else {
            root.durationMinutes = minutes;
            root.remainingSeconds = minutes * 60;
            root.enabled = true;
        }
    }
}
