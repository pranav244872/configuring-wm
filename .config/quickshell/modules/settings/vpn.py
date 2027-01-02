"""One JSON request on stdin. Never print raw configuration or subprocess errors."""
import base64
import ipaddress
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import tempfile

import gi
gi.require_version("NM", "1.0")
from gi.repository import GLib, NM


class Problem(Exception):
    pass


def run(*args, timeout=12):
    result = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    return result.stdout.strip() if result.returncode == 0 else ""


def parse(text, block=False):
    lines = text.splitlines()
    peers, interface, comments = [], {}, []
    section = None
    name = ""
    for n, raw in enumerate(lines, 1):
        line = raw.split("#", 1)[0].strip()
        if not line:
            comment = raw.strip().removeprefix("#").strip()
            if comment.startswith("Key for "):
                name = comment[8:]
            if peers and not section and comment and "=" not in comment and len(comment) < 64:
                comments.append(comment)
            continue
        if line == "[Interface]":
            section = interface
            continue
        if line == "[Peer]":
            section = {}
            peers.append(section)
            continue
        key, sep, value = (s.strip() for s in line.partition("="))
        allowed = ("PublicKey PresharedKey AllowedIPs Endpoint PersistentKeepalive" if peers
                   else "PrivateKey Address DNS ListenPort MTU").split()
        if section is None or not sep or key not in allowed:
            raise Problem(f"Line {n} • Unsupported field or section. Remove scripts and custom routing directives.")
        try:
            if key.endswith("Key"):
                if len(base64.b64decode(value, validate=True)) != 32:
                    raise ValueError
            elif key == "Endpoint":
                host, _, port = value.rpartition(":")
                if not 1 <= int(port) <= 65535:
                    raise ValueError
                if host.startswith("[") and host.endswith("]"):
                    ipaddress.IPv6Address(host[1:-1])
                elif not re.fullmatch(r"[\w.-]+", host):
                    raise ValueError
            elif key in ("AllowedIPs", "Address", "DNS"):
                for item in value.split(","):
                    (ipaddress.ip_address if key == "DNS" else ipaddress.ip_interface)(item.strip())
                if key in section:
                    value = section[key] + ", " + value
            elif not 0 <= int(value) <= 65535:
                raise ValueError
        except ValueError:
            raise Problem(f"Line {n} • Invalid {key}" + (" (expected 32 bytes in base64)" if key.endswith("Key") else ""))
        section[key] = value
    for field in ("PrivateKey", "Address"):
        if not interface.get(field):
            raise Problem("Missing " + field)
    if not peers:
        raise Problem("Missing [Peer]")
    for i, peer in enumerate(peers, 1):
        for field in ("PublicKey", "AllowedIPs"):
            if not peer.get(field):
                raise Problem(f"Peer {i} • Missing {field}")
    full = next((p for p in peers if "0.0.0.0/0" in re.split(r",\s*", p["AllowedIPs"])), None)
    v6 = any("::/0" in re.split(r",\s*", p["AllowedIPs"]) for p in peers)
    has6 = ":" in interface["Address"]
    offer = bool(full and not v6 and not has6)
    if block and offer:
        full["AllowedIPs"] += ", ::/0"
    endpoints = [p.get("Endpoint", "Passive peer") for p in peers]
    label = ("Dual stack" if has6 else "IPv6 catch-all route") if full and v6 else (
        "IPv4 default • IPv6 may bypass VPN" if full else "IPv6 default" if v6 else "Split tunnel")
    preview = dict(name=(comments or [name or endpoints[0].rsplit(":", 1)[0]])[0],
                   summary=f"{label}  ·  {len(peers)} peer(s)\n" + "\n".join(
                       f"{e}  ·  {p['AllowedIPs']}  ·  Keepalive {p.get('PersistentKeepalive', 'off')}"
                       for p, e in zip(peers, endpoints)) + "\nDNS  " + interface.get("DNS", "System"),
                   offer=offer, ipv6Endpoint=any(e.startswith("[") for e in endpoints))
    sections = [("Interface", interface)] + [("Peer", p) for p in peers]
    config = "".join(f"[{title}]\n" + "".join(f"{k} = {v}\n" for k, v in fields.items())
                     for title, fields in sections)
    return preview, config


