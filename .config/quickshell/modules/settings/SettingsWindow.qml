pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../topbar"

// macOS Tahoe System Settings toplevel window with live sidebar search and 5 full preference panes.
Scope {
    id: root

    property bool opened: false
    property string activeTab: "sound"
    property string searchQuery: ""

    readonly property var tabs: [
        { id: "wifi",      label: "Wi-Fi",     accent: "#0A84FF", icon: "wifi",      keywords: ["wifi", "network", "internet", "ssid", "ip", "dns", "hotspot"] },
        { id: "bluetooth", label: "Bluetooth", accent: "#0A84FF", icon: "bluetooth", keywords: ["bluetooth", "pair", "headphones", "audio", "devices", "scan"] },
        { id: "displays",  label: "Displays",  accent: "#0A84FF", icon: "display",   keywords: ["display", "monitor", "resolution", "refresh", "scale", "brightness", "night light", "hyprsunset", "lock", "dim", "sleep", "suspend", "idle"] },
        { id: "sound",     label: "Sound",     accent: "#FF375F", icon: "volume",    keywords: ["sound", "audio", "volume", "output", "input", "mic", "microphone", "speaker", "mixer", "apps"] },
        { id: "battery",   label: "Battery",   accent: "#30D158", icon: "battery",   keywords: ["battery", "power", "charge", "profile", "performance", "saver", "health", "cycles", "watt"] }
    ]

    readonly property var filteredTabs: {
        const q = root.searchQuery.trim().toLowerCase();
        if (!q)
            return root.tabs;
        return root.tabs.filter(t => {
            if (t.label.toLowerCase().includes(q))
                return true;
            for (let i = 0; i < t.keywords.length; i++) {
                if (t.keywords[i].toLowerCase().includes(q))
                    return true;
            }
            return false;
        });
    }

    onFilteredTabsChanged: {
        if (filteredTabs.length > 0 && !filteredTabs.some(t => t.id === root.activeTab))
            root.activeTab = filteredTabs[0].id;
    }

    function open() {
        openWithTab(root.activeTab);
    }

    function openTab(tab) {
        openWithTab(tab);
    }

    function normalizeTab(tab) {
        for (let i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].id === tab)
                return tab;
        }
        return "sound";
    }

    function openWithTab(tab) {
        root.activeTab = root.normalizeTab(tab);
        root.opened = true;
        win.visible = true;
    }

    function close() {
        root.opened = false;
        root.searchQuery = "";
        win.visible = false;
    }

    function toggle() {
        if (root.opened)
            close();
        else
            open();
    }

    function tabLabel(tab) {
        for (let i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].id === tab)
                return root.tabs[i].label;
        }
        return "Settings";
    }

    function sourceForTab(tab) {
        switch (tab) {
        case "wifi":      return Qt.resolvedUrl("WifiPage.qml");
        case "bluetooth": return Qt.resolvedUrl("BluetoothPage.qml");
        case "displays":  return Qt.resolvedUrl("DisplaysPage.qml");
        case "battery":   return Qt.resolvedUrl("BatteryPage.qml");
        case "sound":
        default:          return Qt.resolvedUrl("SoundPage.qml");
        }
    }

    IpcHandler {
        target: "settings"
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        function toggle(): void { root.toggle(); }
        function openTab(tab: string): void { root.openTab(tab); }
    }

    FloatingWindow {
        id: win

        title: "System Settings"
        implicitWidth: 760
        implicitHeight: 560
        minimumSize: Qt.size(640, 460)
        visible: false
        color: "transparent"

        // Sync root.opened and ProxyFloatingWindow's bWantsVisible back to false if closed externally (e.g. Hyprland Super+Q).
        onClosed: {
            if (root.opened || win.visible)
                root.close();
        }

        onVisibleChanged: {
            if (!visible && root.opened)
                root.close();
        }

        Shortcut {
            sequence: "Ctrl+F"
            context: Qt.WindowShortcut
            onActivated: searchInput.forceActiveFocus()
        }

        Shortcut {
            sequence: "Escape"
            context: Qt.WindowShortcut
            onActivated: {
                if (searchInput.text.length > 0) {
                    searchInput.text = "";
                    root.searchQuery = "";
                } else if (searchInput.activeFocus) {
                    card.forceActiveFocus();
                } else {
                    root.close();
                }
            }
        }

        Rectangle {
            id: card
            anchors.fill: parent
            readonly property int windowRadius: 16
            radius: windowRadius
            color: Qt.rgba(28 / 255, 28 / 255, 32 / 255, 0.96)
            clip: true
            focus: true

            // Left sidebar: denser frosted graphite surface with macOS traffic lights + live search.
            Rectangle {
                id: sidebar
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 214
                color: Qt.rgba(19 / 255, 20 / 255, 24 / 255, 0.90)
                topLeftRadius: card.windowRadius
                bottomLeftRadius: card.windowRadius
                topRightRadius: 0
                bottomRightRadius: 0

                Item {
                    id: sidebarHeader
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 48

                    MouseArea {
                        id: sidebarDragArea
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onPressed: win.startSystemMove()
                    }

                    Row {
                        id: trafficLights
                        z: 1
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Item {
                            id: closeButton
                            width: 12
                            height: 12

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: closeMouse.pressed ? "#D14D45" : "#FF5F57"

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 9
                                    height: 9
                                    kind: "close"
                                    strokeColor: Qt.rgba(0.32, 0.03, 0.03, 0.85)
                                    opacity: closeMouse.containsMouse ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 100 } }
                                }
                            }

                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.close()
                            }
                        }

                        Rectangle { width: 12; height: 12; radius: 6; color: Qt.rgba(1, 1, 1, 0.16) }
                        Rectangle { width: 12; height: 12; radius: 6; color: Qt.rgba(1, 1, 1, 0.16) }
                    }
                }

                // Live macOS sidebar search box
                Rectangle {
                    id: searchBox
                    anchors.top: sidebarHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    height: 28
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: searchInput.activeFocus ? Theme.accent : Qt.rgba(1, 1, 1, 0.09)
                    Behavior on border.color { ColorAnimation { duration: 110 } }

                    StatusIcons {
                        id: searchIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 13
                        kind: "search"
                        strokeColor: searchInput.activeFocus ? Theme.textPrimary : Theme.textTertiary
                    }

                    TextInput {
                        id: searchInput
                        anchors.left: searchIcon.right
                        anchors.leftMargin: 7
                        anchors.right: clearSearchBtn.visible ? clearSearchBtn.left : parent.right
                        anchors.rightMargin: 6
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        clip: true
                        text: root.searchQuery
                        onTextChanged: root.searchQuery = text
                        Keys.onReturnPressed: {
                            if (root.filteredTabs.length > 0) {
                                root.openTab(root.filteredTabs[0].id);
                                card.forceActiveFocus();
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: searchInput.text.length === 0
                            text: "Search"
                            textFormat: Text.PlainText
                            color: Theme.textTertiary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            renderType: Text.QtRendering
                        }
                    }

                    Item {
                        id: clearSearchBtn
                        visible: searchInput.text.length > 0
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: clearSearchMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                        }

                        StatusIcons {
                            anchors.centerIn: parent
                            width: 9
                            height: 9
                            kind: "close"
                            strokeColor: Theme.textSecondary
                        }

                        MouseArea {
                            id: clearSearchMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchInput.text = "";
                                root.searchQuery = "";
                                searchInput.forceActiveFocus();
                            }
                        }
                    }
                }

                Column {
                    id: tabList
                    anchors.top: searchBox.bottom
                    anchors.topMargin: 10
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 2

                    Repeater {
                        model: root.filteredTabs

                        delegate: Rectangle {
                            id: tabRow
                            required property var modelData

                            readonly property bool active: root.activeTab === modelData.id

                            width: tabList.width
                            height: 32
                            radius: 8
                            color: active ? Qt.rgba(1, 1, 1, 0.13) : (tabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                            Behavior on color {
                                ColorAnimation {
                                    duration: 120
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.effectsCurve
                                }
                            }

                            Rectangle {
                                id: tabBadge
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                radius: 5
                                color: tabRow.modelData.accent || "#0A84FF"

                                StatusIcons {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    kind: tabRow.modelData.icon
                                    level: 1.0
                                    strokeColor: "#FFFFFF"
                                }
                            }

                            Text {
                                anchors.left: tabBadge.right
                                anchors.leftMargin: 9
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabRow.modelData.label
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: tabRow.active ? "#FFFFFF" : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: tabRow.active ? Font.DemiBold : Font.Medium
                                renderType: Text.QtRendering
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openTab(tabRow.modelData.id)
                            }
                        }
                    }

                    Text {
                        visible: root.filteredTabs.length === 0
                        width: parent.width
                        height: 44
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: "No matches"
                        textFormat: Text.PlainText
                        color: Theme.textTertiary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: Qt.rgba(1, 1, 1, 0.08)
                }
            }

            // Fixed right-pane toolbar: title stays pinned while page scrolls.
            Rectangle {
                id: paneToolbar
                anchors.left: sidebar.right
                anchors.right: parent.right
                anchors.top: parent.top
                height: 48
                color: "transparent"

                MouseArea {
                    id: toolbarDragArea
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: win.startSystemMove()
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 24
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tabLabel(root.activeTab)
                    textFormat: Text.PlainText
                    color: Theme.textPrimary
                    font.family: Theme.fontDisplay
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    renderType: Text.QtRendering
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.08)
                    opacity: pane.contentY > 2 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 110 } }
                }
            }

            // Right content pane: mounted ONLY while SettingsWindow is open so idle CPU stays zero.
            Flickable {
                id: pane
                anchors.left: sidebar.right
                anchors.right: parent.right
                anchors.top: paneToolbar.bottom
                anchors.bottom: parent.bottom
                contentWidth: width
                contentHeight: Math.max(height, contentColumn.implicitHeight + 48)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: contentColumn
                    x: 24
                    y: 24
                    width: Math.max(0, pane.width - 48)
                    spacing: 16

                    Loader {
                        id: pageLoader
                        active: root.opened
                        width: parent.width
                        height: item ? item.implicitHeight : 0
                        source: root.opened ? root.sourceForTab(root.activeTab) : ""
                        onLoaded: pane.contentY = 0
                    }
                }
            }

            GlassRim {
                anchors.fill: parent
                radius: card.windowRadius
                z: 20
            }
        }
    }
}
