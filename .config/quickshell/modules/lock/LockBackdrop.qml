import QtQuick
import Quickshell
import "../wallpaper"

// macOS Tahoe lock backdrop: sharp current wallpaper with subtle zoom settle
// and gentle top/bottom legibility vignettes (compositor hides desktop surfaces while locked).
Item {
    id: root

    Rectangle {
        anchors.fill: parent
        color: "#0E1015"
    }

    Image {
        id: wp
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        sourceSize: Qt.size(
            Math.max(1, Math.round(width * (Screen.devicePixelRatio || 1))),
            Math.max(1, Math.round(height * (Screen.devicePixelRatio || 1)))
        )
        source: WallpaperService.current !== "" ? ("file://" + WallpaperService.current) : ""
        opacity: status === Image.Ready ? 1 : 0
        scale: 1.04

        Behavior on opacity {
            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 850; easing.type: Easing.OutCubic }
        }

        Component.onCompleted: wp.scale = 1.0
    }

    // Gentle Quickintosh-style legibility vignette keeping frosted UI legible without dulling the wallpaper.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0;  color: Qt.rgba(0, 0, 0, 0.24) }
            GradientStop { position: 0.35; color: Qt.rgba(0, 0, 0, 0.0)  }
            GradientStop { position: 0.70; color: Qt.rgba(0, 0, 0, 0.0)  }
            GradientStop { position: 1.0;  color: Qt.rgba(0, 0, 0, 0.34) }
        }
    }
}
