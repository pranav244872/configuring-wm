import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."

// Frosted macOS Tahoe context menu for SystemTray items (supports nested submenus).
PanelWindow {
    id: root

    property bool opened: false
    property var menuHandle: null
    property int anchorX: 0
    property int anchorY: 36
    signal closeRequested()

    property var path: []

    readonly property bool showing: opened && !!menuHandle

    onShowingChanged: {
        if (showing) {
            hideAnim.stop();
            openAnim.restart();
        } else if (visible) {
            openAnim.stop();
            hideAnim.restart();
        }
    }

    onOpenedChanged: {
        if (!opened) {
            resetTimer.restart();
        } else {
            resetTimer.stop();
        }
    }

    Timer {
        id: resetTimer
        interval: 140
        onTriggered: {
            if (!root.opened) {
                root.path = [];
                while (depths.count > 1)
                    depths.remove(depths.count - 1);
            }
        }
    }

    function select(depth, row) {
        if (path[depth] === row)
            return;
        const next = path.slice(0, depth);
        if (row)
            next.push(row);
        while (depths.count > next.length + 1)
            depths.remove(depths.count - 1);
        path = next;
        if (depths.count < next.length + 1)
            depths.append({ level: next.length });
    }

    function prune(depth) {
        if (depth < path.length && !path[depth])
            select(depth, null);
    }

    visible: showing || hideAnim.running
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:tray-menu"
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }

    property real containerOpacity: 0
    property real containerScale: 0.96

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: root; property: "containerOpacity"; from: 0; to: 1; duration: Theme.fadeDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
        NumberAnimation {
            target: root; property: "containerScale"; from: 0.96; to: 1.0; duration: Theme.fadeDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
    }

    ParallelAnimation {
        id: hideAnim
        NumberAnimation { target: root; property: "containerOpacity"; to: 0; duration: 130; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "containerScale"; to: 0.96; duration: 130; easing.type: Easing.InCubic }
    }

    HyprlandFocusGrab {
        windows: [root]
        active: root.showing
        onCleared: root.closeRequested()
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.closeRequested()
    }

    ListModel {
        id: depths
        ListElement { level: 0 }
    }

    Repeater {
        id: panels
        model: depths

        delegate: Rectangle {
            id: panel
            required property int index

            readonly property var owner: index > 0 ? root.path[index - 1] : null
            readonly property var previous: owner ? owner.panelItem : null

            QsMenuOpener {
                id: opener
                menu: panel.index > 0 ? (panel.owner ? panel.owner.entry : null) : root.menuHandle
            }

            width: Math.min(Math.max(192, rows.implicitWidth + 14), 300)
            height: Math.min(root.height - root.anchorY - 12, rows.height + 12)
            x: {
                if (!previous)
                    return Math.max(8, Math.min(root.width - width - 8, root.anchorX - width / 2));
                const rightX = previous.x + previous.width - 2;
                if (rightX + width + 8 <= root.width)
                    return rightX;
                return Math.max(8, previous.x - width + 2);
            }
            y: Math.max(root.anchorY, Math.min(root.height - height - 8,
                previous ? (previous.y + owner.y - viewport.contentY) : root.anchorY))

            radius: 14
            color: Theme.panelBg
            opacity: root.containerOpacity
            scale: root.containerScale
            transformOrigin: Item.Top
            clip: true
            focus: panel.index === 0 && root.showing

            GlassRim {
                anchors.fill: parent
                radius: 14
                z: 10
            }

            Keys.onEscapePressed: root.closeRequested()

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Flickable {
                id: viewport
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                contentWidth: width
                contentHeight: rows.height
                boundsBehavior: Flickable.StopAtBounds
                onMovementStarted: root.select(panel.index, null)

                Column {
                    id: rows
                    width: viewport.width
                    spacing: 2

                    Repeater {
                        model: opener.children

                        delegate: Item {
                            id: row
                            required property var modelData
                            readonly property var entry: modelData
                            readonly property var panelItem: panel
                            readonly property bool separator: entry.isSeparator
                            readonly property bool expandable: entry.hasChildren
                            readonly property bool checked: entry.checkState === 2
                            readonly property bool selected: hit.containsMouse || root.path[panel.index] === row

                            width: rows.width
                            implicitWidth: label.implicitWidth + 24 + ((checked || expandable) ? 20 : 0)
                            height: separator ? 7 : 28

                            Component.onDestruction: {
                                if (root.path[panel.index] === row)
                                    Qt.callLater(root.prune, panel.index);
                            }

                            Rectangle {
                                visible: row.separator
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                height: 1
                                color: Theme.divider
                            }

                            Rectangle {
                                visible: !row.separator
                                anchors.fill: parent
                                radius: 8
                                color: (row.selected && hit.enabled) ? Theme.accent : "transparent"
                            }

                            Text {
                                id: label
                                visible: !row.separator
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: (row.checked || row.expandable) ? 26 : 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.separator ? "" : row.entry.text
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: !hit.enabled ? Theme.textTertiary : (row.selected ? Theme.accentInk : Theme.textPrimary)
                                renderType: Text.QtRendering
                            }

                            StatusIcons {
                                visible: !row.separator && (row.checked || row.expandable)
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12
                                height: 12
                                kind: row.expandable ? "arrowRight" : "check"
                                strokeColor: row.selected ? Theme.accentInk : Theme.textPrimary
                            }

                            Timer {
                                id: submenuDelay
                                interval: 130
                                onTriggered: if (hit.containsMouse) root.select(panel.index, row.expandable ? row : null)
                            }

                            MouseArea {
                                id: hit
                                anchors.fill: parent
                                hoverEnabled: !row.separator
                                enabled: !row.separator && row.entry.enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onEntered: submenuDelay.restart()
                                onExited: submenuDelay.stop()
                                onClicked: {
                                    submenuDelay.stop();
                                    if (row.expandable) {
                                        root.select(panel.index, row);
                                    } else {
                                        row.entry.triggered();
                                        root.closeRequested();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
