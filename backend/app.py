#!/usr/bin/env python3
import asyncio
import datetime
import io
import json
import os
import platform
import re
import subprocess
import tarfile
import time
from pathlib import Path

import aiohttp
from aiohttp import web
import camilladsp
import yaml

LMS_URL = "http://127.0.0.1:9000/jsonrpc.js"
CDSP_HOST = "127.0.0.1"
CDSP_PORT = 1234
CONFIG_DIR = Path("/etc/camilladsp/configs")
STATEFILE = Path("/etc/camilladsp/statefile.yml")
ACTIVE_LINK = Path("/etc/camilladsp/active_config.yml")
PROFILES_MAP = Path("/etc/camilladsp/dac_profiles.yml")
APPEARANCE_FILE = Path("/etc/camilladsp/aurea_ui.json")
DEEZER_PREFS = Path("/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs")
WIFI_HELPER = "/usr/local/bin/hifi-wifi.sh"
DISKS_HELPER = "/usr/local/bin/hifi-disks.sh"
UPDATES_HELPER = "/usr/local/bin/hifi-updates.sh"
CLEANUP_HELPER = "/usr/local/bin/hifi-cleanup.sh"
SETUP_HELPER = "/usr/local/sbin/aurea-setup.sh"
INSTALL_HELPER = "/usr/local/sbin/aurea-install-disk.sh"


def read_text(path: str) -> str:
    try:
        return Path(path).read_text(encoding="utf-8", errors="ignore").strip()
    except OSError:
        return ""


def parse_hw_params(path: str) -> dict:
    raw = read_text(path)
    if not raw or raw == "closed":
        return {"open": False}
    out = {"open": True}
    for line in raw.splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            out[k.strip()] = v.strip()
    return out


def list_alsa_dacs() -> list:
    dacs = []
    cards_txt = read_text("/proc/asound/cards")
    lines = cards_txt.splitlines()
    i = 0
    while i < len(lines):
        m = re.match(r"^\s*(\d+)\s+\[([^\s\]]+)\s*\]:\s*([^\s]+)\s*-\s*(.+)$", lines[i])
        if m:
            idx, cid, drv, short_name = m.group(1), m.group(2), m.group(3), m.group(4).strip()
            long_name = lines[i + 1].strip() if i + 1 < len(lines) else short_name
            if cid != "Loopback":
                dacs.append({
                    "index": int(idx),
                    "id": cid,
                    "driver": drv,
                    "is_usb": drv == "USB-Audio",
                    "name": long_name if drv == "USB-Audio" else short_name,
                    "device": f"hw:{cid},0,0",
                })
            i += 2
        else:
            i += 1
    return dacs


def inspect_dac_hardware(device_str: str) -> dict:
    info = {
        "device": device_str,
        "card_id": None,
        "name": device_str,
        "is_usb": False,
        "usb_mode": None,
        "momentary_freq": None,
        "usb_power": None,
        "hw_params": {"open": False},
    }
    m = re.match(r"^(?:plughw|hw):(?:CARD=)?([^,]+)", device_str or "")
    card_ref = m.group(1) if m else "0"
    dacs = list_alsa_dacs()
    matched = None
    for d in dacs:
        if str(d["index"]) == card_ref or d["id"] == card_ref:
            matched = d
            break
    if matched:
        info["card_id"] = matched["id"]
        info["name"] = matched["name"]
        info["is_usb"] = matched["is_usb"]
        card_dir = f"/proc/asound/card{matched['index']}"
        info["hw_params"] = parse_hw_params(f"{card_dir}/pcm0p/sub0/hw_params")
        stream0 = read_text(f"{card_dir}/stream0")
        if stream0:
            mf = re.search(r"Momentary freq\s*=\s*([^\n]+)", stream0)
            if mf:
                info["momentary_freq"] = mf.group(1).strip()
            ep = re.search(r"Endpoint:.*\((ASYNC|ADAPTIVE|SYNC)\)", stream0)
            if ep:
                info["usb_mode"] = f"USB {ep.group(1)}"
            st = re.search(r"Playback:\s*\n\s*Status:\s*(\w+)", stream0)
            if st:
                info["usb_status"] = st.group(1)
        usbid = read_text(f"{card_dir}/usbid")
        if usbid and ":" in usbid:
            vid, pid = usbid.split(":", 1)
            for p in Path("/sys/bus/usb/devices").iterdir():
                if read_text(str(p / "idVendor")) == vid and read_text(str(p / "idProduct")) == pid:
                    info["usb_power"] = read_text(str(p / "power/control"))
                    break
    return info


_CPU_PREV = {}
_CPU_LAST_TS = 0.0
_CPU_CACHED = {"total_pct": 0.0, "cores": []}


def _read_cpu_times() -> dict:
    out = {}
    for line in read_text("/proc/stat").splitlines():
        if line.startswith("cpu"):
            parts = line.split()
            key = parts[0]
            if key == "cpu" or key[3:].isdigit():
                vals = [int(x) for x in parts[1:9]]
                idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
                total = sum(vals)
                out[key] = (total, idle)
    return out


_CPU_PREV = _read_cpu_times()
_CPU_LAST_TS = time.monotonic()


def get_cpu_usage() -> dict:
    global _CPU_PREV, _CPU_LAST_TS, _CPU_CACHED
    now = time.monotonic()
    if now - _CPU_LAST_TS < 0.4 and _CPU_PREV:
        return _CPU_CACHED
    cur = _read_cpu_times()
    total_pct = _CPU_CACHED["total_pct"]
    cores = []
    if _CPU_PREV:
        if "cpu" in cur and "cpu" in _CPU_PREV:
            dt = cur["cpu"][0] - _CPU_PREV["cpu"][0]
            di = cur["cpu"][1] - _CPU_PREV["cpu"][1]
            if dt > 0:
                total_pct = round(max(0.0, min(100.0, (1.0 - di / dt) * 100.0)), 1)
        for k in sorted((x for x in cur if x != "cpu"), key=lambda s: int(s[3:])):
            if k in _CPU_PREV:
                dt = cur[k][0] - _CPU_PREV[k][0]
                di = cur[k][1] - _CPU_PREV[k][1]
                pct = round(max(0.0, min(100.0, (1.0 - di / dt) * 100.0)), 1) if dt > 0 else 0.0
                cores.append(pct)
    _CPU_PREV = cur
    _CPU_LAST_TS = now
    _CPU_CACHED = {"total_pct": total_pct, "cores": cores}
    return _CPU_CACHED


def format_uptime(seconds: float) -> str:
    sec = int(max(0, seconds))
    days, rem = divmod(sec, 86400)
    hrs, rem = divmod(rem, 3600)
    mins, _ = divmod(rem, 60)
    if days > 0:
        return f"{days}d {hrs}h {mins}m"
    if hrs > 0:
        return f"{hrs}h {mins}m"
    return f"{mins}m"


def get_audio_processes_mem() -> list:
    targets = {
        "squeezelite": "Squeezelite (RAM Play)",
        "slimserver.pl": "Lyrion Music Server",
        "squeezeboxserve": "Lyrion Music Server",
        "camilladsp": "CamillaDSP (Motor RT)",
        "smbd": "Samba (Red Música)",
    }
    rss_by_label = {}
    page_kb = os.sysconf("SC_PAGE_SIZE") // 1024
    try:
        for entry in os.scandir("/proc"):
            if not entry.name.isdigit():
                continue
            try:
                comm = Path(entry.path, "comm").read_text(encoding="utf-8", errors="ignore").strip()
                label = targets.get(comm)
                if not label:
                    if comm.startswith("python") or comm == "perl":
                        cmd = Path(entry.path, "cmdline").read_text(encoding="utf-8", errors="ignore")
                        if "hifi-signal" in cmd:
                            label = "AUREA Control"
                        elif "camillagui" in cmd:
                            label = "CamillaGUI"
                        elif "squeezeboxserver" in cmd or "slimserver" in cmd:
                            label = "Lyrion Music Server"
                if label:
                    statm = Path(entry.path, "statm").read_text(encoding="utf-8", errors="ignore").split()
                    if len(statm) >= 2:
                        rss_mb = (int(statm[1]) * page_kb) / 1024.0
                        rss_by_label[label] = rss_by_label.get(label, 0.0) + rss_mb
            except OSError:
                continue
    except OSError:
        pass
    order = [
        "Squeezelite (RAM Play)",
        "Lyrion Music Server",
        "CamillaDSP (Motor RT)",
        "CamillaGUI",
        "AUREA Control",
        "Samba (Red Música)",
    ]
    return [{"name": k, "rss_mb": round(rss_by_label[k], 1)} for k in order if k in rss_by_label]


