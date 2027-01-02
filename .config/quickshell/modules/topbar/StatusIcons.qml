import QtQuick
import ".."

// Local Quickintosh UI & menu bar SVG icons (rasterized cleanly via Image + mipmap + MultiEffect).
// Only "capslock" uses Canvas since Quickintosh does not ship a capslock glyph.
Item {
    id: icon

    // "chevron" | "back" | "arrowRight" | "check" | "volume" | "volumeLow" | "mute" | "brightness" | "sunSmall" | "sunHuge" | "search" | "wifi" | "wifiSignal" | "lock" | "controlCenter" | "refresh" | "nightLight" | "bell" | "bellOff" | "coffee" | "capslock" | "batteryLow" | "close" | "moon" | "airplay" | "headphones" | "settings" | "bluetooth" | "display" | "battery" | "eye" | "eyeOff" | "copy" | "trash" | "mouse" | "keyboard" | "phone" | "speaker"
    property string kind: "chevron"
    property real level: 1.0        // 0..1 for volume / brightness / wifi signal strength
    property bool muted: false
    property bool enabledState: true
    property string wifiState: ""    // "off" | "disconnected" | "connected" | "unavailable"
    property color strokeColor: Theme.textPrimary

    function wifiSignalIcon(v) {
        const p = Math.max(0, Math.min(1, Number(v) || 0));
        if (p > 0.75) return "wifi/wifi-signal-4.svg";
        if (p > 0.5) return "wifi/wifi-signal-3.svg";
        if (p > 0.25) return "wifi/wifi-signal-2.svg";
        return "wifi/wifi-signal-1.svg";
    }

    implicitWidth: 16
    implicitHeight: 16

    readonly property bool useCanvas: kind === "capslock"

    readonly property string iconRelPath: {
        switch (kind) {
        case "chevron":       return "chevron-left.svg";
        case "back":          return "chevron-left-bold.svg";
        case "arrowRight":    return "chevron-right.svg";
        case "check":         return "check.svg";
        case "lock":          return "custom/power-lock.svg";
        case "suspend":       return "custom/power-sleep.svg";
        case "reboot":        return "custom/power-restart.svg";
        case "shutdown":      return "custom/power-shutdown.svg";
        case "logout":        return "custom/power-logout.svg";
        case "controlCenter": return "control-center.svg";
        case "refresh":       return "notch/refresh-cw.svg";
        case "nightLight":    return "custom/night-light.svg";
        case "bell":          return "notch/bell.svg";
        case "bellOff":       return "notch/bell-off.svg";
        case "coffee":        return "notch/coffee.svg";
        case "moon":          return "custom/focus.svg";
        case "airplay":       return "notch/speaker.svg";
        case "headphones":    return "notch/headphones.svg";
        case "settings":      return "dropdown/settings.svg";
        case "bluetooth":     return "notch/bluetooth.svg";
        case "display":       return "notch/monitor.svg";
        case "settingsMic":   return "custom/settings-mic.svg";
        case "settingsMixer": return "custom/settings-mixer.svg";
        case "vpn":           return "custom/vpn.svg";
        case "vpnConnected":  return "custom/vpn-lock.svg";
        case "vpnIdle":       return "custom/vpn-idle.svg";
        case "vpnWorld":      return "custom/vpn-world.svg";
        case "vpnTransfer":   return "custom/vpn-transfer.svg";
        case "power-saver":   return "custom/mode-saver.svg";
        case "balanced":      return "custom/mode-balanced.svg";
        case "performance":   return "custom/mode-performance.svg";
        case "batteryShell":  return "custom/battery-shell.svg";
        case "batteryBolt":   return "custom/battery-bolt.svg";
        case "batteryFull":   return "custom/battery-charged.svg";
        case "batteryPlug":   return "custom/battery-plug.svg";
        case "batteryAlert":  return "custom/battery-alert.svg";
        case "battery":       return "battery/battery-100.svg";
        case "eye":           return "notch/eye.svg";
        case "eyeOff":        return "notch/eye-off.svg";
        case "copy":          return "notch/copy.svg";
        case "trash":         return "notch/trash-2.svg";
        case "mouse":         return "notch/mouse.svg";
        case "keyboard":      return "notch/keyboard.svg";
        case "phone":         return "notch/smartphone.svg";
        case "speaker":       return "notch/speaker.svg";
        case "gallery":       return "custom/imv-gallery.svg";
        case "nearbyShare":   return "custom/nearby-share.svg";
        case "airdrop":       return "airdrop.svg";
        case "folder":        return "custom/folder.svg";
        case "send":          return "custom/send.svg";
        case "clipboard":     return "custom/clipboard.svg";
        case "laptop":        return "custom/laptop.svg";
        case "download":      return "custom/download.svg";
        case "batteryLow":    return "battery/battery-020.svg";
        case "close":         return "x.svg";
        case "search":        return "search.svg";
        case "sunSmall":      return "sun-small.svg";
        case "sunHuge":       return "sun-huge.svg";
        case "brightness":    return level <= 0.4 ? "sun-small.svg" : "sun-huge.svg";
        case "mute":          return "volume/audio-volume-0.svg";
        case "volumeLow":     return "volume/audio-volume-1.svg";
        case "volume":
            if (muted || level <= 0.005) return "volume/audio-volume-0.svg";
            if (level <= 0.48) return "volume/audio-volume-2.svg";
            return "volume/audio-volume-3.svg";
        case "wifi":
            if (wifiState === "connected") return wifiSignalIcon(level);
            if (wifiState === "disconnected") return "wifi/wifi-disconnected.svg";
            if (wifiState === "off" || wifiState === "unavailable") return "wifi/wifi-off.svg";
            if (!enabledState) return "wifi/wifi-off.svg";
            return wifiSignalIcon(level);
        case "wifiSignal":
            return wifiSignalIcon(level);
        default:
            return "";
        }
    }

    Image {
        id: svgImg
        visible: !icon.useCanvas && icon.iconRelPath !== ""
        anchors.fill: parent
        source: visible
            ? Qt.resolvedUrl("../../assets/icons/" + icon.iconRelPath)
            : ""
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(256, 256)
        smooth: true
        mipmap: true
        asynchronous: false
        layer.enabled: visible
        layer.smooth: true
        layer.mipmap: true
        layer.textureSize: Qt.size(
            Math.max(48, Math.ceil(icon.width * Math.max(1, Screen.devicePixelRatio) * 4)),
            Math.max(48, Math.ceil(icon.height * Math.max(1, Screen.devicePixelRatio) * 4))
        )
        layer.effect: ShaderEffect {
            property var source
            property color tint: icon.strokeColor
            vertexShader: Qt.resolvedUrl("icon-tint.vert.qsb")
            fragmentShader: Qt.resolvedUrl("icon-tint.frag.qsb")
        }
    }

    Canvas {
        id: capsCanvas
        visible: icon.useCanvas
        anchors.fill: parent
        antialiasing: true
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: if (visible) requestPaint()
        onHeightChanged: if (visible) requestPaint()

        property color ink: icon.strokeColor
        onInkChanged: if (visible) requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height, s = Math.min(w, h);
            ctx.strokeStyle = icon.strokeColor;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.lineWidth = Math.max(1.35, s * 0.095);
            ctx.beginPath();
            ctx.moveTo(w * 0.50, h * 0.16);
            ctx.lineTo(w * 0.82, h * 0.50);
            ctx.lineTo(w * 0.64, h * 0.50);
            ctx.lineTo(w * 0.64, h * 0.66);
            ctx.lineTo(w * 0.36, h * 0.66);
            ctx.lineTo(w * 0.36, h * 0.50);
            ctx.lineTo(w * 0.18, h * 0.50);
            ctx.closePath();
            ctx.stroke();
            ctx.beginPath();
            ctx.moveTo(w * 0.34, h * 0.82);
            ctx.lineTo(w * 0.66, h * 0.82);
            ctx.stroke();
        }
    }
}