def blocks(text):
    return [
        "[Interface]" + part for part in re.split(r"(?m)^[ \t]*\[Interface\]", text.lstrip("\ufeff"))[1:]]


def prepare(config, name):
    with tempfile.TemporaryDirectory(dir=os.environ["XDG_RUNTIME_DIR"]) as folder:
        path = Path(folder, "wg" + secrets.token_hex(5) + ".conf")
        with open(path, "x", opener=lambda p, flags: os.open(p, flags, 0o600)) as stream:
            stream.write(config)
        try:
            conn = NM.conn_wireguard_import(str(path))
        except GLib.Error:
            raise Problem("NetworkManager rejected the WireGuard configuration.")
    setting = conn.get_setting_connection()
    setting.props.id = name
    setting.props.autoconnect = False
    return conn


def save(client, conn):
    loop = GLib.MainLoop()
    saved = []

    def done(source, result):
        try:
            saved.append(source.add_connection_finish(result))
        except GLib.Error:
            pass
        loop.quit()

    client.add_connection_async(conn, True, None, done)
    loop.run()
    if not saved:
        raise Problem("Could not save profile. Check NetworkManager permissions.")


def route(version, device):
    target = "1.1.1.1" if version == 4 else "2606:4700:4700::1111"
    output = run("ip", f"-{version}", "route", "get", target)
    if not output:
        return "unavailable"
    return "tunnelled" if f" dev {device} " in f" {output} " else "outside VPN"


def profile(conn, device):
    wg = conn.get_setting(NM.SettingWireGuard)
    details = []
    for i in range(wg.get_peers_len()):
        peer = wg.get_peer(i)
        routes = [peer.get_allowed_ip(j) for j in range(peer.get_allowed_ips_len())]
        details.append((peer.get_endpoint() or "Passive peer") + "  ·  " + ", ".join(routes))
    dns = [s.get_dns(i) for s in (conn.get_setting_ip4_config(), conn.get_setting_ip6_config())
           if s for i in range(s.get_num_dns())]
    info = dict(name=conn.get_id(), uuid=conn.get_uuid(), device=device,
                auto=conn.get_setting_connection().get_autoconnect(),
                details="\n".join(details) + "\nDNS  " + (", ".join(dns) or "System"))
    if device:
        stats = Path("/sys/class/net", device, "statistics")
        info["routes"] = {str(v): route(v, device) for v in (4, 6)}
        for direction in ("rx", "tx"):
            try:
                info[direction] = int((stats / (direction + "_bytes")).read_text())
            except OSError:
                info[direction] = None
    return info


def nm(action, uid, *args):
    try:
        subprocess.run(["nmcli", "-w", "12", "connection", action, "uuid", uid, *args],
                       capture_output=True, check=True, timeout=15)
    except subprocess.CalledProcessError:
        raise Problem(f"NetworkManager could not {action} the profile. Check permissions and refresh.")


def watch():
    """Publish only activated tunnel names, including changes outside Settings."""
    client = NM.Client.new(None)

    def publish(*_):
        names = [a.get_id() for a in client.get_active_connections()
                 if a.get_connection_type() in ("wireguard", "vpn")
                 and a.get_state() == NM.ActiveConnectionState.ACTIVATED]
        print(json.dumps(names), flush=True)

    def subscribe(active):
        active.connect("notify::state", publish)
        active.connect("notify::id", publish)

    def added(_, active):
        subscribe(active)
        publish()

    client.connect("active-connection-added", added)
    client.connect("active-connection-removed", publish)
    for active in client.get_active_connections():
        subscribe(active)
    publish()
    GLib.MainLoop().run()


