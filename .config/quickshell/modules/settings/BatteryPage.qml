pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import ".."
import "../topbar"
import "../power"

// macOS Tahoe Battery & Power preference pane (sysfs + upower + optional powerprofilesctl).
Item {
    id: root
    property bool initialLoading: true

    width: parent ? parent.width : 0
    implicitHeight: content.implicitHeight

    property bool batteryPresent: false
    property int capacity: 0
    property string status: "Unknown"
    property real powerWatts: 0
    property real energyFullWh: 0
    property real energyDesignWh: 0
    property int healthPct: 0
    property int cycleCount: -1
    property string timeRemaining: ""

    property bool profilesAvailable: false
    property string activeProfile: ""
    property var availableProfiles: []
    property bool switchingProfile: false

    readonly property string _batScript: [
        "import glob, json, os, re, shutil, subprocess",
        "out = {'present': False, 'profilesAvailable': False, 'availableProfiles': [], 'activeProfile': ''}",
        "bats = sorted(glob.glob('/sys/class/power_supply/BAT*'))",
        "def read_s(p):",
        "    try: return open(p).read().strip()",
        "    except Exception: return ''",
        "def read_f(p):",
        "    try: return float(open(p).read().strip())",
        "    except Exception: return 0.0",
        "if bats:",
        "    b = bats[0]",
        "    out['present'] = True",
        "    out['capacity'] = int(read_f(os.path.join(b, 'capacity')))",
        "    out['status'] = read_s(os.path.join(b, 'status')) or 'Unknown'",
        "    out['powerWatts'] = round(read_f(os.path.join(b, 'power_now')) / 1e6, 1)",
        "    ef = read_f(os.path.join(b, 'energy_full')) / 1e6",
        "    ed = read_f(os.path.join(b, 'energy_full_design')) / 1e6",
        "    if ef <= 0:",
        "        v = read_f(os.path.join(b, 'voltage_now')) / 1e6 or 1.0",
        "        ef = (read_f(os.path.join(b, 'charge_full')) / 1e6) * v",
        "        ed = (read_f(os.path.join(b, 'charge_full_design')) / 1e6) * v",
        "    out['energyFullWh'] = round(ef, 1)",
        "    out['energyDesignWh'] = round(ed, 1)",
        "    out['healthPct'] = int(round((ef / ed) * 100)) if ed > 0 else 0",
        "    cc = read_s(os.path.join(b, 'cycle_count'))",
        "    out['cycleCount'] = int(cc) if cc.isdigit() else -1",
        "    up = subprocess.run(['upower', '-i', '/org/freedesktop/UPower/devices/battery_' + os.path.basename(b)], capture_output=True, text=True, check=False).stdout",
        "    for line in up.splitlines():",
        "        s = line.strip()",
        "        if s.startswith('time to empty:') or s.startswith('time to full:'):",
        "            out['timeRemaining'] = s.split(':', 1)[1].strip()",
        "            break",
        "if shutil.which('powerprofilesctl'):",
        "    r_list = subprocess.run(['powerprofilesctl', 'list'], capture_output=True, text=True, check=False)",
        "    r_get = subprocess.run(['powerprofilesctl', 'get'], capture_output=True, text=True, check=False)",
        "    if r_list.returncode == 0 and r_get.returncode == 0:",
        "        profs = []",
        "        for line in r_list.stdout.splitlines():",
        "            m = re.match(r'^[\\s*]*(power-saver|balanced|performance):', line)",
        "            if m: profs.append(m.group(1))",
        "        out['profilesAvailable'] = len(profs) > 0",
        "        out['availableProfiles'] = profs",
        "        out['activeProfile'] = r_get.stdout.strip()",
        "print(json.dumps(out))"
    ].join("\n")

    readonly property color barColor: {
        if (root.status === "Charging" || root.status === "Full") return "#30D158";
        if (root.capacity <= 10) return "#FF453A";
        if (root.capacity <= 20) return "#FF9F0A";
        return "#30D158";
    }

    function refreshAll() {
        if (!probeProc.running)
            probeProc.running = true;
    }

    function setPowerProfile(prof) {
        if (!root.profilesAvailable || root.switchingProfile) return;
        root.switchingProfile = true;
        profileSetProc.command = ["powerprofilesctl", "set", prof];
        profileSetProc.running = true;
    }

    Component.onCompleted: refreshAll()
    Component.onDestruction: pollTimer.stop()

    Timer {
        id: pollTimer
        interval: 5000
        repeat: true
        running: root.visible
        onTriggered: root.refreshAll()
    }

    Process {
        id: probeProc
        onExited: root.initialLoading = false
        command: ["python3", "-c", root._batScript]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim() || "{}");
                    root.batteryPresent = !!d.present;
                    root.capacity = d.capacity || 0;
                    root.status = d.status || "Unknown";
                    root.powerWatts = d.powerWatts || 0;
                    root.energyFullWh = d.energyFullWh || 0;
                    root.energyDesignWh = d.energyDesignWh || 0;
                    root.healthPct = d.healthPct || 0;
                    root.cycleCount = (d.cycleCount !== undefined) ? d.cycleCount : -1;
                    root.timeRemaining = d.timeRemaining || "";
                    root.profilesAvailable = !!d.profilesAvailable;
                    root.availableProfiles = Array.isArray(d.availableProfiles) ? d.availableProfiles : [];
                    root.activeProfile = d.activeProfile || "";
                } catch (e) {}
            }
        }
    }

    Process {
        id: profileSetProc
        onExited: {
            root.switchingProfile = false;
            root.refreshAll();
        }
    }

    Column {
        id: content
        width: parent.width
        spacing: 14

        // ---------------- BATTERY HERO CARD ----------------
        SettingsCard {
            tint: root.batteryPresent ? root.barColor : "transparent"
            spacing: 12

            // Fallback when no battery exists
            Item {
                visible: !root.batteryPresent
                width: parent.width
                height: 44

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: "Desktop / AC Power"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        renderType: Text.QtRendering
                    }

                    Text {
                        text: "No battery detected in this machine"
                        textFormat: Text.PlainText
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }
                }
            }

            Column {
                visible: root.batteryPresent
                width: parent.width
                spacing: 12

                Item {
                    width: parent.width
                    height: 52

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        BatteryGauge {
                            id: gauge
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52
                            height: 52
                            ink: Theme.textPrimary
                            lightBackground: false
                            level: BatteryWatch.present ? BatteryWatch.level : root.capacity
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: gauge.level + "%"
                            textFormat: Text.PlainText
                            color: Theme.textPrimary
                            font.family: Theme.fontDisplay
                            font.pixelSize: 32
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.QtRendering
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: BatteryWatch.present ? gauge.status : root.status
                                textFormat: Text.PlainText
                                color: root.barColor
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }

                            Text {
                                text: {
                                    const parts = [];
                                    if (root.timeRemaining) parts.push(root.timeRemaining);
                                    parts.push(root.powerWatts > 0 ? (root.powerWatts.toFixed(1) + " W") : "AC / Idle");
                                    return parts.join(" • ");
                                }
                                textFormat: Text.PlainText
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.features: ({ "tnum": 1 })
                                renderType: Text.QtRendering
                            }
                        }
                    }
                }

                // Charge bar
                Rectangle {
                    width: parent.width
                    height: 8
                    radius: 4
                    color: Qt.rgba(1, 1, 1, 0.12)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(8, Math.min(parent.width, parent.width * (gauge.level / 100)))
                        radius: 5
                        color: root.barColor
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                }
            }
        }

        // ---------------- POWER MODE CARD ----------------
        SettingsCard {
            spacing: 10

            SettingsSectionHeader {
                title: "Power Mode"
            }

            Row {
                visible: root.profilesAvailable
                width: parent.width
                spacing: 8

                Repeater {
                    model: [
                        { id: "power-saver", label: "Low Power",        desc: "Save energy" },
                        { id: "balanced",    label: "Balanced",         desc: "Automatic"   },
                        { id: "performance", label: "High Performance", desc: "Max speed"   }
                    ].filter(p => root.availableProfiles.indexOf(p.id) >= 0)

                    delegate: Rectangle {
                        id: profCard
                        required property var modelData
                        readonly property bool active: root.activeProfile === modelData.id

                        width: (parent.width - (Math.max(1, root.availableProfiles.length) - 1) * 8)
                            / Math.max(1, root.availableProfiles.length)
                        height: 82
                        radius: 11
                        color: active
                            ? Theme.accent
                            : (profMa.containsMouse ? Theme.hoverBgStrong : Theme.badgeBg)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            StatusIcons {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 25
                                height: 25
                                kind: profCard.modelData.id
                                strokeColor: profCard.active ? Theme.accentInk : Theme.textPrimary
                            }
                            Item { width: 1; height: 2 }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: profCard.width < 126 && profCard.modelData.id === "performance" ? "Performance" : profCard.modelData.label
                                textFormat: Text.PlainText
                                color: profCard.active ? Theme.accentInk : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                renderType: Text.QtRendering
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: profCard.modelData.desc
                                textFormat: Text.PlainText
                                color: profCard.active
                                    ? Qt.rgba(Theme.accentInk.r, Theme.accentInk.g, Theme.accentInk.b, 0.78)
                                    : Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                renderType: Text.QtRendering
                            }
                        }

                        MouseArea {
                            id: profMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setPowerProfile(profCard.modelData.id)
                        }
                    }
                }
            }

            Text {
                visible: !root.profilesAvailable
                width: parent.width
                wrapMode: Text.Wrap
                text: "Power profiles unavailable (powerprofilesctl / power-profiles-daemon not installed)."
                textFormat: Text.PlainText
                color: Theme.textTertiary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                renderType: Text.QtRendering
            }
        }

        // ---------------- BATTERY HEALTH & DETAILS ----------------
        SettingsCard {
            spacing: 10

            SettingsSectionHeader {
                title: "Battery Health & Details"
            }

            Column {
                width: parent.width
                spacing: 8

                Item {
                    visible: root.batteryPresent
                    width: parent.width
                    height: 22

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Battery Health"
                        textFormat: Text.PlainText
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.healthPct > 0
                            ? (root.healthPct + "%  (" + (root.healthPct >= 80 ? "Normal" : "Service Recommended") + ")")
                            : "—"
                        textFormat: Text.PlainText
                        color: root.healthPct > 0 && root.healthPct < 80 ? Theme.amber : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        renderType: Text.QtRendering
                    }
                }

                Item {
                    visible: root.batteryPresent
                    width: parent.width
                    height: 22

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Cycle Count"
                        textFormat: Text.PlainText
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.cycleCount >= 0 ? String(root.cycleCount) : "—"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        renderType: Text.QtRendering
                    }
                }

                Item {
                    visible: root.batteryPresent
                    width: parent.width
                    height: 22

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Full / Design Capacity"
                        textFormat: Text.PlainText
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        renderType: Text.QtRendering
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.energyDesignWh > 0
                            ? (root.energyFullWh.toFixed(1) + " / " + root.energyDesignWh.toFixed(1) + " Wh")
                            : "—"
                        textFormat: Text.PlainText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        renderType: Text.QtRendering
                    }
                }
            }
        }
    }
}