def get_storage_usage() -> list:
    mounts = [("Sistema (/)", "/")]
    discos_dir = Path("/mnt/musica/discos")
    if discos_dir.is_dir():
        for p in sorted(discos_dir.iterdir()):
            if p.is_dir() and os.path.ismount(str(p)):
                mounts.append((f"Música ({p.name})", str(p)))
    out = []
    for label, path in mounts:
        try:
            st = os.statvfs(path)
            total = st.f_blocks * st.f_frsize
            free = st.f_bavail * st.f_frsize
            used = max(0, total - free)
            pct = round((used / total) * 100.0, 1) if total > 0 else 0.0
            out.append({
                "label": label,
                "path": path,
                "used_gb": round(used / (1024 ** 3), 1),
                "total_gb": round(total / (1024 ** 3), 1),
                "free_gb": round(free / (1024 ** 3), 1),
                "pct": pct,
            })
        except OSError:
            pass
    return out


_RAM_PLAY_CACHE = {"ts": 0.0, "mb": 128, "pid": None}
_CONFIGS_CACHE = {"sig": None, "items": []}
_CDSP_CFG_CACHE = {"key": None, "ts": 0.0, "meta": None}
_STATUS_CACHE = {"ts": 0.0, "payload": None}
_HTTP_SESSION = None


def _invalidate_status_cache():
    _STATUS_CACHE["ts"] = 0.0
    _STATUS_CACHE["payload"] = None
    _CDSP_CFG_CACHE["ts"] = 0.0


def _get_http_session() -> aiohttp.ClientSession:
    global _HTTP_SESSION
    if _HTTP_SESSION is None or _HTTP_SESSION.closed:
        _HTTP_SESSION = aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=3))
    return _HTTP_SESSION


def get_ram_play_mb() -> int:
    now = time.monotonic()
    if now - _RAM_PLAY_CACHE["ts"] < 60.0:
        return _RAM_PLAY_CACHE["mb"]
    mb = 128
    try:
        pid = _RAM_PLAY_CACHE["pid"]
        if pid and Path(f"/proc/{pid}/comm").is_file():
            candidates = [str(pid)]
        else:
            candidates = [e.name for e in os.scandir("/proc") if e.name.isdigit()]
        for p in candidates:
            comm = Path(f"/proc/{p}/comm").read_text(encoding="utf-8", errors="ignore").strip()
            if comm == "squeezelite":
                _RAM_PLAY_CACHE["pid"] = p
                raw = Path(f"/proc/{p}/cmdline").read_text(encoding="utf-8", errors="ignore")
                m = re.search(r"-b\x00(\d+):(\d+)", raw)
                if m:
                    mb = max(16, (int(m.group(1)) + int(m.group(2))) // 1024)
                break
    except OSError:
        pass
    _RAM_PLAY_CACHE["ts"] = now
    _RAM_PLAY_CACHE["mb"] = mb
    return mb


def get_system_info(include_metrics: bool = False) -> dict:
    uptime_raw = read_text("/proc/uptime").split()
    uptime_sec = float(uptime_raw[0]) if uptime_raw else 0.0
    usb_auto = read_text("/sys/module/usbcore/parameters/autosuspend")
    aurea_ver = read_text("/etc/aurea-version").lstrip("vV") or "1.4.0"
    base = {
        "aurea_version": aurea_ver,
        "kernel": platform.release(),
        "usb_autosuspend": usb_auto,
        "uptime": format_uptime(uptime_sec),
        "ram_play_mb": get_ram_play_mb(),
        "metrics_loaded": include_metrics,
    }
    if not include_metrics:
        return base

    temp_c = None
    fallback_temp = None
    for tz in sorted(Path("/sys/class/thermal").glob("thermal_zone*")):
        ttype = read_text(str(tz / "type")).lower()
        val = read_text(str(tz / "temp"))
        if val.isdigit():
            t = round(int(val) / 1000.0, 1)
            if 10 < t < 115:
                if "pkg" in ttype or "core" in ttype or "cpu" in ttype:
                    temp_c = t
                    break
                if fallback_temp is None:
                    fallback_temp = t
    if temp_c is None:
        temp_c = fallback_temp

    mem = {}
    for line in read_text("/proc/meminfo").splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            parts = v.strip().split()
            if parts and parts[0].isdigit():
                mem[k] = int(parts[0]) // 1024

    mem_total = mem.get("MemTotal", 0)
    mem_avail = mem.get("MemAvailable", 0)
    mem_used = max(0, mem_total - mem_avail)
    mem_pct = round((mem_used / mem_total) * 100.0, 1) if mem_total > 0 else 0.0
    mem_cached = mem.get("Cached", 0) + mem.get("Buffers", 0)
    swap_total = mem.get("SwapTotal", 0)
    swap_free = mem.get("SwapFree", 0)
    swap_used = max(0, swap_total - swap_free)

    cpu_usage = get_cpu_usage()
    freqs = []
    for f in sorted(Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cpufreq/scaling_cur_freq")):
        v = read_text(str(f))
        if v.isdigit():
            freqs.append(int(v) // 1000)
    cpu_freq_mhz = round(sum(freqs) / len(freqs)) if freqs else None

    gov = read_text("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor")
    load_avg = read_text("/proc/loadavg").split()[:3]
    base.update({
        "cpu_pct": cpu_usage["total_pct"],
        "cpu_cores": cpu_usage["cores"],
        "cpu_freq_mhz": cpu_freq_mhz,
        "cpu_temp_c": temp_c,
        "cpu_governor": gov,
        "mem_used_mb": mem_used,
        "mem_avail_mb": mem_avail,
        "mem_cached_mb": mem_cached,
        "mem_total_mb": mem_total,
        "mem_pct": mem_pct,
        "swap_used_mb": swap_used,
        "swap_total_mb": swap_total,
        "load_avg": " · ".join(load_avg),
        "storage": get_storage_usage(),
        "processes": get_audio_processes_mem(),
    })
    return base


def get_camilla_status() -> dict:
    res = {
        "connected": False,
        "state": "OFFLINE",
        "volume_db": 0.0,
        "mute": False,
        "clipped_samples": 0,
        "rate_adjust": 0.0,
        "processing_load": 0.0,
        "buffer_level": 0,
        "active_config_name": None,
        "active_config_path": None,
        "samplerate": None,
        "playback_device": None,
        "playback_channels": None,
        "playback_format": None,
        "capture_device": None,
        "pipeline_steps": [],
        "has_dsp_processing": False,
        "enable_rate_adjust": False,
        "resampler_active": False,
    }
    try:
        c = camilladsp.CamillaClient(CDSP_HOST, CDSP_PORT)
        c.connect()
        res["connected"] = True
        res["state"] = str(c.general.state()).replace("ProcessingState.", "")
        res["volume_db"] = round(float(c.volume.main_volume()), 2)
        res["mute"] = bool(c.volume.main_mute())
        res["clipped_samples"] = int(c.status.clipped_samples())
        res["rate_adjust"] = round(float(c.status.rate_adjust()), 4)
        res["processing_load"] = round(float(c.status.processing_load()), 2)
        res["buffer_level"] = int(c.status.buffer_level())
        cfg_path = c.config.file_path() or ""
        real_path = os.path.realpath(cfg_path) if cfg_path else ""
        if real_path:
            res["active_config_path"] = real_path
            res["active_config_name"] = os.path.basename(real_path)
        now = time.monotonic()
        mtime_ns = 0
        if real_path and os.path.isfile(real_path):
            try:
                mtime_ns = os.stat(real_path).st_mtime_ns
            except OSError:
                pass
        ckey = (real_path, mtime_ns)
        if _CDSP_CFG_CACHE["key"] == ckey and _CDSP_CFG_CACHE["meta"] and (now - _CDSP_CFG_CACHE["ts"] < 8.0):
            res.update(_CDSP_CFG_CACHE["meta"])
        else:
            cfg = c.config.active() or {}
            devs = cfg.get("devices") or {}
            pb = devs.get("playback") or {}
            cap = devs.get("capture") or {}
            pipeline = cfg.get("pipeline") or []
            steps = []
            for step in pipeline:
                if not step.get("bypassed", False):
                    stype = step.get("type", "")
                    if stype == "Filter":
                        names = ", ".join(step.get("names") or [])
                        steps.append(f"Filter: {names}")
                    elif stype == "Mixer":
                        steps.append(f"Mixer: {step.get('name', '')}")
                    else:
                        steps.append(stype)
            meta = {
                "samplerate": devs.get("samplerate"),
                "enable_rate_adjust": bool(devs.get("enable_rate_adjust")),
                "resampler_active": bool(devs.get("resampler")),
                "playback_device": pb.get("device"),
                "playback_channels": pb.get("channels"),
                "playback_format": pb.get("format"),
                "capture_device": cap.get("device"),
                "pipeline_steps": steps,
                "has_dsp_processing": len(steps) > 0,
            }
            _CDSP_CFG_CACHE["key"] = ckey
            _CDSP_CFG_CACHE["ts"] = now
            _CDSP_CFG_CACHE["meta"] = meta
            res.update(meta)
        c.disconnect()
    except Exception as e:
        res["error"] = str(e)
    return res


async def enforce_bitperfect_on_session(session, pid: str, pname: str):
    try:
        await session.post(LMS_URL, json={"id": 10, "method": "slim.request", "params": ["-", ["pref", "libraryname", "AUREA"]]})
        if pname != "AUREA":
            await session.post(LMS_URL, json={"id": 11, "method": "slim.request", "params": [pid, ["name", "AUREA"]]})
        await session.post(LMS_URL, json={"id": 12, "method": "slim.request", "params": [pid, ["playerpref", "digitalVolumeControl", 0]]})
        await session.post(LMS_URL, json={"id": 13, "method": "slim.request", "params": [pid, ["playerpref", "replayGainMode", 0]]})
        await session.post(LMS_URL, json={"id": 14, "method": "slim.request", "params": [pid, ["playerpref", "transitionType", 0]]})
        await session.post(LMS_URL, json={"id": 15, "method": "slim.request", "params": [pid, ["mixer", "volume", 100]]})
    except Exception:
        pass


def enforce_camilla_pure_unity() -> bool:
    """In pure Bit-Perfect mode (empty pipeline), lock CamillaDSP main fader to 0.0 dB / unmuted."""
    try:
        c = camilladsp.CamillaClient(CDSP_HOST, CDSP_PORT)
        c.connect()
        cfg = c.config.active() or {}
        pipeline = cfg.get("pipeline") or []
        has_active_dsp = any(not step.get("bypassed", False) for step in pipeline)
        changed = False
        if not has_active_dsp:
            vol = float(c.volume.main_volume())
            muted = bool(c.volume.main_mute())
            if abs(vol) > 0.001:
                c.volume.set_main_volume(0.0)
                changed = True
            if muted:
                c.volume.set_main_mute(False)
                changed = True
        c.disconnect()
        return changed
    except Exception:
        return False


async def unified_audio_guardian_loop(app_ref):
    # Single ultra-low-overhead background loop combining:
    # 1) 24/7 Bit-Perfect lock (digitalVolumeControl=0, replayGain=0, CamillaDSP 0.0 dB on pure profiles)
    # 2) Playback & ALSA stall watchdog (reissues play only if stuck >= 24s with Loopback closed)
    locked_once = False
    tick = 0
    last_time = None
    last_title = ""
    stalled_ticks = 0
    while True:
        try:
            tick += 1
            if not locked_once or (tick % 3 == 0):
                await asyncio.to_thread(enforce_camilla_pure_unity)
            session = _get_http_session()
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["players", 0, 10]]}) as r:
                players = ((await r.json()).get("result") or {}).get("players_loop") or []
            local = next(
                (p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") in ("AUREA", "Streamer")),
                None,
            )
            if local:
                pid = local["playerid"]
                async with session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["status", "-", 1]]}) as r:
                    sres = (await r.json()).get("result") or {}
                dvc = int(sres.get("digital_volume_control", 1))
                vol = int(sres.get("mixer volume", 100))
                if not locked_once or dvc != 0 or vol != 100 or local.get("name") != "AUREA":
                    async with session.post(LMS_URL, json={"id": 3, "method": "slim.request", "params": [pid, ["playerpref", "replayGainMode", "?"]]}) as r:
                        rg = int(((await r.json()).get("result") or {}).get("_p2", 0) or 0)
                    if dvc != 0 or vol != 100 or rg != 0 or local.get("name") != "AUREA":
                        await enforce_bitperfect_on_session(session, pid, local.get("name", ""))
                locked_once = True

                mode = sres.get("mode", "stop")
                cur_time = float(sres.get("time") or 0)
                cur_title = str(sres.get("current_title") or "")
                if mode == "play":
                    loop_hw = parse_hw_params("/proc/asound/Loopback/pcm0p/sub0/hw_params")
                    stalled = (
                        last_time is not None
                        and cur_title == last_title
                        and abs(cur_time - last_time) < 0.05
                        and not loop_hw.get("open")
                    )
                    if stalled:
                        stalled_ticks += 1
                        if stalled_ticks >= 2:
                            await session.post(LMS_URL, json={"id": 4, "method": "slim.request", "params": [pid, ["play"]]})
                            stalled_ticks = 0
                    else:
                        stalled_ticks = 0
                    last_time = cur_time
                    last_title = cur_title
                else:
                    last_time = None
                    last_title = ""
                    stalled_ticks = 0
        except Exception:
            pass
        await asyncio.sleep(12 if locked_once else 5)


