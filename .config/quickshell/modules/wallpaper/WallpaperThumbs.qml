pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Cached 448x252 JPEG thumbnails built with ffmpeg so browsing stays instant on HDD.
QtObject {
    id: root

    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME")
        || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/wallpaper-thumbs"
    readonly property int thumbWidth: 448
    readonly property int thumbHeight: 252

    property var thumbs: ({})
    property bool generating: false
    property bool pending: false

    readonly property string script:
        'd="$1"; o="$2"; mkdir -p "$o"; ' +
        'for f in "$d"/*; do ' +
        '  [ -f "$f" ] || continue; ' +
        '  case "$f" in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG|*.webp|*.WEBP|*.avif|*.bmp) ;; *) continue ;; esac; ' +
        '  h=$(printf "%s" "$f" | md5sum | cut -d" " -f1); ' +
        '  t="$o/$h.jpg"; ' +
        '  if [ ! -f "$t" ] || [ "$f" -nt "$t" ]; then ' +
        '    ffmpeg -loglevel error -y -i "$f" -vf "scale=' + root.thumbWidth + ':' + root.thumbHeight +
        ':force_original_aspect_ratio=increase,crop=' + root.thumbWidth + ':' + root.thumbHeight + '" ' +
        '      -frames:v 1 -q:v 6 "$t.tmp.jpg" && mv "$t.tmp.jpg" "$t" || rm -f "$t.tmp.jpg"; ' +
        '  fi; ' +
        '  [ -f "$t" ] && printf "%s\\t%s\\n" "$f" "$t"; ' +
        'done'

    readonly property Process generator: Process {
        command: ["sh", "-c", root.script, "sh", WallpaperService.libraryPath, root.cacheDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = String(text || "").split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const tab = lines[i].indexOf("\t");
                    if (tab > 0)
                        map[lines[i].slice(0, tab)] = lines[i].slice(tab + 1);
                }
                root.thumbs = map;
            }
        }
        onExited: {
            root.generating = false;
            if (root.pending) {
                root.pending = false;
                root.refresh();
            }
        }
        Component.onCompleted: root.refresh()
    }

    readonly property Connections libraryWatch: Connections {
        target: WallpaperService.folder
        function onCountChanged() { root.refresh(); }
    }

    function refresh() {
        if (root.generating) {
            root.pending = true;
            return;
        }
        root.generating = true;
        root.generator.running = true;
    }

    function pathFor(sourcePath) {
        const thumb = root.thumbs[String(sourcePath)];
        return thumb ? String(thumb) : "";
    }
}
