#!/usr/bin/env python3
"""AUREA Safe System Cleanup & SSD Maintenance Tool (root-only via sudoers)."""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ENV = dict(os.environ, LC_ALL="C", LANG="C", PATH="/usr/sbin:/usr/bin:/sbin:/bin")
JOURNAL_KEEP_BYTES = 8 * 1024 * 1024
TEMP_MIN_AGE_SEC = 86400  # 24 hours
ROTATED_LOG_RE = re.compile(r"(\.gz|\.old|\.\d+)$", re.IGNORECASE)
LMS_SAFE_TEMP_DIRS = [
    Path("/var/lib/squeezeboxserver/cache/templates"),
    Path("/var/lib/squeezeboxserver/cache/tmp"),
    Path("/var/lib/squeezeboxserver/cache/DownloadedPlugins"),
    Path("/var/lib/squeezeboxserver/cache/updates"),
]


def run_cmd(args, timeout=45):
    return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=timeout)


def dir_size_bytes(path: Path) -> int:
    total = 0
    if not path.exists():
        return 0
    if path.is_file() or path.is_symlink():
        try:
            return path.lstat().st_size
        except OSError:
            return 0
    for root, _, files in os.walk(path, followlinks=False):
        for fn in files:
            try:
                total += os.lstat(os.path.join(root, fn)).st_size
            except OSError:
                pass
    return total


def scan_apt():
    apt_dir = Path("/var/cache/apt")
    arch = apt_dir / "archives"
    total = 0
    count = 0
    if arch.is_dir():
        for p in arch.iterdir():
            if p.is_file() and p.name.endswith(".deb"):
                try:
                    total += p.stat().st_size
                    count += 1
                except OSError:
                    pass
        partial = arch / "partial"
        if partial.is_dir():
            for p in partial.iterdir():
                if p.is_file():
                    try:
                        total += p.stat().st_size
                        count += 1
                    except OSError:
                        pass
    for cache_bin in ("pkgcache.bin", "srcpkgcache.bin"):
        fp = apt_dir / cache_bin
        if fp.is_file():
            try:
                total += fp.stat().st_size
                count += 1
            except OSError:
                pass
    return {"bytes": total, "mb": round(total / (1024 * 1024), 1), "count": count}


def list_cleanable_logs():
    files = []
    # Nginx access logs (access_log is off in AUREA)
    nginx_dir = Path("/var/log/nginx")
    if nginx_dir.is_dir():
        for p in nginx_dir.iterdir():
            if p.is_file() and p.name.startswith("access.log"):
                files.append(p)
    # Rotated logs across /var/log (excluding journal & installer handled separately)
    log_root = Path("/var/log")
    if log_root.is_dir():
        for root, dirs, fnames in os.walk(log_root, followlinks=False):
            dirs[:] = [d for d in dirs if d not in ("journal", "installer")]
            for fn in fnames:
                if ROTATED_LOG_RE.search(fn):
                    fp = Path(root) / fn
                    if fp not in files:
                        files.append(fp)
    return files


def scan_logs():
    journal_dir = Path("/var/log/journal")
    journal_bytes = dir_size_bytes(journal_dir)
    # Active journal files (system.journal, user-*.journal) cannot be vacuumed below their current chunk without rotation;
    # count archived journal files (*@*.journal) plus active size above 16 MB as reclaimable.
    journal_reclaim = 0
    if journal_dir.is_dir():
        active_bytes = 0
        for root, _, files in os.walk(journal_dir, followlinks=False):
            for fn in files:
                fp = os.path.join(root, fn)
                try:
                    sz = os.lstat(fp).st_size
                except OSError:
                    continue
                if "@" in fn and fn.endswith(".journal"):
                    journal_reclaim += sz
                elif fn.endswith(".journal"):
                    active_bytes += sz
        if active_bytes > 16 * 1024 * 1024:
            journal_reclaim += active_bytes - 16 * 1024 * 1024
    installer_bytes = dir_size_bytes(Path("/var/log/installer"))
    rotated_bytes = 0
    rotated_files = list_cleanable_logs()
    for fp in rotated_files:
        try:
            rotated_bytes += fp.stat().st_size
        except OSError:
            pass
    total = journal_reclaim + installer_bytes + rotated_bytes
    return {
        "bytes": total,
        "mb": round(total / (1024 * 1024), 1),
        "journal_mb": round(journal_bytes / (1024 * 1024), 1),
        "installer_mb": round(installer_bytes / (1024 * 1024), 1),
        "rotated_mb": round(rotated_bytes / (1024 * 1024), 1),
        "rotated_count": len(rotated_files),
    }


