import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."

PanelWindow {
    id: menuWin

    property bool opened: false
    property int anchorX: 10
    property int anchorY: 36
    signal closeRequested()

    readonly property var actions: [
        { kind: "lock",     label: "Lock Screen", cmd: ["qs", "ipc", "call", "lock", "lock"],    dividerAfter: false },
        { kind: "suspend",  label: "Sleep",       cmd: ["qs", "ipc", "call", "lock", "suspend"], dividerAfter: true  },
        { kind: "reboot",   label: "Restart",     cmd: ["systemctl", "reboot"],                  dividerAfter: false },
        { kind: "shutdown", label: "Shut Down",   cmd: ["systemctl", "poweroff"],                dividerAfter: true  },
        { kind: "logout",   label: "Log Out",     cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"], dividerAfter: false }
    ]

    function trigger(cmd) {
        menuWin.closeRequested();
        Quickshell.execDetached(cmd);
    }

    onOpenedChanged: {
        if (opened) {
            hideAnim.stop();
            openAnim.restart();
        } else if (visible) {
            openAnim.stop();
            hideAnim.restart();
        }
    }

    visible: opened || hideAnim.running
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:session-menu"
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    implicitWidth: 192
    implicitHeight: menuCol.implicitHeight + 12
    mask: Region { item: card }
    BackgroundEffect.blurRegion: Region { item: card; radius: 14 }
    anchors { top: true; left: true }
    margins { top: anchorY; left: anchorX }

    HyprlandFocusGrab {
        windows: [menuWin]
        active: menuWin.opened
        onCleared: menuWin.closeRequested()
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: card; property: "opacity"; from: 0; to: 1; duration: Theme.fadeDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
        NumberAnimation {
            target: card; property: "scale"; from: 0.96; to: 1.0; duration: Theme.fadeDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
        NumberAnimation {
            target: card; property: "y"; from: -4; to: 0; duration: Theme.fadeDuration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.effectsCurve
        }
    }

    ParallelAnimation {
        id: hideAnim
        NumberAnimation { target: card; property: "opacity"; to: 0; duration: 130; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "scale"; to: 0.96; duration: 130; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "y"; to: -4; duration: 130; easing.type: Easing.InCubic }
    }

    Rectangle {
        id: card
        anchors.left: parent.left
        anchors.right: parent.right
        y: 0
        height: menuCol.implicitHeight + 12
        radius: 14
        color: Theme.panelBg
        opacity: 0
        transformOrigin: Item.TopLeft
        clip: true
        focus: menuWin.opened

        GlassRim {
            anchors.fill: parent
            radius: 14
            z: 10
        }

        Keys.onEscapePressed: menuWin.closeRequested()

        Column {
            id: menuCol
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 2

            Repeater {
                model: menuWin.actions
                delegate: Column {
                    id: entryCol
                    required property var modelData
                    width: menuCol.width
                    spacing: 2

                    Rectangle {
                        id: rowRect
                        width: parent.width
                        height: 28
                        radius: 8
                        color: rowMouse.containsMouse ? Theme.accent : "transparent"

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Item {
                                width: 14
                                height: 18
                                PowerIcon {
                                    anchors.centerIn: parent
                                    kind: entryCol.modelData.kind
                                    strokeColor: rowMouse.containsMouse ? Theme.accentInk : Theme.textPrimary
                                }
                            }

                            Text {
                                height: 18
                                verticalAlignment: Text.AlignVCenter
                                text: entryCol.modelData.label
                                textFormat: Text.PlainText
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: rowMouse.containsMouse ? Theme.accentInk : Theme.textPrimary
                                renderType: Text.QtRendering
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: menuWin.trigger(entryCol.modelData.cmd)
                        }
                    }

                    Item {
                        visible: entryCol.modelData.dividerAfter
                        width: parent.width
                        height: 9

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            height: 1
                            color: Theme.divider
                        }
                    }
                }
            }
        }
    }
}
