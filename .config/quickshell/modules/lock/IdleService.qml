import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import ".."

// Native Quickshell idle & sleep manager (replaces hypridle):
//   lock 3m -> dim backlight to 1% at 5m -> lock + suspend at 10m.
// Disables IdleMonitors directly when suppressed so fullscreen windows
// occluding the bar never silently drop idle inhibition.
Item {
    id: root

    readonly property int lockSecs: IdleConfig.lockSecs
    readonly property int offSecs: IdleConfig.offSecs
    readonly property int suspendSecs: IdleConfig.suspendSecs

    readonly property bool mediaPlaying: Mpris.players.values.some(p => p.isPlaying)

    readonly property bool fullscreenOn: {
        const ws = Hyprland.focusedWorkspace;
        if (!ws || !ws.hasFullscreen)
            return false;
        return ws.toplevels.values.some(t => t.lastIpcObject && t.lastIpcObject.fullscreen > 1);
    }

    Connections {
        target: Hyprland.focusedWorkspace ?? null
        function onHasFullscreenChanged() {
            Hyprland.refreshToplevels();
        }
    }

    readonly property bool lockHeld: (IdleConfig.suppressOnFullscreen && root.fullscreenOn) || Caffeine.enabled
    readonly property bool blankHeld: (IdleConfig.suppressOnFullscreen && root.fullscreenOn) || (IdleConfig.suppressOnMedia && root.mediaPlaying) || Caffeine.enabled
    readonly property bool suspendHeld: (IdleConfig.suppressOnFullscreen && root.fullscreenOn) || (IdleConfig.suppressOnMedia && root.mediaPlaying) || Caffeine.enabled

    signal lockRequested()
    signal suspendRequested()

    function statusSummary() {
        return JSON.stringify({
            fullscreen: root.fullscreenOn,
            media: root.mediaPlaying,
            caffeine: Caffeine.enabled,
            suppressOnFullscreen: IdleConfig.suppressOnFullscreen,
            suppressOnMedia: IdleConfig.suppressOnMedia,
            lockHeld: root.lockHeld,
            blankHeld: root.blankHeld,
            suspendHeld: root.suspendHeld,
            lockSecs: root.lockSecs,
            offSecs: root.offSecs,
            suspendSecs: root.suspendSecs
        });
    }

    IdleMonitor {
        id: lockMonitor
        enabled: IdleConfig.lockSecs > 0 && !root.lockHeld
        timeout: Math.max(1, IdleConfig.lockSecs)
        respectInhibitors: true
        onIsIdleChanged: {
            if (enabled && isIdle)
                root.lockRequested();
        }
    }

    IdleMonitor {
        id: offMonitor
        enabled: IdleConfig.offSecs > 0 && !root.blankHeld
        timeout: Math.max(1, IdleConfig.offSecs)
        respectInhibitors: true
        onEnabledChanged: if (!enabled) root.lightsOn()
        onIsIdleChanged: {
            if (isIdle) {
                if (enabled)
                    root.lightsOut();
            } else {
                // Always restore backlight so a suppression toggle never leaves it dim.
                root.lightsOn();
            }
        }
    }

    IdleMonitor {
        id: suspendMonitor
        enabled: IdleConfig.suspendSecs > 0 && !root.suspendHeld
        timeout: Math.max(1, IdleConfig.suspendSecs)
        respectInhibitors: true
        onIsIdleChanged: {
            if (enabled && isIdle)
                root.suspendRequested();
        }
    }

    property int savedRaw: -1

    Process {
        id: levelProbe
        command: ["sh", "-c", "brightnessctl get 2>/dev/null || exit 1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = parseInt(text.trim(), 10);
                if (!isNaN(raw) && raw > 0) {
                    root.savedRaw = raw;
                    screenOff.running = true;
                }
            }
        }
    }

    Process {
        id: screenOff
        command: ["sh", "/home/pranav/.config/hypr/scripts/brightness.sh", "set", "1"]
    }

    Process {
        id: screenOn
    }

    function lightsOut() {
        if (root.savedRaw < 0)
            levelProbe.running = true;
        else
            screenOff.running = true;
    }

    function lightsOn() {
        if (root.savedRaw > 0) {
            screenOn.command = ["brightnessctl", "set", String(root.savedRaw)];
            screenOn.running = true;
            root.savedRaw = -1;
        }
    }

    function suspendNow() {
        suspendProc.running = true;
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
    }
}