async def start_background_tasks(app_ref):
    _get_http_session()
    app_ref["bp_task"] = asyncio.create_task(unified_audio_guardian_loop(app_ref))


async def cleanup_background_tasks(app_ref):
    global _HTTP_SESSION
    t = app_ref.get("bp_task")
    if t:
        t.cancel()
        try:
            await t
        except asyncio.CancelledError:
            pass
    if _HTTP_SESSION and not _HTTP_SESSION.closed:
        await _HTTP_SESSION.close()
    _HTTP_SESSION = None


async def get_lms_status() -> dict:
    out = {
        "connected": False,
        "player_id": None,
        "player_name": "AUREA",
        "mode": "stop",
        "digital_volume_control": 0,
        "mixer_volume": 100,
        "replay_gain_mode": 0,
        "track": None,
    }
    try:
        session = _get_http_session()
        if True:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["players", 0, 10]]}) as r:
                pdata = await r.json()
            players = (pdata.get("result") or {}).get("players_loop") or []
            if not players:
                return out
            player = next((p for p in players if p.get("name") in ("AUREA", "Streamer")), players[0])
            pid = player["playerid"]
            out["connected"] = True
            out["player_id"] = pid
            out["player_name"] = player.get("name", "AUREA")

            async with session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["status", "-", 1, "tags:adKlouytfrI"]]}) as r:
                sdata = await r.json()
            res = sdata.get("result") or {}
            out["mode"] = res.get("mode", "stop")
            out["digital_volume_control"] = int(res.get("digital_volume_control", 0))
            out["mixer_volume"] = int(res.get("mixer volume", 100))

            async with session.post(LMS_URL, json={"id": 3, "method": "slim.request", "params": [pid, ["playerpref", "replayGainMode", "?"]]}) as r:
                rg = await r.json()
            out["replay_gain_mode"] = int((rg.get("result") or {}).get("_p2", 0) or 0)

            # Reactive instant lock if local player ever drifted out of Bit-Perfect
            is_local = str(player.get("ip", "")).startswith("127.0.0.1") or player.get("name") in ("AUREA", "Streamer")
            if is_local and (out["digital_volume_control"] != 0 or out["replay_gain_mode"] != 0):
                await enforce_bitperfect_on_session(session, pid, out["player_name"])
                out["digital_volume_control"] = 0
                out["replay_gain_mode"] = 0
                out["mixer_volume"] = 100
                out["player_name"] = "AUREA"

            loop = res.get("playlist_loop") or []
            meta = loop[0] if loop else (res.get("remoteMeta") or {})
            if meta:
                url = meta.get("url", "")
                source = "Biblioteca Local"
                if url.startswith("deezer://"):
                    source = "Deezer Hi-Fi"
                elif url.startswith("http"):
                    source = "Stream"

                artwork = meta.get("artwork_url") or ""
                if not artwork and meta.get("coverid"):
                    artwork = f"/music/{meta['coverid']}/cover_300x300_o.jpg"

                out["track"] = {
                    "title": meta.get("title") or res.get("current_title") or "",
                    "artist": meta.get("artist") or "",
                    "album": meta.get("album") or "",
                    "type": (meta.get("type") or "").upper(),
                    "bitrate": meta.get("bitrate") or "",
                    "samplerate": meta.get("samplerate") or "44100",
                    "samplesize": meta.get("samplesize") or "16",
                    "source": source,
                    "artwork": artwork,
                    "duration": float(res.get("duration") or 0),
                    "time": float(res.get("time") or 0),
                }
    except Exception as e:
        out["error"] = str(e)
    return out


