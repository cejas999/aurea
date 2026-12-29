#!/usr/bin/env python3
import json
import os
import shutil
import subprocess
import sys
import time

ENV = dict(os.environ, LC_ALL="C", LANG="C", PATH="/usr/sbin:/usr/bin:/sbin:/bin")


def run_cmd(args, timeout=25):
    try:
        return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=timeout)
    except FileNotFoundError:
        return subprocess.CompletedProcess(args, 127, "", f"{args[0]} not found")


def ensure_wifi_awake():
    rfk = shutil.which("rfkill", path=ENV["PATH"])
    if rfk:
        run_cmd([rfk, "unblock", "wifi"], timeout=5)
    run_cmd(["nmcli", "radio", "wifi", "on"], timeout=10)


def parse_scan_lines(scan_out: str) -> list:
    best = {}
    for line in scan_out.splitlines():
        parts = line.split(":")
        if len(parts) < 4:
            continue
        in_use = parts[0].strip() == "*"
        security = parts[-1].strip()
        signal_str = parts[-2].strip()
        ssid = ":".join(parts[1:-2]).strip()
        if not ssid or ssid == "--":
            continue
        try:
            sig = int(signal_str)
        except ValueError:
            sig = 0
        prev = best.get(ssid)
        if not prev or in_use or (not prev["in_use"] and sig > prev["signal"]):
            best[ssid] = {
                "ssid": ssid,
                "in_use": in_use,
                "signal": sig,
                "security": security or "--",
            }
    return sorted(best.values(), key=lambda x: (not x["in_use"], -x["signal"], x["ssid"].lower()))


def scan_networks(rescan: bool) -> list:
    base = ["nmcli", "-t", "-e", "no", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list"]
    if rescan:
        r = run_cmd(base + ["--rescan", "yes"], timeout=20)
        nets = parse_scan_lines(r.stdout)
        if nets:
            return nets
        # Realtek/rtw88 or early boot often returns 'already scanning' or empty on first pass:
        # wait briefly and read newly populated cache, then retry once.
        time.sleep(2.0)
        r2 = run_cmd(base + ["--rescan", "no"], timeout=15)
        nets = parse_scan_lines(r2.stdout)
        if nets:
            return nets
        time.sleep(2.0)
        r3 = run_cmd(base + ["--rescan", "yes"], timeout=20)
        nets = parse_scan_lines(r3.stdout)
        if nets:
            return nets
        return parse_scan_lines(run_cmd(base + ["--rescan", "no"], timeout=15).stdout)
    else:
        nets = parse_scan_lines(run_cmd(base + ["--rescan", "no"], timeout=15).stdout)
        if not nets:
            return scan_networks(rescan=True)
        return nets


def get_eth_details() -> dict:
    info = {
        "iface": None,
        "connected": False,
        "ip": None,
        "gateway": None,
        "speed_label": None,
        "mac": None,
        "hostname": "streamer.local",
    }
    try:
        route_out = run_cmd(["ip", "route", "show", "default"]).stdout
        for line in route_out.splitlines():
            parts = line.split()
            if "via" in parts:
                info["gateway"] = parts[parts.index("via") + 1]
                break
        for net_dir in sorted(os.listdir("/sys/class/net")):
            if net_dir == "lo" or net_dir.startswith(("wl", "wlan", "docker", "veth", "br-")):
                continue
            p = f"/sys/class/net/{net_dir}"
            if os.path.isdir(f"{p}/wireless"):
                continue
            state = ""
            try:
                state = open(f"{p}/operstate", encoding="utf-8").read().strip()
            except OSError:
                pass
            info["iface"] = info["iface"] or net_dir
            if state == "up":
                info["iface"] = net_dir
                info["connected"] = True
                try:
                    info["mac"] = open(f"{p}/address", encoding="utf-8").read().strip().upper()
                except OSError:
                    pass
                try:
                    spd = int(open(f"{p}/speed", encoding="utf-8").read().strip())
                    if spd >= 1000:
                        g = spd / 1000.0
                        info["speed_label"] = f"{int(g) if g.is_integer() else g} Gb/s"
                    elif spd > 0:
                        info["speed_label"] = f"{spd} Mb/s"
                except (OSError, ValueError):
                    pass
                addr_out = run_cmd(["ip", "-4", "-o", "addr", "show", "dev", net_dir]).stdout
                for aline in addr_out.splitlines():
                    for tok in aline.split():
                        if "/" in tok and tok[0].isdigit():
                            info["ip"] = tok.split("/")[0]
                            break
                break
    except Exception:
        pass
    return info


def get_wifi_state(rescan=False):
    ensure_wifi_awake()

    dev_out = run_cmd(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"]).stdout
    eth_status = "Desconectado"
    wifi_status = "Desconectado"
    wifi_dev = None
    for line in dev_out.splitlines():
        parts = line.split(":", 3)
        if len(parts) < 4:
            continue
        dev, typ, state, conn = parts
        if typ == "ethernet" and state == "connected":
            eth_status = f"Conectado ({dev})"
        elif typ == "wifi":
            wifi_dev = wifi_dev or dev
            if state == "connected":
                wifi_status = f"Conectado ({conn})"

    ip_out = run_cmd(["hostname", "-I"]).stdout.strip().split()
    ips = [ip for ip in ip_out if ":" not in ip]

    networks = scan_networks(rescan=rescan) if wifi_dev else []

    conns_out = run_cmd(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]).stdout
    saved = []
    has_hotspot_profile = False
    for line in conns_out.splitlines():
        parts = line.rsplit(":", 1)
        if len(parts) == 2 and parts[1] == "802-11-wireless":
            if parts[0] == "Streamer-Setup":
                has_hotspot_profile = True
            else:
                saved.append(parts[0])

    print(json.dumps({
        "ok": True,
        "ethernet": eth_status,
        "eth_details": get_eth_details(),
        "wifi": wifi_status,
        "wifi_dev": wifi_dev,
        "ips": ips,
        "networks": networks,
        "saved": sorted(set(saved)),
        "hotspot": {
            "ssid": "Streamer-Setup",
            "ip": "10.42.0.1",
            "configured": has_hotspot_profile or os.path.isfile("/usr/local/bin/auto-hotspot.sh"),
        },
    }))


def connect_wifi(ssid, password):
    ensure_wifi_awake()
    run_cmd(["nmcli", "connection", "down", "Streamer-Setup"])
    args = ["nmcli", "device", "wifi", "connect", ssid]
    if password:
        args += ["password", password]
    res = run_cmd(args, timeout=30)
    if res.returncode != 0:
        sys.stderr.write((res.stderr or res.stdout or "Error conectando").strip() + "\n")
        sys.exit(1)
    print(res.stdout.strip())


def forget_wifi(name):
    if name == "Streamer-Setup":
        sys.stderr.write("No se puede eliminar el hotspot de emergencia\n")
        sys.exit(1)
    res = run_cmd(["nmcli", "connection", "delete", name])
    if res.returncode != 0:
        sys.stderr.write((res.stderr or res.stdout or "Error eliminando red").strip() + "\n")
        sys.exit(1)
    print(res.stdout.strip())


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "list":
        get_wifi_state(rescan=False)
    elif cmd == "scan":
        get_wifi_state(rescan=True)
    elif cmd == "connect" and len(sys.argv) >= 3:
        pw = sys.stdin.read().rstrip("\r\n")
        connect_wifi(sys.argv[2], pw)
    elif cmd == "forget" and len(sys.argv) >= 3:
        forget_wifi(sys.argv[2])
    else:
        sys.stderr.write("Uso inválido\n")
        sys.exit(2)
