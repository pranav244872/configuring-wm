import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import ".."

Text {
    id: label

    property string fallbackName: "Linux"
    property string seededClass: ""
    property string seededTitle: ""
    property bool hasLiveEvent: false

    readonly property var toplevel: Hyprland.activeToplevel
    readonly property string liveClass: {
        const t = label.toplevel;
        if (!t) return "";
        try {
            if (t.wayland && t.wayland.appId) return String(t.wayland.appId);
        } catch (e) {}
        try {
            if (t.lastIpcObject && t.lastIpcObject["class"]) return String(t.lastIpcObject["class"]);
        } catch (e) {}
        return "";
    }
    readonly property string liveTitle: {
        const t = label.toplevel;
        if (!t) return "";
        try {
            if (t.wayland && t.wayland.title) return String(t.wayland.title);
        } catch (e) {}
        try {
            if (t.title) return String(t.title);
        } catch (e) {}
        return "";
    }

    // Quickshell leaves Hyprland.activeToplevel null at startup until activewindowv2 fires;
    // fall back to the one-shot hyprctl seed until the first live focus event.
    readonly property string rawClass: (label.toplevel || label.hasLiveEvent) ? label.liveClass : label.seededClass
    readonly property string rawTitle: (label.toplevel || label.hasLiveEvent) ? label.liveTitle : label.seededTitle

    function displayName(appClass, title) {
        if (!appClass && !title) return label.fallbackName;

        const cls = appClass.toLowerCase();
        if (cls) {
            const apps = DesktopEntries.applications.values;
            for (let i = 0; i < apps.length; ++i) {
                const e = apps[i];
                if (!e) continue;
                const id = String(e.id || "").toLowerCase().replace(/\.desktop$/, "");
                const sc = String(e.startupClass || "").toLowerCase();
                if (id === cls || sc === cls) {
                    if (e.name) return e.name;
                }
            }
            const clean = appClass.split(".").pop();
            if (clean) return clean.charAt(0).toUpperCase() + clean.slice(1);
        }

        const parts = title.split(/\s[-–—·]\s/);
        return (parts[parts.length - 1] || title).trim();
    }

    Process {
        id: hostProc
        command: ["sh", "-c", "cat /etc/hostname 2>/dev/null || echo Linux"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const h = text.trim();
                if (h) label.fallbackName = h;
            }
        }
    }

    Process {
        id: seedProc
        command: ["hyprctl", "activewindow", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    label.seededClass = obj["class"] || obj.initialClass || "";
                    label.seededTitle = obj.title || obj.initialTitle || "";
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            if (Hyprland.activeToplevel) label.hasLiveEvent = true;
            Hyprland.refreshToplevels();
        }
        function onRawEvent(event) {
            const n = event.name;
            if (n === "activewindow" || n === "activewindowv2") {
                label.hasLiveEvent = true;
                Hyprland.refreshToplevels();
            } else if (n === "openwindow" || n === "closewindow" || n === "windowtitle" || n === "windowtitlev2") {
                Hyprland.refreshToplevels();
            }
        }
    }

    Component.onCompleted: Hyprland.refreshToplevels()

    text: displayName(rawClass, rawTitle)
    textFormat: Text.PlainText
    color: Theme.topLeftInk
    font.family: Theme.fontFamily
    font.pixelSize: 13
    font.weight: Font.DemiBold
    elide: Text.ElideRight
    renderType: Text.QtRendering
}
