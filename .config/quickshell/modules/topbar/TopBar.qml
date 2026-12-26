import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

Scope {
    id: root

    property bool menuOpen: false
    property var menuScreen: Quickshell.screens[0]

    property bool controlsOpen: false
    property var controlsScreen: Quickshell.screens[0]

    property bool trayMenuOpen: false
    property var trayMenuHandle: null
    property int trayMenuAnchorX: 0
    property var trayMenuScreen: Quickshell.screens[0]

    IpcHandler {
        target: "caffeine"
        function toggle(): void { Caffeine.toggle(); }
        function enable(): void { Caffeine.setEnabled(true); }
        function disable(): void { Caffeine.setEnabled(false); }
        function state(): bool { return Caffeine.enabled; }
    }

    IpcHandler {
        target: "topbar"
        function toggleMenu(): void { root.toggleMenu(root.menuScreen); }
        function closeMenu(): void { root.menuOpen = false; }
    }

    property bool trayExpanded: false

    IpcHandler {
        target: "status"
        function toggleControls(): void { root.toggleControls(root.controlsScreen); }
        function closeControls(): void { root.controlsOpen = false; }
        function openWifi(): void {
            root.menuOpen = false;
            root.trayMenuOpen = false;
            root.controlsScreen = Quickshell.screens[0];
            root.controlsOpen = true;
            controlsMenu.switchPage("wifi");
        }
        function openOutputs(): void {
            root.menuOpen = false;
            root.trayMenuOpen = false;
            root.controlsScreen = Quickshell.screens[0];
            root.controlsOpen = true;
            controlsMenu.switchPage("outputs");
        }
        function toggleTray(): void { root.trayExpanded = !root.trayExpanded; }
        function toggleNightLight(): void { controlsMenu.toggleNightLight(); }
        function refreshBrightness(): void { controlsMenu.refreshBrightness(); }
    }

    function toggleMenu(scr) {
        controlsOpen = false;
        trayMenuOpen = false;
        if (root.menuOpen && root.menuScreen === scr) {
            root.menuOpen = false;
        } else {
            root.menuScreen = scr;
            root.menuOpen = true;
        }
    }

    function toggleControls(scr) {
        toggleControlPage(scr, "main");
    }

    function toggleControlPage(scr, pageName) {
        menuOpen = false;
        trayMenuOpen = false;
        if (root.controlsOpen && root.controlsScreen === scr && controlsMenu.page === pageName) {
            root.controlsOpen = false;
        } else {
            controlsMenu.targetInitialPage = pageName;
            root.controlsScreen = scr;
            if (root.controlsOpen)
                controlsMenu.switchPage(pageName);
            else
                root.controlsOpen = true;
        }
    }

    function openTrayMenu(handle, anchorX, scr) {
        menuOpen = false;
        controlsOpen = false;
        if (root.trayMenuOpen && root.trayMenuHandle === handle) {
            root.trayMenuOpen = false;
        } else {
            root.trayMenuHandle = handle;
            root.trayMenuAnchorX = anchorX;
            root.trayMenuScreen = scr;
            root.trayMenuOpen = true;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData

            anchors { top: true; left: true; right: true }
            implicitHeight: 32
            exclusiveZone: 32
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell:topbar"

            // External Wayland idle inhibitor (IdleService also disables its own monitors directly).
            IdleInhibitor {
                enabled: Caffeine.enabled
                window: bar
            }

            // Symmetric macOS menubar (32px height, 14px left/right margins; center owned by DynamicIsland).
            Item {
                anchors.fill: parent

                // Left zone: Linux logo (session menu) + bold active app name.
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Item {
                        id: logoBtn
                        width: 34
                        height: 24

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width
                            height: parent.height
                            radius: height / 2
                            color: Theme.topLeftCapsule
                            opacity: (root.menuOpen && root.menuScreen === bar.modelData) ? 1 : (logoMouse.containsMouse ? 0.55 : 0)
                            Behavior on opacity { NumberAnimation { duration: 115 } }
                        }

                        Image {
                            id: tux
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            source: Qt.resolvedUrl("../../assets/linux-logo.png")
                            sourceSize: Qt.size(64, 64)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            visible: false
                        }

                        MultiEffect {
                            anchors.fill: tux
                            source: tux
                            brightness: Theme.topLeftIsLight ? 0.09 : 0.98
                            opacity: 0.95
                        }

                        MouseArea {
                            id: logoMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleMenu(bar.modelData)
                        }
                    }

                    ActiveApp {
                        height: 24
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 4
                        width: Math.min(implicitWidth + 8, Math.max(120, bar.width * 0.30))
                    }
                }

                // Right zone: collapsible system tray, Control Center toggle icon, date & time.
                Row {
                    id: rightZone
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    SystemTray {
                        anchors.verticalCenter: parent.verticalCenter
                        hostScreen: bar.modelData
                        expanded: root.trayExpanded
                        onToggleRequested: root.trayExpanded = !root.trayExpanded
                        onMenuRequested: (handle, anchorX, scr) => root.openTrayMenu(handle, anchorX, scr)
                    }

                    Item {
                        width: 28
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Theme.topRightCapsule
                            opacity: (root.controlsOpen && root.controlsScreen === bar.modelData) ? 1 : (ccIconMa.containsMouse ? 0.55 : 0)
                            Behavior on opacity { NumberAnimation { duration: 115 } }
                        }

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            kind: "controlCenter"
                            strokeColor: Theme.topRightInk
                        }

                        MouseArea {
                            id: ccIconMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleControls(bar.modelData)
                        }
                    }

                    Clock {
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }

    SessionMenu {
        screen: root.menuScreen
        opened: root.menuOpen
        anchorX: 10
        anchorY: 36
        onCloseRequested: root.menuOpen = false
    }

    ControlsMenu {
        id: controlsMenu
        screen: root.controlsScreen
        opened: root.controlsOpen
        anchorRightMargin: 10
        anchorY: 36
        onCloseRequested: root.controlsOpen = false
    }

    TrayMenu {
        screen: root.trayMenuScreen
        opened: root.trayMenuOpen
        menuHandle: root.trayMenuHandle
        anchorX: root.trayMenuAnchorX
        anchorY: 36
        onCloseRequested: root.trayMenuOpen = false
    }
}
