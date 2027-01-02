pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.UPower
import "../power"
import ".."

// Draw in the shell SVG's 24-unit coordinate system so the charge fits its inset.
Item {
    id: gauge
    property int level: BatteryWatch.level
    property int state: BatteryWatch.state
    property color ink: Theme.topRightInk
    property bool lightBackground: Theme.topRightIsLight
    readonly property bool charging: state === UPowerDeviceState.Charging
    readonly property bool full: state === UPowerDeviceState.FullyCharged
    readonly property bool waiting: state === UPowerDeviceState.PendingCharge
    readonly property bool empty: state === UPowerDeviceState.Empty
    readonly property bool critical: empty || level <= BatteryWatch.criticalLevel
    // At this size the unfilled part above 95% is under one pixel.
    readonly property bool solid: full && level >= 95
    readonly property string mark: charging ? "batteryBolt" : waiting ? "batteryPlug"
        : critical ? "batteryAlert" : ""
    readonly property string status: {
        switch (state) {
        case UPowerDeviceState.Charging: return "Charging"
        case UPowerDeviceState.FullyCharged: return "Fully charged"
        case UPowerDeviceState.PendingCharge: return "Charging paused"
        case UPowerDeviceState.PendingDischarge: return "Waiting to discharge"
        case UPowerDeviceState.Empty: return "Empty"
        case UPowerDeviceState.Discharging: return critical ? "Critical" : low ? "Low battery" : "On battery"
        default: return "Power state unknown"
        }
    }
    readonly property string description: {
        const device = BatteryWatch.device
        const seconds = !device ? 0 : charging ? device.timeToFull
            : state === UPowerDeviceState.Discharging ? device.timeToEmpty : 0
        const time = seconds > 0 ? " · " + BatteryWatch.timeText(seconds) + (charging ? " to full" : " left") : ""
        return "Battery · " + level + "% · " + status + time
    }

    implicitWidth: 22
    implicitHeight: width
    StatusIcons {
        anchors.fill: parent
        kind: gauge.solid ? "batteryFull" : "batteryShell"
        strokeColor: gauge.ink
    }
    Rectangle {
        id: fill
        x: gauge.width * 3.8 / 24
        y: gauge.height * 7.8 / 24
        height: gauge.height * 8.4 / 24
        width: gauge.width * 14.4 / 24 * Math.max(0, Math.min(1, gauge.level / 100))
        radius: gauge.width / 18
        color: gauge.ink
        visible: !gauge.empty && !gauge.solid
        Behavior on width { NumberAnimation { duration: 160 } }
    }
    // Invert only the part of the symbol over the fill as charge increases.
    StatusIcons {
        id: glyph
        strokeColor: gauge.ink
        width: gauge.width * 0.4
        height: width
        x: gauge.width * 11 / 24 - width / 2
        y: (gauge.height - height) / 2
        kind: gauge.mark
        visible: gauge.mark !== ""
    }
    Item {
        visible: fill.visible && gauge.mark !== ""
        width: fill.x + fill.width
        height: gauge.height
        clip: true
        StatusIcons {
            x: glyph.x
            y: glyph.y
            width: glyph.width
            height: glyph.height
            kind: glyph.kind
            strokeColor: gauge.lightBackground ? "#fff" : "#111"
        }
    }
}
