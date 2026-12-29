#!/usr/bin/env python3
import datetime
import hashlib
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

CACHE_FILE = Path("/var/tmp/aurea-updates-cache.json")
JOB_FILE = Path("/var/tmp/aurea-updates-job.json")
LOG_FILE = Path("/var/tmp/aurea-updates.log")
LMS_REPO_URL = "https://lms-community.github.io/lms-server-repository/servers.json"
CDSP_REPO_URL = "https://api.github.com/repos/HEnquist/camilladsp/releases/latest"

ENV_C = dict(os.environ, LC_ALL="C", LANG="C", DEBIAN_FRONTEND="noninteractive")


def run_cmd(args, timeout=60):
    return subprocess.run(args, capture_output=True, text=True, timeout=timeout, env=ENV_C)


def fetch_json(url, timeout=12):
    req = urllib.request.Request(url, headers={"User-Agent": "AUREA-Audio-Streamer/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="ignore"))


def dpkg_gt(ver_a: str, ver_b: str) -> bool:
    if not ver_a or not ver_b or ver_a == ver_b:
        return False
    p = run_cmd(["dpkg", "--compare-versions", ver_a, "gt", ver_b], timeout=5)
    return p.returncode == 0


def pid_alive(pid) -> bool:
    if not pid:
        return False
    try:
        os.kill(int(pid), 0)
        return True
    except OSError:
        return False


def read_job_status() -> dict:
    job = {"running": False, "target": None, "state": "idle", "message": "", "log_tail": []}
    if JOB_FILE.is_file():
        try:
            data = json.loads(JOB_FILE.read_text(encoding="utf-8"))
            job.update(data)
            if job.get("running") and not pid_alive(job.get("pid")):
                job["running"] = False
                if job.get("state") == "running":
                    job["state"] = "done"
        except Exception:
            pass
    if LOG_FILE.is_file():
        try:
            lines = LOG_FILE.read_text(encoding="utf-8", errors="ignore").splitlines()
            job["log_tail"] = lines[-12:]
        except OSError:
            pass
    return job


def write_job_status(data: dict):
    JOB_FILE.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    try:
        os.chmod(JOB_FILE, 0o644)
    except OSError:
        pass


def get_installed_lms() -> str:
    p = run_cmd(["dpkg-query", "-W", "-f=${Version}", "lyrionmusicserver"], timeout=5)
    return p.stdout.strip() if p.returncode == 0 else "desconocida"


def get_installed_cdsp() -> str:
    p = run_cmd(["/usr/local/bin/camilladsp", "--version"], timeout=5)
    m = re.search(r"(\d+\.\d+\.\d+)", p.stdout or "")
    return m.group(1) if m else "desconocida"


def check_updates() -> dict:
    now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")

    # 1. Debian APT check
    apt_err = None
    apt_pkgs = []
    try:
        u = run_cmd(["apt-get", "update", "-q"], timeout=45)
        if u.returncode != 0:
            apt_err = (u.stderr or u.stdout or "Error actualizando repositorios").strip().splitlines()[-1]
        sim = run_cmd(["apt-get", "-s", "-o", "Debug::NoLocking=true", "upgrade"], timeout=30)
        for line in (sim.stdout or "").splitlines():
            # Example: Inst libc6 [2.36-9+deb12u8] (2.36-9+deb12u9 Debian-Security:12/stable-security [amd64])
            m = re.match(r"^Inst\s+(\S+)\s+(?:\[([^\]]+)\]\s+)?\(([^\s\)]+)", line)
            if m:
                apt_pkgs.append({
                    "name": m.group(1),
                    "current": m.group(2) or "",
                    "candidate": m.group(3),
                })
    except Exception as e:
        apt_err = str(e)

    # 2. Lyrion Music Server (official stable servers.json)
    lms_inst = get_installed_lms()
    lms_info = {
        "installed": lms_inst,
        "latest": lms_inst,
        "update_available": False,
        "url": None,
        "md5": None,
        "size": None,
        "error": None,
    }
    try:
        sdata = fetch_json(LMS_REPO_URL, timeout=12)
        amd64 = (sdata.get("latest") or {}).get("debamd64") or {}
        latest_ver = (amd64.get("version") or "").strip()
        if latest_ver:
            lms_info["latest"] = latest_ver
            lms_info["url"] = amd64.get("url")
            lms_info["md5"] = amd64.get("md5")
            lms_info["size"] = amd64.get("size")
            lms_info["update_available"] = dpkg_gt(latest_ver, lms_inst)
    except Exception as e:
        lms_info["error"] = f"No se pudo consultar lyrion.org: {e}"

    # 3. CamillaDSP (official GitHub latest release)
    cdsp_inst = get_installed_cdsp()
    cdsp_info = {
        "installed": cdsp_inst,
        "latest": cdsp_inst,
        "update_available": False,
        "url": None,
        "error": None,
    }
    try:
        cdata = fetch_json(CDSP_REPO_URL, timeout=12)
        tag = (cdata.get("tag_name") or "").lstrip("vV").strip()
        if tag:
            cdsp_info["latest"] = tag
            cdsp_info["url"] = cdata.get("html_url")
            cdsp_info["update_available"] = dpkg_gt(tag, cdsp_inst)
    except Exception as e:
        cdsp_info["error"] = f"No se pudo consultar GitHub: {e}"

    total_avail = len(apt_pkgs) + (1 if lms_info["update_available"] else 0) + (1 if cdsp_info["update_available"] else 0)
    res = {
        "ok": True,
        "checked_at": now,
        "total_available": total_avail,
        "reboot_required": Path("/var/run/reboot-required").exists(),
        "apt": {
            "count": len(apt_pkgs),
            "packages": apt_pkgs[:40],
            "error": apt_err,
        },
        "lms": lms_info,
        "camilladsp": cdsp_info,
    }
    CACHE_FILE.write_text(json.dumps(res, ensure_ascii=False), encoding="utf-8")
    try:
        os.chmod(CACHE_FILE, 0o644)
    except OSError:
        pass
    return res


def get_status() -> dict:
    job = read_job_status()
    cached = None
    if CACHE_FILE.is_file():
        try:
            cached = json.loads(CACHE_FILE.read_text(encoding="utf-8"))
        except Exception:
            cached = None
    return {
        "ok": True,
        "checked": cached is not None,
        "cache": cached,
        "reboot_required": Path("/var/run/reboot-required").exists(),
        "job": job,
    }


def spawn_worker(target: str):
    job = read_job_status()
    if job.get("running"):
        print(json.dumps({"ok": False, "error": "Ya hay una actualización en curso"}))
        sys.exit(1)
    LOG_FILE.write_text(f"=== Iniciando actualización ({target}) ===\n", encoding="utf-8")
    try:
        os.chmod(LOG_FILE, 0o644)
    except OSError:
        pass
    proc = subprocess.Popen(
        [sys.executable, __file__, f"_worker_{target}"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        env=ENV_C,
    )
    write_job_status({
        "running": True,
        "pid": proc.pid,
        "target": target,
        "state": "running",
        "message": "Instalando actualizaciones de Debian (manteniendo configuración AUREA)..."
        if target == "apt"
        else "Descargando e instalando Lyrion Music Server...",
    })
    print(json.dumps({"ok": True, "message": "Actualización iniciada en segundo plano"}))


def run_worker_apt():
    try:
        with LOG_FILE.open("a", encoding="utf-8") as log:
            p = subprocess.run(
                [
                    "apt-get",
                    "upgrade",
                    "-y",
                    "-o",
                    "Dpkg::Options::=--force-confdef",
                    "-o",
                    "Dpkg::Options::=--force-confold",
                ],
                stdout=log,
                stderr=subprocess.STDOUT,
                env=ENV_C,
                timeout=900,
            )
            log.write(f"\n=== Código de salida: {p.returncode} ===\n")
        check_updates()
        if p.returncode == 0:
            msg = "Sistema actualizado correctamente."
            if Path("/var/run/reboot-required").exists():
                msg += " Se actualizó el kernel: reinicia AUREA cuando puedas."
            write_job_status({"running": False, "pid": None, "target": "apt", "state": "done", "message": msg})
        else:
            write_job_status({"running": False, "pid": None, "target": "apt", "state": "error", "message": "Error durante apt-get upgrade. Revisa el registro."})
    except Exception as e:
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\nERROR: {e}\n")
        write_job_status({"running": False, "pid": None, "target": "apt", "state": "error", "message": str(e)})


def run_worker_lms():
    tmp_deb = Path("/tmp/aurea-lms-update.deb")
    try:
        sdata = fetch_json(LMS_REPO_URL, timeout=15)
        amd64 = (sdata.get("latest") or {}).get("debamd64") or {}
        url = amd64.get("url")
        expected_md5 = (amd64.get("md5") or "").lower().strip()
        ver = amd64.get("version") or ""
        if not url or not url.startswith("https://downloads.lms-community.org/"):
            raise RuntimeError("URL de descarga de LMS inválida")

        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"Descargando Lyrion Music Server {ver} ({amd64.get('size', '')})...\n")
            log.flush()
            req = urllib.request.Request(url, headers={"User-Agent": "AUREA-Audio-Streamer/1.0"})
            h = hashlib.md5()
            with urllib.request.urlopen(req, timeout=180) as resp, tmp_deb.open("wb") as out:
                while True:
                    chunk = resp.read(65536)
                    if not chunk:
                        break
                    out.write(chunk)
                    h.update(chunk)
            got_md5 = h.hexdigest().lower()
            if expected_md5 and got_md5 != expected_md5:
                raise RuntimeError(f"Checksum MD5 no coincide ({got_md5} != {expected_md5})")
            log.write("Checksum MD5 verificado correctamente. Instalando paquete .deb...\n")
            log.flush()
            p = subprocess.run(
                [
                    "apt-get",
                    "install",
                    "-y",
                    "-o",
                    "Dpkg::Options::=--force-confdef",
                    "-o",
                    "Dpkg::Options::=--force-confold",
                    str(tmp_deb),
                ],
                stdout=log,
                stderr=subprocess.STDOUT,
                env=ENV_C,
                timeout=300,
            )
            log.write(f"\n=== Código de salida: {p.returncode} ===\n")
        tmp_deb.unlink(missing_ok=True)
        check_updates()
        if p.returncode == 0:
            write_job_status({"running": False, "pid": None, "target": "lms", "state": "done", "message": f"Lyrion Music Server actualizado a v{ver}."})
        else:
            write_job_status({"running": False, "pid": None, "target": "lms", "state": "error", "message": "Error instalando el paquete .deb de LMS."})
    except Exception as e:
        tmp_deb.unlink(missing_ok=True)
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\nERROR: {e}\n")
        write_job_status({"running": False, "pid": None, "target": "lms", "state": "error", "message": str(e)})


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status":
        print(json.dumps(get_status(), ensure_ascii=False))
    elif cmd == "check":
        res = check_updates()
        res["job"] = read_job_status()
        print(json.dumps(res, ensure_ascii=False))
    elif cmd == "upgrade-apt":
        spawn_worker("apt")
    elif cmd == "upgrade-lms":
        spawn_worker("lms")
    elif cmd == "_worker_apt":
        run_worker_apt()
    elif cmd == "_worker_lms":
        run_worker_lms()
    else:
        print(json.dumps({"ok": False, "error": "Comando desconocido"}))
        sys.exit(2)


if __name__ == "__main__":
    main()