def list_configs() -> list:
    if not CONFIG_DIR.is_dir():
        return []
    files = sorted(CONFIG_DIR.glob("*.yml"))
    sig = tuple((p.name, p.stat().st_mtime_ns) for p in files)
    if _CONFIGS_CACHE["sig"] == sig:
        return _CONFIGS_CACHE["items"]
    items = []
    for p in files:
        desc = ""
        pb_dev = ""
        ch = 2
        try:
            data = yaml.safe_load(p.read_text(encoding="utf-8")) or {}
            desc = data.get("description") or ""
            pb = (data.get("devices") or {}).get("playback") or {}
            pb_dev = pb.get("device") or ""
            ch = pb.get("channels") or 2
        except Exception:
            pass
        items.append({
            "name": p.name,
            "description": desc,
            "playback_device": pb_dev,
            "channels": ch,
        })
    _CONFIGS_CACHE["sig"] = sig
    _CONFIGS_CACHE["items"] = items
    return items


def remember_dac_profile(card_id: str, config_name: str):
    if not card_id or card_id in ("PCH", "Loopback"):
        return
    try:
        pmap = {}
        if PROFILES_MAP.is_file():
            pmap = yaml.safe_load(PROFILES_MAP.read_text(encoding="utf-8")) or {}
        by_card = pmap.get("by_card") or {}
        by_card[card_id] = config_name
        pmap["by_card"] = by_card
        pmap.setdefault("default_usb", "stereo_default_44k.yml")
        pmap.setdefault("fallback_internal", "stereo_default_44k.yml")
        PROFILES_MAP.write_text(yaml.safe_dump(pmap, sort_keys=False, allow_unicode=True), encoding="utf-8")
    except Exception:
        pass


async def api_status(request):
    include_metrics = request.query.get("metrics", "0") == "1"
    now = time.monotonic()
    if not include_metrics and _STATUS_CACHE["payload"] and (now - _STATUS_CACHE["ts"] < 1.2):
        return web.json_response(_STATUS_CACHE["payload"])
    lms = await get_lms_status()
    cdsp = get_camilla_status()
    if cdsp["connected"] and not cdsp["has_dsp_processing"] and (abs(cdsp["volume_db"]) > 0.001 or cdsp["mute"]):
        if await asyncio.to_thread(enforce_camilla_pure_unity):
            cdsp = get_camilla_status()
    loop_play = parse_hw_params("/proc/asound/Loopback/pcm0p/sub0/hw_params")
    loop_cap = parse_hw_params("/proc/asound/Loopback/pcm1c/sub0/hw_params")
    dac = inspect_dac_hardware(cdsp.get("playback_device") or "hw:0,0")
    dacs = list_alsa_dacs()
    configs = list_configs()
    sysinfo = get_system_info(include_metrics=include_metrics)

    vol_ok = lms["digital_volume_control"] == 0
    rg_ok = lms["replay_gain_mode"] == 0
    cdsp_unity = cdsp["connected"] and abs(cdsp["volume_db"]) < 0.01 and not cdsp["mute"]
    no_clips = cdsp["clipped_samples"] == 0
    rate_44k = cdsp["samplerate"] == 44100 and (
        dac["hw_params"].get("rate", "").startswith("44100") or not dac["hw_params"].get("open")
    )

    if lms["mode"] != "play":
        grade = "STANDBY"
        grade_label = "EN ESPERA · 44.1 kHz LISTO"
    elif vol_ok and rg_ok and cdsp_unity and no_clips and rate_44k:
        if cdsp["has_dsp_processing"]:
            grade = "ENHANCED"
            grade_label = "ENHANCED · 64-BIT DSP BIT-EXACT"
        else:
            grade = "BIT_PERFECT"
            grade_label = "BIT-PERFECT · 100% PURO"
    else:
        grade = "WARNING"
        grade_label = "REVISAR RUTA DE SEÑAL"

    payload = {
        "grade": grade,
        "grade_label": grade_label,
        "checks": {
            "volume_fixed_100": vol_ok,
            "replay_gain_off": rg_ok,
            "camilla_unity_0db": cdsp_unity,
            "zero_clips": no_clips,
            "rate_44100_locked": rate_44k,
        },
        "lms": lms,
        "loopback": {"playback": loop_play, "capture": loop_cap},
        "camilladsp": cdsp,
        "dac": dac,
        "dacs": dacs,
        "configs": configs,
        "system": sysinfo,
        "appearance": load_appearance(),
    }
    if not include_metrics:
        _STATUS_CACHE["ts"] = time.monotonic()
        _STATUS_CACHE["payload"] = payload
    return web.json_response(payload)


def apply_config_file(cfg_path: Path):
    _invalidate_status_cache()
    cfg_str = str(cfg_path.resolve())
    chk = subprocess.run(["/usr/local/bin/camilladsp", "-c", cfg_str], capture_output=True, text=True)
    if chk.returncode != 0:
        raise ValueError(chk.stderr or chk.stdout or "Configuración inválida")
    if ACTIVE_LINK.is_symlink() or ACTIVE_LINK.exists():
        ACTIVE_LINK.unlink()
    ACTIVE_LINK.symlink_to(cfg_str)
    st = {}
    if STATEFILE.exists():
        st = yaml.safe_load(STATEFILE.read_text(encoding="utf-8")) or {}
    st["config_path"] = cfg_str
    STATEFILE.write_text(yaml.safe_dump(st, default_flow_style=False), encoding="utf-8")
    c = camilladsp.CamillaClient(CDSP_HOST, CDSP_PORT)
    c.connect()
    c.config.set_file_path(cfg_str)
    c.config.set_active_raw(cfg_path.read_text(encoding="utf-8"))
    c.disconnect()


def detect_usb_max_channels(card_index: int) -> int:
    stream0 = read_text(f"/proc/asound/card{card_index}/stream0")
    chans = [int(x) for x in re.findall(r"Channels:\s*(\d+)", stream0)]
    return max(chans) if chans else 2


async def api_select_config(request):
    body = await request.json()
    name = os.path.basename(body.get("name", ""))
    cfg_path = CONFIG_DIR / name
    if not name or not cfg_path.is_file():
        return web.json_response({"ok": False, "error": "Perfil no encontrado"}, status=404)
    try:
        dacs = list_alsa_dacs()
        usb_dacs = [d for d in dacs if d["is_usb"]]
        data = yaml.safe_load(cfg_path.read_text(encoding="utf-8")) or {}
        pb = (data.get("devices") or {}).get("playback") or {}
        pb_dev = pb.get("device") or ""
        pb_ch = int(pb.get("channels") or 2)
        m = re.match(r"^(?:plughw|hw):(?:CARD=)?([^,]+)", pb_dev)
        card_ref = m.group(1) if m else ""
        present_ids = {d["id"] for d in dacs} | {str(d["index"]) for d in dacs}
        if usb_dacs:
            target_dac = usb_dacs[0]
            max_ch = detect_usb_max_channels(target_dac["index"])
            if pb_ch > max_ch:
                return web.json_response(
                    {"ok": False, "error": f"{target_dac['name']} soporta hasta {max_ch} canales (este perfil requiere {pb_ch})"},
                    status=400,
                )
            if card_ref not in present_ids:
                data["devices"]["playback"]["device"] = target_dac["device"]
                cfg_path.write_text(yaml.safe_dump(data, sort_keys=False, allow_unicode=True), encoding="utf-8")
            remember_dac_profile(target_dac["id"], name)
        apply_config_file(cfg_path)
        return web.json_response({"ok": True, "active": name})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=400)


