import QtQuick
import Quickshell
import Quickshell.Io

// Always-alive host holding IPC handlers for BatteryWatch so low-battery warnings can be inspected/tested.
Scope {
    id: host

    // Touch singleton at startup so UPower watchers activate immediately.
    readonly property int currentLevel: BatteryWatch.level

    IpcHandler {
        target: "battery"
        function status(): string {
            return JSON.stringify({
                present: BatteryWatch.present,
                level: BatteryWatch.level,
                charging: BatteryWatch.charging,
                discharging: BatteryWatch.discharging,
                warnedLow: BatteryWatch.warnedLow,
                warnedCritical: BatteryWatch.warnedCritical
            });
        }
        function check(): void { BatteryWatch.check(); }
        function warn(level: int): void { BatteryWatch.warn(level); }
        function clear(): void { BatteryWatch.clearWarnings(); }
    }
}