def list_stale_temp_files():
    now = time.time()
    out = []
    skip_prefixes = ("systemd-private-", "hifi-", "aurea-", ".X", ".ICE", ".font")
    for base in (Path("/tmp"), Path("/var/tmp")):
        if not base.is_dir():
            continue
        for entry in base.iterdir():
            if any(entry.name.startswith(sp) for sp in skip_prefixes):
                continue
            if entry.is_symlink():
                continue
            if entry.is_file():
                try:
                    st = entry.stat()
                    if (now - st.st_mtime) >= TEMP_MIN_AGE_SEC:
                        out.append((entry, st.st_size))
                except OSError:
                    pass
    return out


def scan_temp():
    items = list_stale_temp_files()
    total = sum(sz for _, sz in items)
    return {"bytes": total, "mb": round(total / (1024 * 1024), 1), "count": len(items)}


def scan_lms_temp():
    total = 0
    count = 0
    for d in LMS_SAFE_TEMP_DIRS:
        if d.is_dir():
            for root, _, files in os.walk(d, followlinks=False):
                for fn in files:
                    try:
                        total += os.lstat(os.path.join(root, fn)).st_size
                        count += 1
                    except OSError:
                        pass
    return {"bytes": total, "mb": round(total / (1024 * 1024), 1), "count": count}


def scan_ram_cache():
    mem = {}
    try:
        for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                parts = v.strip().split()
                if parts and parts[0].isdigit():
                    mem[k] = int(parts[0]) * 1024
    except OSError:
        pass
    cached = mem.get("Cached", 0) + mem.get("Buffers", 0)
    mlocked = mem.get("Mlocked", 0)
    reclaimable = max(0, cached - mlocked)
    return {
        "bytes": reclaimable,
        "mb": round(reclaimable / (1024 * 1024), 1),
        "mlocked_mb": round(mlocked / (1024 * 1024), 1),
    }


def scan_root_disk():
    st = os.statvfs("/")
    total = st.f_blocks * st.f_frsize
    used = max(0, (st.f_blocks - st.f_bfree) * st.f_frsize)
    free = st.f_bavail * st.f_frsize
    usable = used + free
    pct = round((used / usable) * 100.0, 1) if usable > 0 else 0.0
    return {
        "used_gb": round(used / (1024 ** 3), 2),
        "free_gb": round(free / (1024 ** 3), 2),
        "total_gb": round(total / (1024 ** 3), 2),
        "pct": pct,
    }


def do_scan():
    apt = scan_apt()
    logs = scan_logs()
    temp = scan_temp()
    lms_temp = scan_lms_temp()
    ram = scan_ram_cache()
    safe_bytes = apt["bytes"] + logs["bytes"] + temp["bytes"]
    return {
        "ok": True,
        "apt": apt,
        "logs": logs,
        "temp": temp,
        "lms_temp": lms_temp,
        "ram": ram,
        "safe_total_mb": round(safe_bytes / (1024 * 1024), 1),
        "disk_root": scan_root_disk(),
    }