def handle(req):
    op = req["op"]
    if op == "file":
        path = run("zenity", "--file-selection", "--file-filter=*.conf", timeout=120)
        return dict(text=Path(path).read_text() if path else "")
    if op == "preview":
        items = []
        ipv6 = bool(run("ip", "-6", "addr", "show", "scope", "global"))
        for part in blocks(req["text"]):
            try:
                item, config = parse(part)
                prepare(config, "Preview")
                if not ipv6 and item["ipv6Endpoint"]:
                    item["summary"] += "\nNo global IPv6 address. Endpoint may be unreachable."
                item.update(block=ipv6 and item["offer"])
                items.append(item)
            except Problem as err:
                items.append(dict(error=str(err)))
        if not items:
            raise Problem("Expected a WireGuard [Interface] section.")
        return dict(items=items)
    client = NM.Client.new(None)
    connections = {c.get_uuid(): c for c in client.get_connections() if c.get_connection_type() == "wireguard"}
    active = {a.get_uuid(): a.get_devices()[0].get_iface() for a in client.get_active_connections()
              if a.get_uuid() in connections and a.get_devices()}
    if op == "list":
        rows = [profile(c, active.get(u, "")) for u, c in connections.items()]
        return dict(rows=sorted(rows, key=lambda p: (not p["device"], p["name"].casefold())))
    uid = req.get("uuid")
    if op in ("add", "rename"):
        pending = []
        names = set()
        parts = blocks(req.get("text", "")) if op == "add" else [""]
        for part, item in zip(parts, req["items"], strict=True):
            if item.get("error"):
                continue
            name = item["name"].strip()
            if not name or name in names:
                raise Problem("Choose a unique, nonempty name for each profile.")
            names.add(name)
            matches = [u for u, c in connections.items() if c.get_id() == name and u != uid]
            if matches and (len(matches) > 1 or item.get("replaceId") != matches[0]):
                raise Problem("Name already exists. Rename or confirm replacement.")
            if op == "add":
                pending.append((prepare(parse(part, item["block"])[1], name), matches))
        if op == "add":
            for conn, matches in pending:
                save(client, conn)
                for old in matches:
                    nm("delete", old)
            return dict(message="Added " + ", ".join(sorted(names)))
    if uid not in connections:
        raise Problem("Profile no longer available.")
    if op == "check":
        device = active.get(uid)
        if not device or route(4, device) != "tunnelled":
            return dict(health="IPv4 check skipped")
        address = run("curl", "-q", "-4fsS", "--interface", "if!" + device, "--max-time", "6", "https://api.ipify.org")
        try:
            return dict(address=str(ipaddress.IPv4Address(address)))
        except ValueError:
            return dict(health="Couldn’t verify the exit IP")
    if op == "up":
        for old in active:
            if old != uid:
                nm("down", old)
        nm("up", uid)
    elif op == "auto":
        if req["value"]:
            for other, c in connections.items():
                if uid != other and c.get_setting_connection().get_autoconnect():
                    nm("modify", other, "connection.autoconnect", "no")
        nm("modify", uid, "connection.autoconnect", "yes" if req["value"] else "no")
    elif op == "rename":
        nm("modify", uid, "connection.id", name)
    elif op in ("down", "delete"):
        if op == "delete" and uid in active:
            nm("down", uid)
        nm(op, uid)
    return dict(message="Profile updated")


if __name__ == "__main__":
    if sys.argv[1:] == ["--watch"]:
        watch()
        sys.exit()
    os.umask(0o077)
    try:
        print(json.dumps(handle(json.load(sys.stdin))))
    except Problem as err:
        print(json.dumps(dict(error=str(err))))
    except Exception:
        print(json.dumps(dict(error="VPN operation failed. Check NetworkManager, dependencies and permissions.")))