async def api_select_dac(request):
    body = await request.json()
    device = (body.get("device") or "").strip()
    if not re.match(r"^hw:[A-Za-z0-9_=-]+,\d+(,\d+)?$", device):
        return web.json_response({"ok": False, "error": "Dispositivo ALSA inválido"}, status=400)
    cdsp = get_camilla_status()
    cfg_path = Path(cdsp.get("active_config_path") or (CONFIG_DIR / "stereo_default_44k.yml"))
    if not cfg_path.is_file():
        return web.json_response({"ok": False, "error": "Configuración activa no encontrada"}, status=404)
    try:
        data = yaml.safe_load(cfg_path.read_text(encoding="utf-8"))
        data["devices"]["playback"]["device"] = device
        cfg_path.write_text(yaml.safe_dump(data, sort_keys=False, allow_unicode=True), encoding="utf-8")
        m = re.match(r"^hw:([^,]+)", device)
        if m:
            remember_dac_profile(m.group(1), cfg_path.name)
        apply_config_file(cfg_path)
        return web.json_response({"ok": True, "device": device, "config": cfg_path.name})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=400)


def run_helper(helper, *args, stdin_text=None, timeout=30):
    proc = subprocess.run(
        ["sudo", helper, *args],
        input=stdin_text,
        capture_output=True,
        text=True,
        timeout=timeout,
    )
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()


async def api_wifi_scan(request):
    rescan = request.query.get("rescan", "0") == "1"
    try:
        rc, out, err = await asyncio.to_thread(run_helper, WIFI_HELPER, "scan" if rescan else "list", timeout=40)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error consultando Wi-Fi"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_wifi_connect(request):
    body = await request.json()
    ssid = (body.get("ssid") or "").strip()
    password = body.get("password") or ""
    if not ssid or len(ssid) > 128 or "\n" in ssid:
        return web.json_response({"ok": False, "error": "SSID inválido"}, status=400)
    try:
        rc, out, err = run_helper(WIFI_HELPER, "connect", ssid, stdin_text=password)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "No se pudo conectar"}, status=400)
        return web.json_response({"ok": True, "message": f"Conectado a {ssid}"})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_wifi_forget(request):
    body = await request.json()
    name = (body.get("name") or "").strip()
    if not name or len(name) > 128 or "\n" in name or name == "Streamer-Setup":
        return web.json_response({"ok": False, "error": "Conexión no válida"}, status=400)
    try:
        rc, out, err = run_helper(WIFI_HELPER, "forget", name)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "No se pudo olvidar la red"}, status=400)
        return web.json_response({"ok": True, "message": f"Red eliminada: {name}"})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_list(request):
    try:
        rc, out, err = run_helper(DISKS_HELPER, "list")
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error consultando discos"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_mount(request):
    body = await request.json()
    kname = (body.get("kname") or "").strip()
    try:
        rc, out, err = run_helper(DISKS_HELPER, "mount", kname)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error montando disco"}, status=400)
        res = json.loads(out)
        return web.json_response({"ok": True, "message": f"Montado en {res.get('library_path')} y escaneando biblioteca"})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_unmount(request):
    body = await request.json()
    kname = (body.get("kname") or "").strip()
    try:
        rc, out, err = run_helper(DISKS_HELPER, "unmount", kname)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error desmontando disco"}, status=400)
        return web.json_response({"ok": True, "message": f"Disco {kname} expulsado de forma segura"})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_automount(request):
    try:
        rc, out, err = run_helper(DISKS_HELPER, "automount-all")
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error escaneando discos"}, status=500)
        res = json.loads(out)
        n = len([x for x in res.get("mounted", []) if "library_path" in x])
        msg = f"{n} disco(s) agregado(s) a la biblioteca" if n else "Todos los discos ya estaban detectados"
        return web.json_response({"ok": True, "message": msg})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_format(request):
    body = await request.json()
    kname = (body.get("kname") or "").strip()
    label = (body.get("label") or "Musica").strip()
    try:
        rc, out, err = run_helper(DISKS_HELPER, "format", kname, label, timeout=150)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error formateando disco"}, status=400)
        res = json.loads(out)
        return web.json_response({"ok": True, "message": f"Formateado y montado en {res.get('library_path')}"})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_check(request):
    body = await request.json()
    kname = (body.get("kname") or "").strip()
    repair = bool(body.get("repair"))
    try:
        cmd = "repair" if repair else "check"
        rc, out, err = await asyncio.to_thread(run_helper, DISKS_HELPER, cmd, kname, timeout=190)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error verificando disco"}, status=400)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_disks_label(request):
    body = await request.json()
    kname = (body.get("kname") or "").strip()
    label = (body.get("label") or "").strip()
    try:
        rc, out, err = await asyncio.to_thread(run_helper, DISKS_HELPER, "label", kname, label, timeout=30)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error cambiando etiqueta"}, status=400)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_updates_status(request):
    try:
        rc, out, err = run_helper(UPDATES_HELPER, "status", timeout=10)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error consultando actualizaciones"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_updates_check(request):
    try:
        rc, out, err = await asyncio.to_thread(run_helper, UPDATES_HELPER, "check", timeout=75)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error buscando actualizaciones"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_updates_install(request):
    body = await request.json()
    target = (body.get("target") or "").strip()
    if target not in ("aurea", "rollback", "apt", "lms"):
        return web.json_response({"ok": False, "error": "Objetivo de actualización inválido"}, status=400)
    try:
        rc, out, err = run_helper(UPDATES_HELPER, f"upgrade-{target}", timeout=15)
        if rc != 0:
            msg = err or out or "No se pudo iniciar la actualización"
            try:
                msg = json.loads(out).get("error", msg)
            except Exception:
                pass
            return web.json_response({"ok": False, "error": msg}, status=400)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_cleanup_scan(request):
    try:
        rc, out, err = await asyncio.to_thread(run_helper, CLEANUP_HELPER, "scan", timeout=20)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error analizando espacio"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_cleanup_run(request):
    body = await request.json()
    flag_map = [
        ("apt", "--apt"),
        ("logs", "--logs"),
        ("temp", "--temp"),
        ("lms_temp", "--lms-temp"),
        ("ram", "--ram"),
        ("trim", "--trim"),
    ]
    flags = [flag for key, flag in flag_map if body.get(key)]
    if not flags:
        return web.json_response({"ok": False, "error": "Selecciona al menos una opción de limpieza"}, status=400)
    try:
        rc, out, err = await asyncio.to_thread(run_helper, CLEANUP_HELPER, "clean", *flags, timeout=75)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error ejecutando limpieza"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_installer_disks(request):
    try:
        rc, out, err = await asyncio.to_thread(run_helper, INSTALL_HELPER, "list", timeout=15)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error listando discos"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_installer_status(request):
    try:
        rc, out, err = await asyncio.to_thread(run_helper, INSTALL_HELPER, "status", timeout=10)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error consultando instalador"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_installer_start(request):
    body = await request.json()
    kname = (body.get("kname") or "").strip()
    if not re.match(r"^(sd[a-z]+|nvme\d+n\d+|mmcblk\d+|vd[a-z]+)$", kname):
        return web.json_response({"ok": False, "error": "Disco destino inválido"}, status=400)
    try:
        rc, out, err = await asyncio.to_thread(run_helper, INSTALL_HELPER, "install", kname, timeout=20)
        if rc != 0:
            msg = err or out or "No se pudo iniciar la instalación"
            try:
                msg = json.loads(out).get("error", msg)
            except Exception:
                pass
            return web.json_response({"ok": False, "error": msg}, status=400)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


