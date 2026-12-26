pragma Singleton
import QtQuick

// Lightweight shared UI state between Control Center, OSD, and System Settings.
QtObject {
    property bool controlsOpen: false
    property bool draggingVolume: false
    property bool draggingBrightness: false
    property string activeOutputLabel: ""

    property bool nightEnabled: false
    property int nightTemp: 4500
    signal nightLightSetRequested(bool enabled, int temp)
}
