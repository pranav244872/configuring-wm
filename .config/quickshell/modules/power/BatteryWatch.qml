pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Services.Notifications
import "../notifications"
import "battery_model.js" as BatteryModel

// Event-driven UPower battery watch: warns once per discharge at 20% (low) and
// 10% (critical, sticky). Bypasses DND; clears warnings automatically when plugged in.
QtObject {
    id: root

    readonly property var device: UPower.displayDevice
    // Guard against pre-GetAll 0% readings on shell startup.
    readonly property bool present: !!root.device && root.device.ready && !!root.device.isPresent
    readonly property real pct: root.present ? root.device.percentage : 1.0
    readonly property int state: root.device ? root.device.state : UPowerDeviceState.Unknown

    readonly property bool charging: [
        UPowerDeviceState.Charging,
        UPowerDeviceState.FullyCharged,
        UPowerDeviceState.PendingCharge
    ].includes(root.state)

    readonly property bool discharging: root.present && UPower.onBattery
        && root.state === UPowerDeviceState.Discharging

    readonly property int level: Math.round(root.pct * 100)
    readonly property int lowLevel: 20
    readonly property int criticalLevel: 10
    readonly property int rearmLevel: 25

    property bool warnedLow: false
    property bool warnedCritical: false
    property var warningIds: []

    readonly property string hookPath: (Quickshell.env("XDG_CONFIG_HOME")
        || (Quickshell.env("HOME") + "/.config")) + "/quickshell/hooks/battery-low"

    readonly property Process hook: Process {
        command: ["sh", "-c", 'h="$1"; shift; [ -x "$h" ] && exec "$h" "$@"', "sh", root.hookPath]
    }

    onLevelChanged: root.check()
    onDischargingChanged: root.discharging ? root.check() : root.rearm()
    Component.onCompleted: Qt.callLater(root.check)

    function timeText(seconds) {
        const value = Number(seconds === undefined
            ? (root.device ? root.device.timeToEmpty : 0) : seconds);
        if (!isFinite(value) || value <= 0)
            return "";
        const minutes = Math.round(value / 60);
        return Math.floor(minutes / 60) + "h " + String(minutes % 60).padStart(2, "0") + "m";
    }

    function isCritical(level) { return level <= root.criticalLevel; }
    function summaryFor(level) { return root.isCritical(level) ? "Battery Critical" : "Low Battery"; }

    function bodyFor(level, seconds) {
        if (root.isCritical(level))
            return level + "% remaining · Plug in now";
        const t = root.timeText(seconds);
        return level + "% remaining · " + (t.length > 0 ? t : "Plug in soon");
    }

    function warn(level) {
        const at = Math.max(0, Math.min(100, Math.round(Number(level) || 0)));
        const id = NotificationService.post({
            app: "Battery",
            appIcon: "battery-caution",
            summary: root.summaryFor(at),
            body: root.bodyFor(at),
            urgency: root.isCritical(at) ? NotificationUrgency.Critical : NotificationUrgency.Normal,
            expireTimeout: root.isCritical(at) ? 0 : 30000
        });
        root.warningIds = root.warningIds.concat([id]);
        root.hook.command = ["sh", "-c", 'h="$1"; shift; [ -x "$h" ] && exec "$h" "$@"',
                             "sh", root.hookPath, String(at)];
        root.hook.running = true;
        return id;
    }

    function rearm() {
        root.warnedLow = false;
        root.warnedCritical = false;
        root.clearWarnings();
    }

    function clearWarnings() {
        for (let i = 0; i < root.warningIds.length; i++)
            NotificationService.dismissLocal(root.warningIds[i]);
        root.warningIds = [];
    }

    function check() {
        if (!root.present || !root.discharging)
            return;
        const next = BatteryModel.decide(root.level, root.warnedLow, root.warnedCritical,
                                         root.lowLevel, root.criticalLevel, root.rearmLevel);
        root.warnedLow = next.warnedLow;
        root.warnedCritical = next.warnedCritical;
        if (next.warn)
            root.warn(root.level);
    }
}