def load_appearance() -> dict:
    defaults = {
        "accent": "gold",
        "backdrop": "vivid",
        "show_badge": True,
        "lang": "es",
    }
    if APPEARANCE_FILE.is_file():
        try:
            data = json.loads(APPEARANCE_FILE.read_text(encoding="utf-8"))
            if data.get("accent") in ("gold", "emerald", "cyan"):
                defaults["accent"] = data["accent"]
            if data.get("backdrop") in ("vivid", "subtle", "oled"):
                defaults["backdrop"] = data["backdrop"]
            if isinstance(data.get("show_badge"), bool):
                defaults["show_badge"] = data["show_badge"]
            if data.get("lang") in ("es", "en"):
                defaults["lang"] = data["lang"]
        except Exception:
            pass
    return defaults


async def sync_lms_language(lang: str):
    lms_lang = "EN" if lang == "en" else "ES"
    try:
        session = _get_http_session()
        async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["pref", "language", lms_lang]]}):
            pass
    except Exception:
        pass


async def api_appearance_get(request):
    return web.json_response({"ok": True, "appearance": load_appearance()})


async def api_appearance_set(request):
    body = await request.json()
    cur = load_appearance()
    if body.get("accent") in ("gold", "emerald", "cyan"):
        cur["accent"] = body["accent"]
    if body.get("backdrop") in ("vivid", "subtle", "oled"):
        cur["backdrop"] = body["backdrop"]
    if isinstance(body.get("show_badge"), bool):
        cur["show_badge"] = body["show_badge"]
    lang_changed = False
    if body.get("lang") in ("es", "en"):
        lang_changed = body["lang"] != cur.get("lang")
        cur["lang"] = body["lang"]
    APPEARANCE_FILE.write_text(json.dumps(cur, ensure_ascii=False, indent=2), encoding="utf-8")
    _invalidate_status_cache()
    if lang_changed:
        await sync_lms_language(cur["lang"])
    return web.json_response({"ok": True, "appearance": cur})


async def api_home_data(request):
    out = {
        "ok": True,
        "stats": {"artists": 0, "albums": 0, "songs": 0, "genres": 0, "duration_label": "0 h"},
        "now": None,
        "mode": "stop",
        "grade": "STANDBY",
        "grade_label": "44.1 kHz LISTO",
        "recent_albums": [],
    }
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=4)) as session:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["serverstatus", 0, 10]]}) as r:
                sr = ((await r.json()).get("result") or {})
            dur = float(sr.get("info total duration") or 0)
            hrs = int(dur // 3600)
            mins = int((dur % 3600) // 60)
            out["stats"] = {
                "artists": int(sr.get("info total artists") or 0),
                "albums": int(sr.get("info total albums") or 0),
                "songs": int(sr.get("info total songs") or 0),
                "genres": int(sr.get("info total genres") or 0),
                "duration_label": f"{hrs} h {mins:02d} m" if hrs else f"{mins} min",
            }
            players = sr.get("players_loop") or []
            local = next((p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") == "AUREA"), players[0] if players else None)
            if local:
                pid = local["playerid"]
                async with session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["status", "-", 1, "tags:adKlouytfrI"]]}) as r:
                    sres = ((await r.json()).get("result") or {})
                out["mode"] = sres.get("mode", "stop")
                loop = sres.get("playlist_loop") or []
                meta = loop[0] if loop else (sres.get("remoteMeta") or {})
                if meta:
                    url = meta.get("url", "")
                    source = "Deezer Hi-Fi" if url.startswith("deezer://") else ("Stream" if url.startswith("http") else "Biblioteca Local")
                    artwork = meta.get("artwork_url") or ""
                    if not artwork and meta.get("coverid"):
                        artwork = f"/music/{meta['coverid']}/cover_500x500_o.jpg"
                    out["now"] = {
                        "title": meta.get("title") or sres.get("current_title") or "",
                        "artist": meta.get("artist") or "",
                        "album": meta.get("album") or "",
                        "type": (meta.get("type") or "FLC").upper(),
                        "bitrate": meta.get("bitrate") or "",
                        "samplesize": meta.get("samplesize") or "16",
                        "source": source,
                        "artwork": artwork,
                    }
                if out["mode"] == "play":
                    out["grade"] = "BIT_PERFECT" if int(sres.get("digital_volume_control", 0)) == 0 else "WARNING"
                    out["grade_label"] = "BIT-PERFECT · 44.1 kHz" if out["grade"] == "BIT_PERFECT" else "REVISAR SEÑAL"

            async with session.post(LMS_URL, json={"id": 3, "method": "slim.request", "params": ["-", ["albums", 0, 12, "sort:new", "tags:aljyS"]]}) as r:
                albs = (((await r.json()).get("result") or {}).get("albums_loop")) or []
            for a in albs:
                aid = a.get("artwork_track_id")
                src_lbl = "FLAC"
                try:
                    async with session.post(LMS_URL, json={"id": 4, "method": "slim.request", "params": ["-", ["tracks", 0, 1, f"album_id:{a.get('id')}", "tags:u"]]}) as tr:
                        tloop = (((await tr.json()).get("result") or {}).get("titles_loop")) or []
                    turl = (tloop[0].get("url") or "") if tloop else ""
                    if "/MUSICA/Variada/" in turl:
                        src_lbl = "Variada"
                    elif "/MUSICA/Musica/" in turl:
                        src_lbl = "Música"
                    elif turl.startswith("deezer://"):
                        src_lbl = "Deezer"
                except Exception:
                    pass
                out["recent_albums"].append({
                    "id": a.get("id"),
                    "album": a.get("album") or "",
                    "artist": a.get("artist") or "",
                    "artist_id": a.get("artist_id"),
                    "year": a.get("year") or "",
                    "source_label": src_lbl,
                    "artwork": f"/music/{aid}/cover_300x300_o.jpg" if aid else "/signal/aurea-icon.svg",
                })
    except Exception as e:
        out["error"] = str(e)
    return web.json_response(out)


async def api_home_control(request):
    body = await request.json()
    cmd = body.get("cmd", "")
    album_id = body.get("album_id")
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=3)) as session:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["players", 0, 10]]}) as r:
                players = (((await r.json()).get("result") or {}).get("players_loop")) or []
            local = next((p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") == "AUREA"), players[0] if players else None)
            if not local:
                return web.json_response({"ok": False, "error": "Reproductor AUREA no disponible"}, status=404)
            pid = local["playerid"]
            if cmd == "toggle":
                await session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["pause"]]})
            elif cmd == "play_album" and album_id:
                await session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["playlistcontrol", "cmd:load", f"album_id:{int(album_id)}"]]})
        return web.json_response({"ok": True})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_library_info(request):
    out = {
        "ok": True,
        "stats": {"artists": 0, "albums": 0, "songs": 0, "genres": 0, "duration_label": "0 h", "scanning": False},
        "libraries": [{"id": "", "name": "Biblioteca Completa (Todas)"}],
        "active_library_id": "",
    }
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=4)) as session:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["serverstatus", 0, 10]]}) as r:
                sr = ((await r.json()).get("result") or {})
            dur = float(sr.get("info total duration") or 0)
            hrs = int(dur // 3600)
            mins = int((dur % 3600) // 60)
            out["stats"] = {
                "artists": int(sr.get("info total artists") or 0),
                "albums": int(sr.get("info total albums") or 0),
                "songs": int(sr.get("info total songs") or 0),
                "genres": int(sr.get("info total genres") or 0),
                "duration_label": f"{hrs} h {mins:02d} m" if hrs else f"{mins} min",
                "scanning": bool(sr.get("scanning")),
            }
            async with session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": ["-", ["libraries"]]}) as r:
                lr = ((await r.json()).get("result") or {})
            for item in lr.get("folder_loop") or []:
                out["libraries"].append({"id": str(item.get("id") or ""), "name": item.get("name") or ""})

            players = sr.get("players_loop") or []
            local = next((p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") == "AUREA"), players[0] if players else None)
            if local:
                pid = local["playerid"]
                async with session.post(LMS_URL, json={"id": 3, "method": "slim.request", "params": [pid, ["libraries", "getid"]]}) as r:
                    gid = ((await r.json()).get("result") or {}).get("id")
                out["active_library_id"] = "" if not gid or str(gid) == "0" else str(gid)
    except Exception as e:
        out["error"] = str(e)
    return web.json_response(out)


async def api_library_select(request):
    body = await request.json()
    lib_id = str(body.get("id") or "").strip()
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=4)) as session:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["players", 0, 10]]}) as r:
                players = (((await r.json()).get("result") or {}).get("players_loop")) or []
            local = next((p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") == "AUREA"), players[0] if players else None)
            if not local:
                return web.json_response({"ok": False, "error": "Reproductor AUREA no encontrado"}, status=404)
            pid = local["playerid"]
            val = lib_id if lib_id else "0"
            await session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["playerpref", "libraryId", val]]})
        return web.json_response({"ok": True, "active_library_id": lib_id})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


