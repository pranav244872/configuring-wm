pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// Native org.freedesktop.Notifications daemon (replaces mako/dunst/swaync).
// Plain snapshots live in `popups` (ListModel) and `history` (JS array ring);
// live Notification objects live only in `liveRefs` to prevent QQmlListModel crashes.
QtObject {
    id: root

    readonly property int maxVisible: 4
    readonly property int historyLimit: 25
    readonly property int lowDuration: 5000
    readonly property int normalDuration: 7000
    readonly property int maxDuration: 30000

    readonly property NotificationServer server: NotificationServer {
        keepOnReload: false
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        imageSupported: true
        actionsSupported: true
        actionIconsSupported: false
        inlineReplySupported: false
        persistenceSupported: false

        onNotification: (notification) => root.handle(notification)
    }

    readonly property ListModel popups: ListModel {}
    readonly property var roles: ["notifId", "app", "appIcon", "summary", "body",
                                  "image", "urgency", "expireTimeout", "timestamp"]

    property var history: []
    property var liveRefs: ({})
    property bool centerOpen: false
    property bool doNotDisturb: false
    property bool hydrating: false
    property int localSeq: 0

    readonly property string statePath: (Quickshell.env("XDG_CACHE_HOME")
        || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/notifications.json"

    readonly property Process stateLoader: Process {
        command: ["sh", "-c", "cat \"" + root.statePath + "\" 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.hydrating = true;
                try {
                    const saved = JSON.parse(text || "{}");
                    if (typeof saved.dnd === "boolean")
                        root.doNotDisturb = saved.dnd;
                } catch (e) {}
                root.hydrating = false;
            }
        }
        Component.onCompleted: running = true
    }

    readonly property Process stateWriter: Process {}
    readonly property Timer saveTimer: Timer {
        interval: 350
        onTriggered: root.writeState()
    }

    onDoNotDisturbChanged: if (!root.hydrating) root.saveTimer.restart()

    function writeState() {
        root.stateWriter.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"" + root.statePath + "\")\" && "
            + "printf '%s' '" + JSON.stringify({ dnd: root.doNotDisturb }) + "' > \"" + root.statePath + "\""
        ];
        root.stateWriter.running = true;
    }

    function toggleDnd() { root.setDnd(!root.doNotDisturb); }
    function setDnd(v) { root.doNotDisturb = !!v; }
    function toggleCenter() { root.centerOpen = !root.centerOpen; }
    function openCenter() { root.centerOpen = true; }
    function closeCenter() { root.centerOpen = false; }

    function durationFor(urgency, expireTimeout) {
        if (urgency === NotificationUrgency.Critical)
            return 0; // sticky
        const asked = Number(expireTimeout || 0);
        const requested = (isFinite(asked) && asked > 0) ? Math.round(asked) : 0;
        const floor = urgency === NotificationUrgency.Low ? root.lowDuration : root.normalDuration;
        return Math.min(root.maxDuration, Math.max(floor, requested));
    }

    readonly property var cliSenders: ["notify-send", "busctl", "gdbus"]

    function bypassesDnd(notification) {
        return root.cliSenders.indexOf(notification.appName || "") >= 0
            && notification.urgency === NotificationUrgency.Critical;
    }

    function isEphemeral(notification) {
        return !!notification.transient || root.cliSenders.indexOf(notification.appName || "") >= 0;
    }

    function snapshot(n) {
        return {
            notifId: n.id,
            app: n.appName || "",
            appIcon: n.appIcon || "",
            summary: n.summary || "",
            body: n.body || "",
            image: n.image || "",
            urgency: n.urgency,
            expireTimeout: Number(n.expireTimeout || 0),
            timestamp: Date.now()
        };
    }

    function copyRow(row) {
        if (!row)
            return null;
        return {
            notifId: row.notifId,
            app: row.app,
            appIcon: row.appIcon,
            summary: row.summary,
            body: row.body,
            image: row.image,
            urgency: row.urgency,
            expireTimeout: row.expireTimeout,
            timestamp: row.timestamp
        };
    }

    function pushHistory(entry) {
        if (!entry)
            return;
        root.history = [entry].concat(root.history).slice(0, root.historyLimit);
    }

    function handle(notification) {
        notification.tracked = true;
        const row = root.snapshot(notification);
        root.liveRefs[row.notifId] = notification;
        notification.closed.connect(() => root.forgetRef(row.notifId, notification));

        if (root.doNotDisturb && !root.bypassesDnd(notification)) {
            if (!root.isEphemeral(notification))
                root.pushHistory(row);
            root.forgetRef(row.notifId, notification);
            notification.tracked = false;
            return;
        }

        root.watch(notification, row.notifId);

        Qt.callLater(() => {
            root.dropSuperseded(row.notifId);
            root.dropDuplicates(row);
            root.trimToMax();
            root.popups.insert(0, row);
            root.refresh(notification, row.notifId);
        });
    }

    function forgetRef(notifId, notification) {
        if (root.liveRefs[notifId] === notification)
            delete root.liveRefs[notifId];
    }

    readonly property var updateSignals: [
        "summaryChanged", "bodyChanged", "appNameChanged",
        "appIconChanged", "imageChanged", "urgencyChanged", "expireTimeoutChanged"
    ]

    function watch(notification, notifId) {
        const fn = () => root.refresh(notification, notifId);
        for (let i = 0; i < root.updateSignals.length; i++) {
            const sig = notification[root.updateSignals[i]];
            if (sig && typeof sig.connect === "function")
                sig.connect(fn);
        }
    }

    function refresh(notification, notifId) {
        if (root.liveRefs[notifId] !== notification)
            return;
        let updated;
        try {
            updated = root.snapshot(notification);
        } catch (e) {
            return;
        }
        for (let i = 0; i < root.popups.count; i++) {
            const row = root.popups.get(i);
            if (!row || row.notifId !== notifId)
                continue;
            let changed = false;
            for (let r = 0; r < root.roles.length; r++) {
                const role = root.roles[r];
                if (role !== "timestamp" && row[role] !== updated[role]) {
                    changed = true;
                    break;
                }
            }
            if (!changed)
                return;
            updated.timestamp = row.timestamp;
            for (let r = 0; r < root.roles.length; r++)
                root.popups.setProperty(i, root.roles[r], updated[root.roles[r]]);
            return;
        }
    }

    function dropSuperseded(notifId) {
        for (let i = root.popups.count - 1; i >= 0; i--) {
            const row = root.popups.get(i);
            if (row && row.notifId === notifId)
                root.popups.remove(i);
        }
    }

    function dropDuplicates(row) {
        for (let i = root.popups.count - 1; i >= 0; i--) {
            const other = root.popups.get(i);
            if (!other || other.app !== row.app || other.summary !== row.summary || other.body !== row.body)
                continue;
            const ref = root.liveRefs[other.notifId];
            root.popups.remove(i);
            try {
                if (ref && ref.tracked)
                    ref.dismiss();
            } catch (e) {}
        }
    }

    function trimToMax() {
        while (root.popups.count >= root.maxVisible)
            root.archivePopup(root.popups.count - 1);
    }

    // Explicit user dismissal clears the notification completely (no history).
    function dismissPopup(index) { root.removePopup(index, false, false); }
    // Timeout and capacity overflow archive into Notification Center history.
    function expirePopup(index) { root.removePopup(index, true, true); }
    function archivePopup(index) { root.removePopup(index, false, true); }

    function removePopup(index, expired, keepHistory) {
        if (index < 0 || index >= root.popups.count)
            return;
        const entry = root.copyRow(root.popups.get(index));
        const ref = entry ? root.liveRefs[entry.notifId] : null;
        root.popups.remove(index);
        if (entry && keepHistory !== false)
            root.pushHistory(entry);
        try {
            if (ref && ref.tracked) {
                if (expired && typeof ref.expire === "function")
                    ref.expire();
                else
                    ref.dismiss();
            }
        } catch (e) {}
    }

    function dismissAll() {
        while (root.popups.count > 0)
            root.dismissPopup(0);
    }

    function dismissNewest() {
        root.dismissPopup(0);
    }

    function invokeDefault(index) {
        if (index < 0 || index >= root.popups.count)
            return;
        const row = root.popups.get(index);
        const ref = row ? root.liveRefs[row.notifId] : null;
        try {
            if (ref && ref.actions) {
                for (let i = 0; i < ref.actions.length; i++) {
                    const a = ref.actions[i];
                    if (a && a.identifier === "default") {
                        a.invoke();
                        break;
                    }
                }
            }
        } catch (e) {}
        root.removePopup(index, false);
    }

    // Shell-originated toasts (e.g. Low Battery) bypass DND intentionally.
    function post(opts) {
        const row = {
            notifId: -(++root.localSeq),
            app: opts.app || "System",
            appIcon: opts.appIcon || "",
            summary: opts.summary || "",
            body: opts.body || "",
            image: opts.image || "",
            urgency: opts.urgency !== undefined ? opts.urgency : NotificationUrgency.Normal,
            expireTimeout: Number(opts.expireTimeout || 0),
            timestamp: Date.now()
        };
        Qt.callLater(() => {
            root.trimToMax();
            root.popups.insert(0, row);
        });
        return row.notifId;
    }

    function dismissLocal(notifId) {
        for (let i = 0; i < root.popups.count; i++) {
            const row = root.popups.get(i);
            if (row && row.notifId === notifId) {
                root.dismissPopup(i);
                return;
            }
        }
    }

    function clearHistory() { root.history = []; }

    function removeHistory(notifId, timestamp) {
        root.history = root.history.filter(e => e.notifId !== notifId || e.timestamp !== timestamp);
    }
}
