import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import ".."

// Expandable macOS tray with a left toggle chevron (à la Quickintosh) that opens tray icons inline.
Item {
    id: root

    property var hostScreen: null
    property bool expanded: false

    signal toggleRequested()
    signal menuRequested(var menuHandle, int anchorX, var screen)
    signal tipRequested(string text, int anchorX, var screen)
    signal tipCleared()

    readonly property var liveItems: SystemTray.items.values.filter(item => item.status !== Status.Passive)

    implicitWidth: row.implicitWidth
    implicitHeight: 24

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        // Left button to expand/collapse the system tray.
        Item {
            id: toggleBtn
            width: 24
            height: 24
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.topRightCapsule
                opacity: root.expanded ? 1 : (toggleMa.containsMouse ? 0.55 : 0)
                Behavior on opacity { NumberAnimation { duration: 115 } }
            }

            StatusIcons {
                anchors.centerIn: parent
                width: 14
                height: 14
                kind: "chevron"
                strokeColor: Theme.topRightInk
                opacity: root.liveItems.length > 0 || root.expanded ? 0.95 : 0.72
                rotation: root.expanded ? 180 : 0
                Behavior on rotation {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                id: toggleMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    const pos = toggleBtn.mapToItem(null, toggleBtn.width / 2, 0);
                    root.tipRequested(root.expanded ? "Hide Tray Icons" : "Show Tray Icons", Math.round(pos.x), root.hostScreen);
                }
                onExited: root.tipCleared()
                onPressed: root.tipCleared()
                onClicked: {
                    root.tipCleared();
                    root.toggleRequested();
                }
            }
        }

        // Collapsible tray icons container sliding open to the right of the left toggle button.
        Item {
            id: trayClip
            clip: true
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.expanded ? trayContent.implicitWidth : 0

            Behavior on implicitWidth {
                NumberAnimation {
                    duration: 200
                    easing.type: Easing.OutCubic
                }
            }

            Row {
                id: trayContent
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                leftPadding: 2
                rightPadding: 2

                Text {
                    visible: root.liveItems.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Empty"
                    textFormat: Text.PlainText
                    color: Theme.topRightInkMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                    leftPadding: 4
                    rightPadding: 4
                }

                Repeater {
                    model: ScriptModel {
                        values: root.liveItems
                    }

                    delegate: Item {
                        id: traySlot
                        required property var modelData
                        width: 24
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Theme.topRightCapsule
                            opacity: itemMa.containsMouse ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 100 } }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: traySlot.modelData.icon
                        }

                        MouseArea {
                            id: itemMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                            onEntered: {
                                const tip = traySlot.modelData.tooltipTitle || traySlot.modelData.title || traySlot.modelData.id || "";
                                if (tip !== "") {
                                    const pos = traySlot.mapToItem(null, traySlot.width / 2, 0);
                                    root.tipRequested(tip, Math.round(pos.x), root.hostScreen);
                                }
                            }
                            onExited: root.tipCleared()
                            onPressed: root.tipCleared()

                            onClicked: (event) => {
                                const item = traySlot.modelData;
                                const pos = traySlot.mapToItem(null, traySlot.width / 2, 0);
                                if (event.button === Qt.LeftButton) {
                                    if (item.onlyMenu && item.hasMenu)
                                        root.menuRequested(item.menu, Math.round(pos.x), root.hostScreen);
                                    else
                                        item.activate();
                                } else if (event.button === Qt.RightButton) {
                                    if (item.hasMenu)
                                        root.menuRequested(item.menu, Math.round(pos.x), root.hostScreen);
                                    else
                                        item.activate();
                                } else {
                                    item.secondaryActivate();
                                }
                            }

                            onWheel: (event) => {
                                traySlot.modelData.scroll(event.angleDelta.y > 0 ? 1 : -1, false);
                            }
                        }
                    }
                }
            }
        }
    }
}