def read_deezer_state() -> dict:
    info = {
        "ok": True,
        "configured": False,
        "quality": "FLAC 16-bit / 44.1 kHz (Hi-Fi)",
        "accounts": [],
    }
    if not DEEZER_PREFS.is_file():
        return info
    try:
        raw = DEEZER_PREFS.read_text(encoding="utf-8", errors="ignore")
        # Parse YAML safely (strip leading '---' quirks if any)
        data = yaml.safe_load(raw) or {}
        q = str(data.get("quality") or "HIRES").upper()
        info["quality"] = "FLAC 16-bit / 44.1 kHz (Hi-Fi)" if q in ("HIRES", "LOSSLESS", "FLAC") else q
        accs = data.get("accounts") or {}
        if isinstance(accs, dict):
            for uid, acc in accs.items():
                if isinstance(acc, dict):
                    raw_arl = acc.get("arl")
                    arl = raw_arl.strip() if isinstance(raw_arl, str) else ""
                    if len(arl) >= 60:
                        info["accounts"].append({
                            "id": str(acc.get("id") or uid),
                            "name": str(acc.get("name") or f"Cuenta {uid}"),
                            "active": int(acc.get("status") or 0) >= 1,
                            "arl_tail": f"•••{arl[-6:]}",
                        })
        info["configured"] = len(info["accounts"]) > 0
    except Exception as e:
        info["error"] = str(e)
    return info


async def api_deezer_get(request):
    return web.json_response(read_deezer_state())


async def api_deezer_set_arl(request):
    body = await request.json()
    arl = (body.get("arl") or "").strip()
    if not re.match(r"^[A-Za-z0-9._-]{80,320}$", arl):
        return web.json_response({"ok": False, "error": "El código ARL debe tener entre 80 y 320 caracteres alfanuméricos."}, status=400)
    settings_url = "http://127.0.0.1:9000/plugins/Deezer/settings.html"
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=18)) as session:
            csrf = ""
            async with session.get(settings_url) as gr:
                html = await gr.text()
                m = re.search(r'name=["\']pageAntiCSRFToken["\']\s+value=["\']([^"\']*)["\']', html)
                if m:
                    csrf = m.group(1)
            form = {
                "page": "PLUGIN_DEEZER_NAME",
                "addAccount": "Add/Refresh",
                "arl": arl,
                "pref_quality": "LOSSLESS",
                "pref_unfold_collection": "on",
                "pageAntiCSRFToken": csrf,
            }
            async with session.post(settings_url, data=form) as pr:
                resp_html = await pr.text()
        await asyncio.sleep(0.6)
        st = read_deezer_state()
        if not st["configured"] or "Unable to add" in resp_html:
            return web.json_response({"ok": False, "error": "Deezer rechazó el código ARL (verifica que esté vigente y sin espacios)."}, status=400)
        return web.json_response({**st, "message": "Cuenta Deezer Hi-Fi vinculada en FLAC 16/44.1"})
    except Exception as e:
        return web.json_response({"ok": False, "error": f"Error conectando con Deezer: {e}"}, status=500)


async def api_deezer_delete(request):
    body = await request.json()
    acc_id = re.sub(r"[^0-9A-Za-z_-]", "", str(body.get("id") or ""))
    if not acc_id:
        return web.json_response({"ok": False, "error": "ID de cuenta inválido"}, status=400)
    settings_url = "http://127.0.0.1:9000/plugins/Deezer/settings.html"
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=12)) as session:
            csrf = ""
            async with session.get(settings_url) as gr:
                html = await gr.text()
                m = re.search(r'name=["\']pageAntiCSRFToken["\']\s+value=["\']([^"\']*)["\']', html)
                if m:
                    csrf = m.group(1)
            form = {
                "page": "PLUGIN_DEEZER_NAME",
                f"delete_{acc_id}": "Eliminar",
                "pageAntiCSRFToken": csrf,
            }
            await session.post(settings_url, data=form)
        await asyncio.sleep(0.4)
        return web.json_response({**read_deezer_state(), "message": "Cuenta Deezer desvinculada"})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_backup(request):
    items = [
        ("/etc/camilladsp/configs", "camilladsp/configs"),
        ("/etc/camilladsp/coeffs", "camilladsp/coeffs"),
        ("/etc/camilladsp/dac_profiles.yml", "camilladsp/dac_profiles.yml"),
        ("/etc/camilladsp/aurea_ui.json", "camilladsp/aurea_ui.json"),
        ("/etc/asound.conf", "etc/asound.conf"),
        ("/var/lib/squeezeboxserver/prefs/server.prefs", "lms/prefs/server.prefs"),
        ("/var/lib/squeezeboxserver/prefs/virtualLibraries.prefs", "lms/prefs/virtualLibraries.prefs"),
        ("/var/lib/squeezeboxserver/prefs/material-skin", "lms/prefs/material-skin"),
        ("/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs", "lms/prefs/plugin/deezer.prefs"),
        ("/var/lib/squeezeboxserver/prefs/plugin/material-skin.prefs", "lms/prefs/plugin/material-skin.prefs"),
        ("/var/lib/squeezeboxserver/prefs/plugin/musicartistinfo.prefs", "lms/prefs/plugin/musicartistinfo.prefs"),
        ("/var/lib/squeezeboxserver/prefs/plugin/extensions.prefs", "lms/prefs/plugin/extensions.prefs"),
        ("/var/lib/squeezeboxserver/prefs/plugin/state.prefs", "lms/prefs/plugin/state.prefs"),
    ]
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as tf:
        for src, arcname in items:
            if os.path.exists(src):
                try:
                    tf.add(src, arcname=arcname)
                except OSError:
                    pass
    ts = datetime.datetime.now().strftime("%Y%m%d-%H%M")
    fname = f"aurea-backup-{ts}.tar.gz"
    return web.Response(
        body=buf.getvalue(),
        headers={
            "Content-Type": "application/gzip",
            "Content-Disposition": f'attachment; filename="{fname}"',
        },
    )


async def api_action(request):
    body = await request.json()
    act = body.get("action", "")
    if act == "rescan":
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=3)) as session:
            await session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["rescan"]]})
        return web.json_response({"ok": True, "message": "Actualizando cambios en la biblioteca musical..."})
    elif act == "wipecache":
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=3)) as session:
            await session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["wipecache"]]})
        return web.json_response({"ok": True, "message": "Reescaneo completo de biblioteca iniciado..."})
    elif act == "restart_audio":
        subprocess.Popen(["sudo", "/bin/systemctl", "restart", "camilladsp.service"])
        subprocess.Popen(["sudo", "/bin/systemctl", "restart", "squeezelite.service"])
        return web.json_response({"ok": True, "message": "Reiniciando motor de audio Bit-Perfect..."})
    elif act == "reboot":
        subprocess.Popen(["sudo", "/bin/systemctl", "reboot"])
        return web.json_response({"ok": True, "message": "Reiniciando AUREA..."})
    elif act == "poweroff":
        subprocess.Popen(["sudo", "/bin/systemctl", "poweroff"])
        return web.json_response({"ok": True, "message": "Apagando AUREA de forma segura..."})
    return web.json_response({"ok": False, "error": "Acción no válida"}, status=400)


