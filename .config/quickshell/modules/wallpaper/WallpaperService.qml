pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel

// Manages ~/Pictures/Wallpapers listing, persistence, and instant apply/cycling.
QtObject {
    id: root

    property string libraryPath: Quickshell.env("HOME") + "/Pictures/Wallpapers"
    property string current: ""
    property bool hydrated: false
    property string transition: "grow" // "grow" | "outer" | "wipe" | "wave" | "fade"
    property point transitionOrigin: Qt.point(0.5, 0.5)

    readonly property string statePath: (Quickshell.env("XDG_CACHE_HOME")
        || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/wallpaper.json"

    readonly property FolderListModel folder: FolderListModel {
        folder: "file://" + root.libraryPath
        nameFilters: ["*.png", "*.PNG", "*.jpg", "*.JPG", "*.jpeg", "*.JPEG",
                      "*.webp", "*.WEBP", "*.avif", "*.bmp"]
        showDirs: false
        showOnlyReadable: true
        caseSensitive: false
        sortField: FolderListModel.Name

        // Adopt only after Ready so rows are already sorted deterministically.
        onStatusChanged: root.adopt()
        onCountChanged: root.adopt()
    }

    function pathAt(index) {
        return index >= 0 && index < root.folder.count
            ? String(root.folder.get(index, "filePath") ?? "")
            : "";
    }

    function nameAt(index) {
        return index >= 0 && index < root.folder.count
            ? String(root.folder.get(index, "fileName") ?? "")
            : "";
    }

    function indexOf(path) {
        for (let i = 0; i < root.folder.count; i++) {
            if (String(root.folder.get(i, "filePath") ?? "") === path)
                return i;
        }
        return -1;
    }

    function apply(path, origin) {
        if (!path || path === root.current)
            return;
        root.transitionOrigin = origin ? origin : Qt.point(0.5, 0.5);
        root.current = path;
    }

    function setTransition(mode) {
        const valid = ["grow", "outer", "wipe", "wave", "fade"];
        if (!valid.includes(mode))
            return;
        root.transition = mode;
        root.writeState();
    }

    function stepApplied(delta) {
        const n = root.folder.count;
        if (n <= 0)
            return;
        const cur = Math.max(0, root.indexOf(root.current));
        const next = (cur + delta + n) % n;
        root.apply(root.pathAt(next));
    }

    function adopt() {
        if (!root.hydrated || root.folder.status !== FolderListModel.Ready)
            return;
        if (root.folder.count === 0)
            return;
        if (root.current === "" || root.indexOf(root.current) < 0)
            root.current = root.pathAt(0);
    }

    function writeState() {
        const payload = JSON.stringify({
            path: root.current,
            transition: root.transition
        }).replace(/'/g, "'\\''");
        root.stateWriter.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"" + root.statePath + "\")\" && "
            + "printf '%s' '" + payload + "' > \"" + root.statePath + "\""
        ];
        root.stateWriter.running = true;
    }

    onCurrentChanged: if (root.hydrated) root.writeState()

    readonly property Process stateLoader: Process {
        command: ["sh", "-c", "cat \"" + root.statePath + "\" 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const saved = JSON.parse(text || "{}");
                    if (typeof saved.path === "string" && saved.path.length > 0)
                        root.current = saved.path;
                    if (["grow", "outer", "wipe", "wave", "fade"].includes(saved.transition))
                        root.transition = saved.transition;
                } catch (e) {}
                root.hydrated = true;
                root.adopt();
            }
        }
        Component.onCompleted: running = true
    }

    readonly property Process stateWriter: Process {}
}
