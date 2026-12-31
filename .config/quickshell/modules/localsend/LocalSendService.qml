pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../notifications"

// Manual-start LocalGo (LocalSend v2.2) daemon controller & IPC/SSE client.
// Never enables auto-accept and keeps clipboard text auto-copy enabled.
Scope {
    id: root

    property bool windowVisible: false

    readonly property string socketPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/localgo/ipc.sock"
    readonly property string historyPath: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/localgo/history.jsonl"
    property string downloadDir: Quickshell.env("HOME") + "/Downloads"

    property bool running: false
    property bool starting: false
    property bool stopping: false
    property bool scanning: false
    property bool picking: false

    property string alias: ""
    property int port: 53317
    property string protocol: "https"
    property string version: ""
    property string statusError: ""
    property string bannerToast: ""

    property var devices: []
    property var pending: []
    property var transfers: []
    property var history: []

    property int _probeTries: 0
    property int _nextTransferId: 1
    property var _discoveredCache: []
    property var _ipcDevicesCache: []
    property string _sendTargetAlias: ""
    property string _sendTargetIp: ""
    property bool _sendClipboardMode: false
    property var _sendFiles: []
    property string _activeTransferId: ""
    property bool _sendSawError: false
    property string _sendLastError: ""
    property bool _sendSawDone: false

    function formatBytes(bytes) {
        const b = Number(bytes) || 0;
        if (b < 1024) return b + " B";
        if (b < 1024 * 1024) return (b / 1024).toFixed(b < 10240 ? 1 : 0) + " KB";
        if (b < 1024 * 1024 * 1024) return (b / (1024 * 1024)).toFixed(1) + " MB";
        return (b / (1024 * 1024 * 1024)).toFixed(2) + " GB";
    }

    function formatRel(ts) {
        if (!ts) return "";
        const ms = (typeof ts === "number") ? ts : Date.parse(String(ts));
        if (isNaN(ms)) return "";
        const diff = Math.max(0, Math.round((ClockService.nowMs - ms) / 1000));
        if (diff < 60) return "now";
        if (diff < 3600) return Math.floor(diff / 60) + "m ago";
        if (diff < 86400) return Qt.formatDateTime(new Date(ms), "HH:mm");
        return Qt.formatDateTime(new Date(ms), "MMM d");
    }

    function showToast(msg) {
        root.bannerToast = msg;
        toastTimer.restart();
    }

    function openFolder(path) {
        const target = (path && path.length > 0) ? path : root.downloadDir;
        Quickshell.execDetached(["xdg-open", target]);
    }

    function _deviceKey(d) {
        return ((d.alias || "") + "|" + (d.ip || "")).toLowerCase();
    }

    function _mergeDevices() {
        const byKey = {};
        const list = [];
        const addList = (arr) => {
            if (!Array.isArray(arr)) return;
            for (let i = 0; i < arr.length; i++) {
                const raw = arr[i];
                if (!raw) continue;
                const ip = raw.ip || raw.address || "";
                const al = raw.alias || raw.name || ip || "Device";
                const item = {
                    alias: al,
                    ip: ip,
                    port: raw.port || 53317,
                    protocol: raw.protocol || "https",
                    deviceType: (raw.deviceType || raw.device_type || raw.type || "desktop").toLowerCase(),
                    deviceModel: raw.deviceModel || raw.device_model || raw.model || "",
                    available: raw.available !== false
                };
                const key = _deviceKey(item);
                if (byKey[key] === undefined) {
                    byKey[key] = list.length;
                    list.push(item);
                } else {
                    const prev = list[byKey[key]];
                    list[byKey[key]] = {
                        alias: item.alias || prev.alias,
                        ip: item.ip || prev.ip,
                        port: item.port || prev.port,
                        protocol: item.protocol || prev.protocol,
                        deviceType: item.deviceType || prev.deviceType,
                        deviceModel: item.deviceModel || prev.deviceModel,
                        available: raw.available !== undefined ? raw.available : prev.available
                    };
                }
            }
        };
        addList(root._ipcDevicesCache);
        addList(root._discoveredCache);
        list.sort((a, b) => {
            if (a.available !== b.available) return a.available ? -1 : 1;
            return a.alias.localeCompare(b.alias);
        });
        root.devices = list;
    }

    function _upsertTransfer(idKey, patch) {
        const next = root.transfers.slice();
        let idx = -1;
        for (let i = 0; i < next.length; i++) {
            if (next[i].id === idKey) { idx = i; break; }
        }
        if (idx === -1) {
            const base = {
                id: idKey,
                direction: patch.direction || "out",
                peer: patch.peer || "Device",
                label: patch.label || "Transfer",
                progress: 0,
                bytesDone: 0,
                totalBytes: 0,
                status: "waiting",
                error: "",
                ts: Date.now()
            };
            for (const k in patch) base[k] = patch[k];
            next.unshift(base);
            if (next.length > 25) next.length = 25;
            root.transfers = next;
            return 0;
        }
        const updated = Object.assign({}, next[idx], patch);
        next[idx] = updated;
        root.transfers = next;
        return idx;
    }

    function clearFinishedTransfers() {
        root.transfers = root.transfers.filter(t => t.status === "waiting" || t.status === "active");
    }

    function probeStatus() {
        if (statusProc.running) return;
        statusProc.command = [
            "curl", "-sS", "--max-time", "2",
            "--unix-socket", root.socketPath,
            "http://localhost/v1/status"
        ];
        statusProc.running = true;
    }

    function fetchDevices() {
        if (!root.running || devicesProc.running) return;
        devicesProc.command = [
            "curl", "-sS", "--max-time", "2",
            "--unix-socket", root.socketPath,
            "http://localhost/v1/devices"
        ];
        devicesProc.running = true;
    }

    function fetchPending() {
        if (!root.running || pendingProc.running) return;
        pendingProc.command = [
            "curl", "-sS", "--max-time", "2",
            "--unix-socket", root.socketPath,
            "http://localhost/v1/pending"
        ];
        pendingProc.running = true;
    }

    function loadHistory() {
        if (historyProc.running) return;
        historyProc.command = [
            "python3", "-c",
            "import json, os, sys\n" +
            "p = sys.argv[1]\n" +
            "if not os.path.exists(p): print('[]'); sys.exit(0)\n" +
            "rows = []\n" +
            "with open(p, 'r', errors='replace') as f:\n" +
            "  for line in f:\n" +
            "    line = line.strip()\n" +
            "    if not line: continue\n" +
            "    try: rows.append(json.loads(line))\n" +
            "    except Exception: pass\n" +
            "print(json.dumps(rows[-16:][::-1]))",
            root.historyPath
        ];
        historyProc.running = true;
    }

    function startServer() {
        if (root.running || root.starting) return;
        root.statusError = "";
        root.starting = true;
        root.stopping = false;
        root._probeTries = 0;
        if (!serveProc.running) {
            serveProc.command = ["localgo", "serve", "--port", "53317", "--ipc", "--dir", root.downloadDir];
            serveProc.running = true;
        }
        startupPollTimer.restart();
    }

    function stopServer() {
        if (root.stopping) return;
        root.stopping = true;
        root.starting = false;
        startupPollTimer.stop();
        if (sseProc.running) sseProc.running = false;
        if (serveProc.running) {
            serveProc.running = false;
        } else {
            stopProc.command = ["localgo", "stop"];
            stopProc.running = true;
        }
        root.running = false;
        root.pending = [];
        root._ipcDevicesCache = [];
        root._mergeDevices();
        root.stopping = false;
    }

    function ensureSse() {
        if (!root.running || sseProc.running) return;
        sseProc.command = [
            "curl", "-sSN", "--no-buffer",
            "--unix-socket", root.socketPath,
            "http://localhost/v1/events"
        ];
        sseProc.running = true;
    }

    function rescan() {
        if (root.scanning) return;
        root.scanning = true;
        if (root.running) fetchDevices();
        discoverProc.command = ["localgo", "discover", "--timeout", "4", "--quiet", "--json"];
        discoverProc.running = true;
    }

    function acceptPending(pendingId) {
        if (!pendingId || !root.running) return;
        actionProc.command = [
            "curl", "-sS", "--max-time", "5", "--get",
            "--data-urlencode", "pendingId=" + pendingId,
            "--unix-socket", root.socketPath,
            "http://localhost/v1/transfer/accept"
        ];
        actionProc.running = true;
        root.pending = root.pending.filter(p => (p.pendingId || p.id) !== pendingId);
        showToast("Accepted transfer");
    }

    function rejectPending(pendingId) {
        if (!pendingId || !root.running) return;
        actionProc.command = [
            "curl", "-sS", "--max-time", "5", "--get",
            "--data-urlencode", "pendingId=" + pendingId,
            "--unix-socket", root.socketPath,
            "http://localhost/v1/transfer/reject"
        ];
        actionProc.running = true;
        root.pending = root.pending.filter(p => (p.pendingId || p.id) !== pendingId);
        showToast("Declined transfer");
    }

    function pickAndSendFiles(targetAlias, targetIp) {
        if (root.picking || sendProc.running) {
            if (sendProc.running) showToast("Wait for current transfer to finish");
            return;
        }
        root._sendTargetAlias = targetAlias || "";
        root._sendTargetIp = targetIp || "";
        root._sendClipboardMode = false;
        root.picking = true;
        pickerProc.command = [
            "zenity", "--file-selection", "--multiple",
            "--separator=\n", "--title=Send with LocalSend"
        ];
        pickerProc.running = true;
    }

    function sendClipboard(targetAlias, targetIp) {
        if (sendProc.running) {
            showToast("Wait for current transfer to finish");
            return;
        }
        const args = ["localgo", "send", "--clipboard", "--json"];
        if (targetAlias && targetAlias.length > 0) {
            args.push("--to", targetAlias);
        } else if (targetIp && targetIp.length > 0) {
            args.push("--ip", targetIp);
        } else {
            showToast("Select a device or enter an IP first");
            return;
        }
        root._sendTargetAlias = targetAlias || "";
        root._sendTargetIp = targetIp || "";
        root._sendClipboardMode = true;
        root._sendFiles = [];
        root._sendSawError = false;
        root._sendLastError = "";
        root._sendSawDone = false;
        const tid = "out-" + (root._nextTransferId++);
        root._activeTransferId = tid;
        root._upsertTransfer(tid, {
            direction: "out",
            peer: targetAlias || targetIp,
            label: "Clipboard text",
            progress: 0.05,
            status: "waiting",
            error: ""
        });
        sendProc.command = args;
        sendProc.running = true;
    }

    function sendPaths(paths, targetAlias, targetIp) {
        if (!paths || paths.length === 0) return;
        if (sendProc.running) {
            showToast("Wait for current transfer to finish");
            return;
        }
        const args = ["localgo", "send", "--json"];
        if (targetAlias && targetAlias.length > 0) {
            args.push("--to", targetAlias);
        } else if (targetIp && targetIp.length > 0) {
            args.push("--ip", targetIp);
        } else {
            showToast("Select a device or enter an IP first");
            return;
        }
        for (let i = 0; i < paths.length; i++) {
            args.push("--file", paths[i]);
        }
        const label = paths.length === 1
            ? paths[0].split("/").pop()
            : (paths.length + " files");
        root._sendFiles = paths;
        root._sendSawError = false;
        root._sendLastError = "";
        root._sendSawDone = false;
        const tid = "out-" + (root._nextTransferId++);
        root._activeTransferId = tid;
        root._upsertTransfer(tid, {
            direction: "out",
            peer: targetAlias || targetIp,
            label: label,
            progress: 0.03,
            status: "waiting",
            error: ""
        });
        sendProc.command = args;
        sendProc.running = true;
    }

    function _handleSseEvent(rawLine) {
        const line = rawLine.trim();
        if (!line || line.startsWith(":") || !line.startsWith("data:"))
            return;
        const payload = line.slice(5).trim();
        if (!payload) return;
        try {
            const evt = JSON.parse(payload);
            const type = evt.type || "";
            const d = evt.data || {};
            if (type === "transfer_pending") {
                root.fetchPending();
                if (!root.windowVisible) {
                    const sender = d.sender || d.alias || "Nearby device";
                    const count = Array.isArray(d.files) ? d.files.length : (d.fileCount || 1);
                    const msg = sender + " wants to send " + count + (count === 1 ? " item" : " items");
                    NotificationService.post({
                        app: "LocalSend",
                        appIcon: "localsend-localgo",
                        summary: "Incoming LocalSend",
                        body: msg
                    });
                }
            } else if (type === "transfer_progress") {
                const key = "in-" + (d.sessionId || d.pendingId || d.id || d.filename || "incoming");
                const done = Number(d.bytes || d.received || d.sent || 0);
                const total = Number(d.total || d.totalBytes || 0);
                const frac = total > 0 ? Math.min(1, done / total) : (Number(d.progress || d.percent || 0) / (Number(d.percent) > 1 ? 100 : 1));
                root._upsertTransfer(key, {
                    direction: "in",
                    peer: d.sender || d.alias || "Nearby device",
                    label: d.filename || d.file || "Receiving…",
                    bytesDone: done,
                    totalBytes: total,
                    progress: Math.max(0.05, Math.min(1, frac)),
                    status: "active",
                    error: ""
                });
            } else if (type === "transfer_complete") {
                const key = "in-" + (d.sessionId || d.pendingId || d.id || d.filename || "incoming");
                root._upsertTransfer(key, {
                    direction: "in",
                    peer: d.sender || d.alias || "Nearby device",
                    label: d.filename || d.file || "Received",
                    progress: 1,
                    status: "done",
                    error: ""
                });
                root.fetchPending();
                root.loadHistory();
                root.showToast("Transfer complete");
            } else if (type === "transfer_rejected") {
                const key = "in-" + (d.sessionId || d.pendingId || d.id || "incoming");
                root._upsertTransfer(key, {
                    direction: "in",
                    peer: d.sender || d.alias || "Nearby device",
                    label: d.filename || "Incoming transfer",
                    status: "declined",
                    error: ""
                });
                root.fetchPending();
            } else if (type === "device_discovered") {
                root.fetchDevices();
            }
        } catch (e) {}
    }

    property Timer _toastTimer: Timer {
        id: toastTimer
        interval: 2600
        onTriggered: root.bannerToast = ""
    }

    property Timer _startupPollTimer: Timer {
        id: startupPollTimer
        interval: 250
        repeat: true
        onTriggered: {
            root._probeTries += 1;
            root.probeStatus();
            if (root._probeTries >= 24 && !root.running) {
                startupPollTimer.stop();
                root.starting = false;
                if (!root.statusError)
                    root.statusError = "Could not connect to localgo IPC socket";
            }
        }
    }

    property Timer _sseRetryTimer: Timer {
        id: sseRetryTimer
        interval: 1500
        onTriggered: root.ensureSse()
    }

    property Timer _refreshTimer: Timer {
        interval: 6000
        repeat: true
        running: root.windowVisible && root.running
        onTriggered: {
            root.fetchDevices();
            root.fetchPending();
        }
    }

    property Process _serveProc: Process {
        id: serveProc
        stderr: StdioCollector {
            onStreamFinished: {
                const err = text.trim();
                if (err && !root.running && !root.stopping)
                    root.statusError = err.split("\n").pop();
            }
        }
        onExited: (code, status) => {
            startupPollTimer.stop();
            if (sseProc.running) sseProc.running = false;
            root.starting = false;
            root.running = false;
            root.pending = [];
            if (!root.stopping && code !== 0 && code !== 15 && !root.statusError)
                root.statusError = "localgo exited (code " + code + ")";
            root.stopping = false;
        }
    }

    property Process _stopProc: Process {
        id: stopProc
    }

    property Process _statusProc: Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    if (!root.starting) root.running = false;
                    return;
                }
                try {
                    const st = JSON.parse(raw);
                    if (st && st.alias) {
                        const wasRunning = root.running;
                        root.running = true;
                        root.starting = false;
                        root.statusError = "";
                        startupPollTimer.stop();
                        root.alias = st.alias;
                        root.port = st.port || 53317;
                        root.protocol = st.protocol || "https";
                        root.version = st.version || "";
                        if (st.downloadDir) root.downloadDir = st.downloadDir;
                        root.fetchDevices();
                        root.fetchPending();
                        root.loadHistory();
                        root.ensureSse();
                        if (!wasRunning)
                            root.rescan();
                    }
                } catch (e) {
                    if (!root.starting) root.running = false;
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && !root.starting) {
                root.running = false;
                if (sseProc.running) sseProc.running = false;
            }
        }
    }

    property Process _devicesProc: Process {
        id: devicesProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    root._ipcDevicesCache = Array.isArray(arr) ? arr : [];
                    root._mergeDevices();
                } catch (e) {}
            }
        }
    }

    property Process _pendingProc: Process {
        id: pendingProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    root.pending = Array.isArray(arr) ? arr : [];
                } catch (e) {}
            }
        }
    }

    property Process _discoverProc: Process {
        id: discoverProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const raw = text.trim();
                    const start = raw.indexOf("{");
                    const arrStart = raw.indexOf("[");
                    const sliceAt = (start !== -1 && (arrStart === -1 || start < arrStart)) ? start : arrStart;
                    const parsed = JSON.parse(sliceAt >= 0 ? raw.slice(sliceAt) : (raw || "[]"));
                    const arr = Array.isArray(parsed) ? parsed : (parsed.devices || []);
                    root._discoveredCache = arr;
                    root._mergeDevices();
                } catch (e) {}
            }
        }
        onExited: root.scanning = false
    }

    property Process _sseProc: Process {
        id: sseProc
        stdout: SplitParser {
            onRead: line => root._handleSseEvent(line)
        }
        onExited: {
            if (root.running && !root.stopping)
                sseRetryTimer.restart();
        }
    }

    property Process _actionProc: Process {
        id: actionProc
        onExited: root.fetchPending()
    }

    property Process _pickerProc: Process {
        id: pickerProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map(s => s.trim()).filter(s => s.length > 0);
                root.picking = false;
                if (lines.length > 0)
                    root.sendPaths(lines, root._sendTargetAlias, root._sendTargetIp);
            }
        }
        onExited: root.picking = false
    }

    property Process _sendProc: Process {
        id: sendProc
        stdout: SplitParser {
            onRead: line => {
                const s = line.trim();
                if (!s) return;
                const tid = root._activeTransferId;
                try {
                    const ev = JSON.parse(s);
                    const t = (ev.type || "").toLowerCase();
                    if (t === "error") {
                        root._sendSawError = true;
                        root._sendLastError = ev.message || ev.error || "Transfer failed";
                        root._upsertTransfer(tid, { status: "failed", error: root._sendLastError });
                    } else if (t === "progress") {
                        const done = Number(ev.bytes || ev.sent || ev.transferred || 0);
                        const total = Number(ev.total || ev.totalBytes || ev.size || 0);
                        const frac = total > 0 ? Math.min(1, done / total) : Number(ev.progress || (ev.percent || 0) / 100);
                        root._upsertTransfer(tid, {
                            status: "active",
                            bytesDone: done,
                            totalBytes: total,
                            progress: Math.max(0.05, Math.min(1, frac)),
                            label: ev.filename || ev.file || undefined
                        });
                    } else if (t === "complete" || t === "done" || t === "success") {
                        root._sendSawDone = true;
                        root._upsertTransfer(tid, { status: "done", progress: 1, error: "" });
                    }
                } catch (e) {}
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const err = text.trim();
                if (err && !root._sendLastError)
                    root._sendLastError = err.split("\n").pop();
            }
        }
        onExited: (code, status) => {
            const tid = root._activeTransferId;
            if (root._sendSawError || code !== 0) {
                const msg = root._sendLastError || ("Send failed (exit " + code + ")");
                root._upsertTransfer(tid, { status: "failed", error: msg });
                root.showToast(msg);
            } else {
                root._upsertTransfer(tid, { status: "done", progress: 1, error: "" });
                root.showToast(root._sendClipboardMode ? "Clipboard sent" : "Files sent");
                root.loadHistory();
            }
        }
    }

    property Process _historyProc: Process {
        id: historyProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    root.history = Array.isArray(arr) ? arr : [];
                } catch (e) {}
            }
        }
    }
}