def do_clean(flags):
    before = do_scan()
    actions = []
    freed_disk_bytes = 0
    trim_msg = None
    ram_before_mb = before["ram"]["mb"]
    ram_freed_mb = 0.0

    if "--apt" in flags:
        b0 = before["apt"]["bytes"]
        run_cmd(["apt-get", "-q", "clean"], timeout=30)
        for cache_bin in ("pkgcache.bin", "srcpkgcache.bin"):
            fp = Path("/var/cache/apt") / cache_bin
            if fp.is_file():
                try:
                    fp.unlink()
                except OSError:
                    pass
        b1 = scan_apt()["bytes"]
        diff = max(0, b0 - b1)
        freed_disk_bytes += diff
        actions.append({"key": "apt", "label": "Caché APT", "freed_mb": round(diff / (1024 * 1024), 1)})

    if "--logs" in flags:
        b0 = dir_size_bytes(Path("/var/log/journal")) + dir_size_bytes(Path("/var/log/installer"))
        for fp in list_cleanable_logs():
            try:
                b0 += fp.stat().st_size
            except OSError:
                pass
        run_cmd(["journalctl", "--rotate"], timeout=15)
        run_cmd(["journalctl", "--vacuum-size=8M"], timeout=20)
        inst = Path("/var/log/installer")
        if inst.is_dir():
            shutil.rmtree(inst, ignore_errors=True)
        for fp in list_cleanable_logs():
            try:
                if fp.name == "access.log":
                    fp.write_text("", encoding="utf-8")
                else:
                    fp.unlink()
            except OSError:
                pass
        b1 = dir_size_bytes(Path("/var/log/journal")) + dir_size_bytes(Path("/var/log/installer"))
        for fp in list_cleanable_logs():
            try:
                b1 += fp.stat().st_size
            except OSError:
                pass
        diff = max(0, b0 - b1)
        freed_disk_bytes += diff
        actions.append({"key": "logs", "label": "Registros antiguos", "freed_mb": round(diff / (1024 * 1024), 1)})

    if "--temp" in flags:
        removed = 0
        for fp, sz in list_stale_temp_files():
            try:
                fp.unlink()
                removed += sz
            except OSError:
                pass
        freed_disk_bytes += removed
        actions.append({"key": "temp", "label": "Temporales antiguos", "freed_mb": round(removed / (1024 * 1024), 1)})

    if "--lms-temp" in flags:
        b0 = before["lms_temp"]["bytes"]
        for d in LMS_SAFE_TEMP_DIRS:
            if not d.is_dir():
                continue
            for child in list(d.iterdir()):
                try:
                    if child.is_dir() and not child.is_symlink():
                        shutil.rmtree(child, ignore_errors=True)
                    else:
                        child.unlink()
                except OSError:
                    pass
        b1 = scan_lms_temp()["bytes"]
        diff = max(0, b0 - b1)
        freed_disk_bytes += diff
        actions.append({"key": "lms_temp", "label": "Caché temporal LMS", "freed_mb": round(diff / (1024 * 1024), 1)})

    if "--ram" in flags:
        try:
            os.sync()
            Path("/proc/sys/vm/drop_caches").write_text("1\n", encoding="utf-8")
            time.sleep(0.2)
            ram_after_mb = scan_ram_cache()["mb"]
            ram_freed_mb = round(max(0.0, ram_before_mb - ram_after_mb), 1)
            actions.append({"key": "ram", "label": "Caché de archivos RAM", "freed_mb": ram_freed_mb})
        except OSError:
            pass

    if "--trim" in flags:
        r = run_cmd(["fstrim", "-v", "/"], timeout=60)
        if r.returncode == 0:
            trim_msg = (r.stdout or "TRIM completado en /").strip()
        else:
            trim_msg = "SSD TRIM omitido (almacenamiento sin soporte TRIM)"

    after = do_scan()
    return {
        "ok": True,
        "freed_disk_mb": round(freed_disk_bytes / (1024 * 1024), 1),
        "ram_freed_mb": ram_freed_mb,
        "trim": trim_msg,
        "actions": actions,
        "scan": after,
    }


def main():
    if len(sys.argv) < 2:
        sys.stderr.write("Uso: hifi-cleanup.sh <scan|clean> [flags]\n")
        sys.exit(2)
    cmd = sys.argv[1]
    if cmd == "scan":
        print(json.dumps(do_scan(), ensure_ascii=False))
    elif cmd == "clean":
        allowed = {"--apt", "--logs", "--temp", "--lms-temp", "--ram", "--trim"}
        flags = [a for a in sys.argv[2:] if a in allowed]
        if not flags:
            flags = ["--apt", "--logs", "--temp", "--trim"]
        print(json.dumps(do_clean(flags), ensure_ascii=False))
    else:
        sys.stderr.write("Comando no soportado\n")
        sys.exit(2)


if __name__ == "__main__":
    main()