async def api_discovery_get(request):
    options = [
        {"id": "0", "name": "Desactivado", "desc": "Detiene la reproducción al finalizar el álbum o cola actual"},
        {"id": "PLUGIN_DEEZER_DSTM_SMART_RADIO", "name": "Deezer Smart Radio (Estilo Roon Radio)", "desc": "Continúa automáticamente con canciones similares en FLAC 16/44.1 (respaldo local si no hay red)"},
        {"id": "PLUGIN_DEEZER_DSTM_FLOW", "name": "Deezer Flow", "desc": "Mezcla infinita personalizada basada en tu historial y favoritos de Deezer"},
        {"id": "PLUGIN_RANDOM_TITLEMIX_KEEP_GENRES", "name": "Biblioteca Local · Mismo género", "desc": "Continúa sin internet reproduciendo pistas del mismo género de tu disco"},
        {"id": "PLUGIN_RANDOM_TRACK", "name": "Biblioteca Local · Mezcla inteligente", "desc": "Explora pistas variadas de toda tu colección local automáticamente"},
    ]
    active = "0"
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=3)) as session:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["players", 0, 10]]}) as r:
                players = (((await r.json()).get("result") or {}).get("players_loop")) or []
            local = next((p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") == "AUREA"), players[0] if players else None)
            if local:
                pid = local["playerid"]
                async with session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["playerpref", "plugin.dontstopthemusic:provider", "?"]]}) as r:
                    val = ((await r.json()).get("result") or {}).get("_p2")
                if val is not None and str(val) != "":
                    active = str(val)
    except Exception:
        pass
    return web.json_response({"ok": True, "provider": active, "options": options})


async def api_discovery_set(request):
    body = await request.json()
    provider = str(body.get("provider") or "0").strip()
    allowed = {
        "0",
        "PLUGIN_DEEZER_DSTM_SMART_RADIO",
        "PLUGIN_DEEZER_DSTM_FLOW",
        "PLUGIN_RANDOM_TITLEMIX_KEEP_GENRES",
        "PLUGIN_RANDOM_TRACK",
    }
    if provider not in allowed:
        return web.json_response({"ok": False, "error": "Modo de descubrimiento inválido"}, status=400)
    try:
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=3)) as session:
            async with session.post(LMS_URL, json={"id": 1, "method": "slim.request", "params": ["-", ["players", 0, 10]]}) as r:
                players = (((await r.json()).get("result") or {}).get("players_loop")) or []
            local = next((p for p in players if str(p.get("ip", "")).startswith("127.0.0.1") or p.get("name") == "AUREA"), players[0] if players else None)
            if not local:
                return web.json_response({"ok": False, "error": "Reproductor AUREA no disponible"}, status=404)
            pid = local["playerid"]
            val = 0 if provider == "0" else provider
            await session.post(LMS_URL, json={"id": 2, "method": "slim.request", "params": [pid, ["playerpref", "plugin.dontstopthemusic:provider", val]]})
        return web.json_response({"ok": True, "provider": provider})
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_setup_status(request):
    try:
        rc, out, err = await asyncio.to_thread(run_helper, SETUP_HELPER, "status", timeout=10)
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error consultando setup"}, status=500)
        return web.json_response(json.loads(out))
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_setup_apply(request):
    body = await request.json()
    try:
        rc, out, err = await asyncio.to_thread(
            run_helper, SETUP_HELPER, "apply", stdin_text=json.dumps(body), timeout=25
        )
        if rc != 0:
            return web.json_response({"ok": False, "error": err or out or "Error aplicando setup"}, status=500)
        res = json.loads(out)
        lang = res.get("language")
        if lang in ("es", "en"):
            cur = load_appearance()
            cur["lang"] = lang
            APPEARANCE_FILE.write_text(json.dumps(cur, ensure_ascii=False, indent=2), encoding="utf-8")
            _invalidate_status_cache()
            await sync_lms_language(lang)
        return web.json_response(res)
    except Exception as e:
        return web.json_response({"ok": False, "error": str(e)}, status=500)


async def api_i18n(request):
    lang = request.match_info.get("lang", "es")
    if lang not in ("es", "en"):
        lang = "es"
    p = Path(f"/opt/hifi-signal/i18n/{lang}.json")
    if not p.is_file():
        p = Path("/opt/hifi-signal/i18n/es.json")
    return web.FileResponse(str(p), headers={"Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-cache"})


async def setup_page(request):
    return web.FileResponse("/opt/hifi-signal/setup.html", headers={"Cache-Control": "no-cache, must-revalidate"})


async def index(request):
    return web.FileResponse("/opt/hifi-signal/index.html", headers={"Cache-Control": "no-cache, must-revalidate"})


async def aurea_icon(request):
    return web.FileResponse("/opt/hifi-signal/aurea-icon.svg", headers={"Content-Type": "image/svg+xml"})


async def aurea_icon_192(request):
    return web.FileResponse("/opt/hifi-signal/aurea-icon-192.png", headers={"Content-Type": "image/png"})


async def aurea_icon_512(request):
    return web.FileResponse("/opt/hifi-signal/aurea-icon-512.png", headers={"Content-Type": "image/png"})


async def pwa_manifest(request):
    return web.FileResponse("/opt/hifi-signal/manifest.json", headers={"Content-Type": "application/manifest+json"})


async def pwa_sw(request):
    return web.FileResponse(
        "/opt/hifi-signal/sw.js",
        headers={
            "Content-Type": "application/javascript; charset=utf-8",
            "Service-Worker-Allowed": "/",
            "Cache-Control": "no-cache",
        },
    )


app = web.Application()
app.on_startup.append(start_background_tasks)
app.on_cleanup.append(cleanup_background_tasks)
app.router.add_get("/", index)
app.router.add_get("/signal", index)
app.router.add_get("/signal/", index)
app.router.add_get("/manifest.json", pwa_manifest)
app.router.add_get("/signal/manifest.json", pwa_manifest)
app.router.add_get("/sw.js", pwa_sw)
app.router.add_get("/signal/sw.js", pwa_sw)
app.router.add_get("/signal/i18n/{lang}.json", api_i18n)
app.router.add_get("/signal/aurea-icon.svg", aurea_icon)
app.router.add_get("/signal/aurea-icon-192.png", aurea_icon_192)
app.router.add_get("/signal/aurea-icon-512.png", aurea_icon_512)
app.router.add_get("/signal/setup", setup_page)
app.router.add_get("/signal/api/setup", api_setup_status)
app.router.add_post("/signal/api/setup/apply", api_setup_apply)
app.router.add_get("/signal/api/discovery", api_discovery_get)
app.router.add_post("/signal/api/discovery", api_discovery_set)
app.router.add_get("/signal/api/status", api_status)
app.router.add_post("/signal/api/config", api_select_config)
app.router.add_post("/signal/api/dac", api_select_dac)
app.router.add_get("/signal/api/wifi", api_wifi_scan)
app.router.add_post("/signal/api/wifi/connect", api_wifi_connect)
app.router.add_post("/signal/api/wifi/forget", api_wifi_forget)
app.router.add_get("/signal/api/disks", api_disks_list)
app.router.add_post("/signal/api/disks/mount", api_disks_mount)
app.router.add_post("/signal/api/disks/unmount", api_disks_unmount)
app.router.add_post("/signal/api/disks/automount", api_disks_automount)
app.router.add_post("/signal/api/disks/format", api_disks_format)
app.router.add_post("/signal/api/disks/check", api_disks_check)
app.router.add_post("/signal/api/disks/label", api_disks_label)
app.router.add_get("/signal/api/appearance", api_appearance_get)
app.router.add_post("/signal/api/appearance", api_appearance_set)
app.router.add_get("/signal/api/home", api_home_data)
app.router.add_post("/signal/api/home/control", api_home_control)
app.router.add_get("/signal/api/library", api_library_info)
app.router.add_post("/signal/api/library/select", api_library_select)
app.router.add_get("/signal/api/deezer", api_deezer_get)
app.router.add_post("/signal/api/deezer/arl", api_deezer_set_arl)
app.router.add_post("/signal/api/deezer/delete", api_deezer_delete)
app.router.add_get("/signal/api/updates", api_updates_status)
app.router.add_post("/signal/api/updates/check", api_updates_check)
app.router.add_post("/signal/api/updates/install", api_updates_install)
app.router.add_get("/signal/api/cleanup/scan", api_cleanup_scan)
app.router.add_post("/signal/api/cleanup/run", api_cleanup_run)
app.router.add_get("/signal/api/installer/disks", api_installer_disks)
app.router.add_get("/signal/api/installer/status", api_installer_status)
app.router.add_post("/signal/api/installer/start", api_installer_start)
app.router.add_get("/signal/api/backup", api_backup)
app.router.add_post("/signal/api/action", api_action)

if __name__ == "__main__":
    web.run_app(app, host="127.0.0.1", port=5055)
