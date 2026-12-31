#!/usr/bin/env python3
import datetime
import hashlib
import json
import os
import pwd
import grp
import re
import shutil
import subprocess
import sys
import tarfile
import urllib.request
from pathlib import Path

CACHE_FILE = Path("/var/tmp/aurea-updates-cache.json")
JOB_FILE = Path("/var/tmp/aurea-updates-job.json")
LOG_FILE = Path("/var/tmp/aurea-updates.log")
AUREA_VERSION_FILE = Path("/etc/aurea-version")
AUREA_REPO_URL = "https://api.github.com/repos/cejas999/aurea/releases/latest"
AUREA_TARBALL_TMPL = "https://github.com/cejas999/aurea/archive/refs/tags/{tag}.tar.gz"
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
    job = {
        "running": False,
        "target": None,
        "state": "idle",
        "step": "",
        "step_idx": 0,
        "total_steps": 4,
        "percent": 0,
        "message": "",
        "log_tail": [],
    }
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


def get_installed_aurea() -> str:
    if AUREA_VERSION_FILE.is_file():
        v = AUREA_VERSION_FILE.read_text(encoding="utf-8", errors="ignore").strip().lstrip("vV")
        if v:
            return v
    return "1.3.1"


def get_installed_lms() -> str:
    p = run_cmd(["dpkg-query", "-W", "-f=${Version}", "lyrionmusicserver"], timeout=5)
    return p.stdout.strip() if p.returncode == 0 else "desconocida"


def get_installed_cdsp() -> str:
    p = run_cmd(["/usr/local/bin/camilladsp", "--version"], timeout=5)
    m = re.search(r"(\d+\.\d+\.\d+)", p.stdout or "")
    return m.group(1) if m else "desconocida"


def check_updates() -> dict:
    now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")

    # 0. AUREA OS (official GitHub OTA release)
    aurea_inst = get_installed_aurea()
    aurea_info = {
        "installed": aurea_inst,
        "latest": aurea_inst,
        "tag": f"v{aurea_inst}",
        "update_available": False,
        "url": "https://github.com/cejas999/aurea/releases",
        "notes": "",
        "error": None,
    }
    try:
        adata = fetch_json(AUREA_REPO_URL, timeout=12)
        raw_tag = (adata.get("tag_name") or "").strip()
        latest_ver = raw_tag.lstrip("vV").strip()
        if latest_ver:
            aurea_info["latest"] = latest_ver
            aurea_info["tag"] = raw_tag
            aurea_info["url"] = adata.get("html_url") or aurea_info["url"]
            aurea_info["notes"] = (adata.get("name") or "").strip()
            aurea_info["update_available"] = dpkg_gt(latest_ver, aurea_inst)
    except Exception as e:
        aurea_info["error"] = f"No se pudo consultar GitHub AUREA: {e}"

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

    total_avail = (
        (1 if aurea_info["update_available"] else 0)
        + len(apt_pkgs)
        + (1 if lms_info["update_available"] else 0)
        + (1 if cdsp_info["update_available"] else 0)
    )
    res = {
        "ok": True,
        "checked_at": now,
        "total_available": total_avail,
        "reboot_required": Path("/var/run/reboot-required").exists(),
        "aurea": aurea_info,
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


def get_rollback_info() -> dict:
    backup_dir = Path("/var/backups/aurea-ota-prev")
    ver_file = backup_dir / "version"
    has_files = backup_dir.is_dir() and any(
        (backup_dir / n).is_file() for n in ("custom.js", "index.html", "app.py")
    )
    prev_ver = ""
    if ver_file.is_file():
        prev_ver = ver_file.read_text(encoding="utf-8", errors="ignore").strip().lstrip("vV")
    return {"backup_available": bool(has_files), "prev_version": prev_ver}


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
        "rollback": get_rollback_info(),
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
    msg_map = {
        "aurea": "Descargando e instalando actualización OTA de AUREA OS (preservando tus ajustes)...",
        "rollback": "Revirtiendo a la versión anterior de AUREA OS...",
        "apt": "Instalando actualizaciones de Debian (manteniendo configuración AUREA)...",
        "lms": "Descargando e instalando Lyrion Music Server...",
    }
    write_job_status({
        "running": True,
        "pid": proc.pid,
        "target": target,
        "state": "running",
        "step": "1/4",
        "step_idx": 1,
        "total_steps": 4,
        "percent": 8,
        "message": msg_map.get(target, "Actualizando..."),
    })
    print(json.dumps({"ok": True, "message": "Actualización iniciada en segundo plano"}))


def run_worker_apt():
    pid = os.getpid()
    def upd(step_idx: int, pct: int, msg: str):
        write_job_status({
            "running": True, "pid": pid, "target": "apt", "state": "running",
            "step": f"{step_idx}/4", "step_idx": step_idx, "total_steps": 4,
            "percent": pct, "message": msg,
        })
    try:
        upd(1, 15, "Preparando actualización de paquetes Debian 12...")
        proc = subprocess.Popen(
            [
                "apt-get", "upgrade", "-y",
                "-o", "Dpkg::Options::=--force-confdef",
                "-o", "Dpkg::Options::=--force-confold",
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=ENV_C, bufsize=1,
        )
        pct = 25
        with LOG_FILE.open("a", encoding="utf-8") as log:
            for line in proc.stdout:
                log.write(line)
                log.flush()
                s = line.strip()
                if s.startswith(("Get:", "Fetched")):
                    pct = min(45, pct + 2)
                    upd(2, pct, "Descargando paquetes de Debian 12...")
                elif s.startswith(("Unpacking", "Preparing to unpack")):
                    pct = min(72, max(48, pct + 2))
                    upd(3, pct, "Desempaquetando e instalando paquetes...")
                elif s.startswith(("Setting up", "Processing triggers")):
                    pct = min(88, max(72, pct + 2))
                    upd(3, pct, "Configurando paquetes instalados...")
            rc = proc.wait(timeout=900)
            log.write(f"\n=== Código de salida: {rc} ===\n")
        upd(4, 94, "Verificando estado del sistema...")
        check_updates()
        if rc == 0:
            msg = "Sistema actualizado correctamente."
            if Path("/var/run/reboot-required").exists():
                msg += " Se actualizó el kernel: reinicia AUREA cuando puedas."
            write_job_status({"running": False, "pid": None, "target": "apt", "state": "done", "step": "4/4", "step_idx": 4, "total_steps": 4, "percent": 100, "message": msg})
        else:
            write_job_status({"running": False, "pid": None, "target": "apt", "state": "error", "step": "error", "step_idx": 0, "total_steps": 4, "percent": 0, "message": "Error durante apt-get upgrade. Revisa el registro."})
    except Exception as e:
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\nERROR: {e}\n")
        write_job_status({"running": False, "pid": None, "target": "apt", "state": "error", "step": "error", "step_idx": 0, "total_steps": 4, "percent": 0, "message": str(e)})


def run_worker_lms():
    tmp_deb = Path("/tmp/aurea-lms-update.deb")
    pid = os.getpid()
    def upd(step_idx: int, pct: int, msg: str):
        write_job_status({
            "running": True, "pid": pid, "target": "lms", "state": "running",
            "step": f"{step_idx}/4", "step_idx": step_idx, "total_steps": 4,
            "percent": pct, "message": msg,
        })
    try:
        upd(1, 10, "Consultando nueva versión en lyrion.org...")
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
            upd(2, 18, f"Descargando Lyrion Music Server v{ver}...")
            req = urllib.request.Request(url, headers={"User-Agent": "AUREA-Audio-Streamer/1.0"})
            h = hashlib.md5()
            downloaded = 0
            with urllib.request.urlopen(req, timeout=180) as resp, tmp_deb.open("wb") as out:
                total_len = int(resp.headers.get("Content-Length") or 0)
                last_pct = 18
                while True:
                    chunk = resp.read(65536)
                    if not chunk:
                        break
                    out.write(chunk)
                    h.update(chunk)
                    downloaded += len(chunk)
                    if total_len > 0:
                        np = 18 + int((downloaded / total_len) * 42)
                        if np >= last_pct + 4:
                            last_pct = np
                            upd(2, min(60, np), f"Descargando Lyrion Music Server v{ver} ({int(downloaded/1048576)} MB)...")
            got_md5 = h.hexdigest().lower()
            if expected_md5 and got_md5 != expected_md5:
                raise RuntimeError(f"Checksum MD5 no coincide ({got_md5} != {expected_md5})")
            log.write("Checksum MD5 verificado correctamente. Instalando paquete .deb...\n")
            log.flush()
            upd(3, 68, f"MD5 verificado · Instalando Lyrion Music Server v{ver}...")
            p = subprocess.run(
                [
                    "apt-get", "install", "-y",
                    "-o", "Dpkg::Options::=--force-confdef",
                    "-o", "Dpkg::Options::=--force-confold",
                    str(tmp_deb),
                ],
                stdout=log, stderr=subprocess.STDOUT, env=ENV_C, timeout=300,
            )
            log.write(f"\n=== Código de salida: {p.returncode} ===\n")
        tmp_deb.unlink(missing_ok=True)
        upd(4, 94, "Verificando estado del servicio LMS...")
        check_updates()
        if p.returncode == 0:
            write_job_status({"running": False, "pid": None, "target": "lms", "state": "done", "step": "4/4", "step_idx": 4, "total_steps": 4, "percent": 100, "message": f"Lyrion Music Server actualizado a v{ver}."})
        else:
            write_job_status({"running": False, "pid": None, "target": "lms", "state": "error", "step": "error", "step_idx": 0, "total_steps": 4, "percent": 0, "message": "Error instalando el paquete .deb de LMS."})
    except Exception as e:
        tmp_deb.unlink(missing_ok=True)
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\nERROR: {e}\n")
        write_job_status({"running": False, "pid": None, "target": "lms", "state": "error", "step": "error", "step_idx": 0, "total_steps": 4, "percent": 0, "message": str(e)})


def _install_file(src: Path, dst: Path, mode: int, user: str, group: str) -> bool:
    """Copy src -> dst preserving atomic replace; returns True if content changed."""
    new_bytes = src.read_bytes()
    if dst.is_file():
        try:
            if dst.read_bytes() == new_bytes:
                return False
        except OSError:
            pass
    dst.parent.mkdir(parents=True, exist_ok=True)
    tmp = dst.with_name(dst.name + ".ota-tmp")
    tmp.write_bytes(new_bytes)
    os.chmod(tmp, mode)
    uid = pwd.getpwnam(user).pw_uid
    gid = grp.getgrnam(group).gr_gid
    os.chown(tmp, uid, gid)
    os.replace(tmp, dst)
    return True


def run_worker_aurea():
    tmp_tar = Path("/tmp/aurea-ota.tar.gz")
    tmp_dir = Path("/tmp/aurea-ota-extract")
    backup_dir = Path("/var/backups/aurea-ota-prev")
    pid = os.getpid()
    def upd(step_idx: int, pct: int, msg: str):
        write_job_status({
            "running": True, "pid": pid, "target": "aurea", "state": "running",
            "step": f"{step_idx}/4", "step_idx": step_idx, "total_steps": 4,
            "percent": pct, "message": msg,
        })
    try:
        upd(1, 12, "Consultando última versión OTA de AUREA OS en GitHub...")
        adata = fetch_json(AUREA_REPO_URL, timeout=15)
        raw_tag = (adata.get("tag_name") or "").strip()
        ver = raw_tag.lstrip("vV").strip()
        if not re.match(r"^v?[0-9]+\.[0-9]+(\.[0-9]+)?([a-z0-9._-]*)?$", raw_tag, re.IGNORECASE):
            raise RuntimeError(f"Etiqueta de versión inválida: {raw_tag}")
        tar_url = AUREA_TARBALL_TMPL.format(tag=raw_tag)

        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"Descargando AUREA OS {raw_tag} desde GitHub...\n")
            log.flush()
            upd(1, 28, f"Descargando paquete OTA AUREA OS {raw_tag}...")
            req = urllib.request.Request(tar_url, headers={"User-Agent": "AUREA-Audio-Streamer/1.4"})
            with urllib.request.urlopen(req, timeout=120) as resp, tmp_tar.open("wb") as out:
                while True:
                    chunk = resp.read(65536)
                    if not chunk:
                        break
                    out.write(chunk)
            size_kb = tmp_tar.stat().st_size // 1024
            log.write(f"Paquete OTA descargado ({size_kb} KB). Validando contenido...\n")
            log.flush()
            upd(2, 48, f"Validando sintaxis ({size_kb} KB) y creando respaldo para Rollback...")

            shutil.rmtree(tmp_dir, ignore_errors=True)
            tmp_dir.mkdir(parents=True, exist_ok=True)
            with tarfile.open(tmp_tar, "r:gz") as tf:
                for member in tf.getmembers():
                    if member.islnk() or member.issym():
                        continue
                    target_path = (tmp_dir / member.name).resolve()
                    if not str(target_path).startswith(str(tmp_dir.resolve())):
                        raise RuntimeError("Ruta insegura detectada en paquete OTA")
                    tf.extract(member, tmp_dir)

            roots = [p for p in tmp_dir.iterdir() if p.is_dir()]
            if not roots:
                raise RuntimeError("El paquete OTA no contiene directorio raíz")
            src_root = roots[0]

            required = [
                "backend/app.py",
                "backend/index.html",
                "ui/custom.js",
                "ui/aurea.css",
                "scripts/hifi-updates.sh",
            ]
            for rel in required:
                if not (src_root / rel).is_file():
                    raise RuntimeError(f"Archivo requerido faltante en OTA: {rel}")

            # Syntax check before installing
            chk = run_cmd([sys.executable, "-m", "py_compile", str(src_root / "backend/app.py")], timeout=15)
            if chk.returncode != 0:
                raise RuntimeError(f"Error de sintaxis en app.py: {chk.stderr}")

            # Backup current live files for safe rollback
            shutil.rmtree(backup_dir, ignore_errors=True)
            backup_dir.mkdir(parents=True, exist_ok=True)
            (backup_dir / "version").write_text(get_installed_aurea() + "\n", encoding="utf-8")
            for p in [
                Path("/opt/hifi-signal/app.py"),
                Path("/opt/hifi-signal/index.html"),
                Path("/var/lib/squeezeboxserver/prefs/material-skin/custom.js"),
                Path("/var/lib/squeezeboxserver/prefs/material-skin/css/desktop.css"),
                Path("/var/lib/squeezeboxserver/prefs/material-skin/css/mobile.css"),
                Path("/etc/default/lyrionmusicserver"),
            ]:
                if p.is_file():
                    shutil.copy2(p, backup_dir / p.name)

            # Safe file map (NEVER touches Wi-Fi, Deezer ARL, hostname, CamillaDSP user configs or music)
            sbin_scripts = {
                "aurea-build-image.sh",
                "aurea-firstboot.sh",
                "aurea-hw-profile.sh",
                "aurea-install-disk.sh",
                "aurea-setup.sh",
                "aurea-splash.py",
            }
            updated = []
            need_daemon_reload = False
            need_lms_restart = False
            need_signal_restart = False

            # 1. UI (Material Skin overlay)
            upd(3, 68, f"Instalando interfaz, panel y scripts de AUREA v{ver}...")
            ui_targets = [
                (src_root / "ui/custom.js", Path("/var/lib/squeezeboxserver/prefs/material-skin/custom.js")),
                (src_root / "ui/aurea.css", Path("/var/lib/squeezeboxserver/prefs/material-skin/css/desktop.css")),
                (src_root / "ui/aurea.css", Path("/var/lib/squeezeboxserver/prefs/material-skin/css/mobile.css")),
            ]
            for s, d in ui_targets:
                if s.is_file() and _install_file(s, d, 0o644, "squeezeboxserver", "nogroup"):
                    updated.append(str(d))

            # 2. Backend web app (/opt/hifi-signal)
            for fname in ("app.py", "index.html", "setup.html", "aurea-icon.svg", "aurea-icon-192.png", "aurea-icon-512.png", "manifest.json", "sw.js"):
                s = src_root / "backend" / fname
                d = Path("/opt/hifi-signal") / fname
                if s.is_file() and _install_file(s, d, 0o644, "audio", "audio"):
                    updated.append(str(d))
                    if fname == "app.py":
                        need_signal_restart = True

            # 2b. Multi-language i18n JSON packs (/opt/hifi-signal/i18n)
            i18n_dir = src_root / "backend/i18n"
            if i18n_dir.is_dir():
                for s in sorted(i18n_dir.glob("*.json")):
                    d = Path("/opt/hifi-signal/i18n") / s.name
                    if _install_file(s, d, 0o644, "audio", "audio"):
                        updated.append(str(d))

            # 3. System scripts (/usr/local/bin and /usr/local/sbin)
            scripts_dir = src_root / "scripts"
            if scripts_dir.is_dir():
                for s in sorted(scripts_dir.iterdir()):
                    if s.is_file() and s.suffix in (".sh", ".py"):
                        dst_dir = Path("/usr/local/sbin") if s.name in sbin_scripts else Path("/usr/local/bin")
                        d = dst_dir / s.name
                        if _install_file(s, d, 0o755, "root", "root"):
                            updated.append(str(d))

            # 4. Safe system configs (LMS defaults, modprobe, udev, sysctl)
            lms_def = src_root / "config/default-lyrionmusicserver"
            if lms_def.is_file() and _install_file(lms_def, Path("/etc/default/lyrionmusicserver"), 0o644, "root", "root"):
                updated.append("/etc/default/lyrionmusicserver")
                need_lms_restart = True

            sysctl_cfg = src_root / "config/sysctl-99-hifi-audio.conf"
            if sysctl_cfg.is_file() and _install_file(sysctl_cfg, Path("/etc/sysctl.d/99-hifi-audio.conf"), 0o644, "root", "root"):
                updated.append("/etc/sysctl.d/99-hifi-audio.conf")
                run_cmd(["sysctl", "--system"], timeout=15)

            journald_cfg = src_root / "config/journald-hifi-limit.conf"
            if journald_cfg.is_file() and _install_file(journald_cfg, Path("/etc/systemd/journald.conf.d/hifi-limit.conf"), 0o644, "root", "root"):
                updated.append("/etc/systemd/journald.conf.d/hifi-limit.conf")
                run_cmd(["systemctl", "restart", "systemd-journald.service"], timeout=15)

            early_splash = src_root / "config/initramfs-aurea-early"
            if early_splash.is_file() and _install_file(early_splash, Path("/usr/local/share/aurea/initramfs-aurea-early"), 0o755, "root", "root"):
                updated.append("/usr/local/share/aurea/initramfs-aurea-early")

            grub_cfg = src_root / "config/grub-aurea"
            if grub_cfg.is_file() and _install_file(grub_cfg, Path("/etc/default/grub"), 0o644, "root", "root"):
                updated.append("/etc/default/grub")
                run_cmd(["update-grub"], timeout=60)

            for sub, dst_base in (("config/modprobe", "/etc/modprobe.d"), ("config/udev", "/etc/udev/rules.d")):
                sdir = src_root / sub
                if sdir.is_dir():
                    for s in sorted(sdir.iterdir()):
                        if s.is_file():
                            d = Path(dst_base) / s.name
                            if _install_file(s, d, 0o644, "root", "root"):
                                updated.append(str(d))

            # 5. Systemd units (.service, .timer, .socket)
            sd_dir = src_root / "systemd"
            if sd_dir.is_dir():
                for s in sorted(sd_dir.iterdir()):
                    if s.is_file() and s.suffix in (".service", ".timer", ".socket"):
                        d = Path("/etc/systemd/system") / s.name
                        if _install_file(s, d, 0o644, "root", "root"):
                            updated.append(str(d))
                            need_daemon_reload = True

            AUREA_VERSION_FILE.write_text(ver + "\n", encoding="utf-8")
            os.chmod(AUREA_VERSION_FILE, 0o644)

            if need_daemon_reload:
                run_cmd(["systemctl", "daemon-reload"], timeout=20)
            if Path("/etc/systemd/system/camillagui-proxy.socket").is_file():
                if run_cmd(["systemctl", "is-active", "--quiet", "camillagui-proxy.socket"], timeout=5).returncode != 0:
                    run_cmd(["systemctl", "disable", "--now", "camillagui.service"], timeout=15)
                    run_cmd(["systemctl", "enable", "--now", "camillagui-proxy.socket"], timeout=15)
                else:
                    run_cmd(["systemctl", "disable", "camillagui.service"], timeout=15)
            run_cmd(["systemctl", "disable", "udisks2.service", "dpkg-db-backup.timer", "man-db.timer"], timeout=15)
            if Path("/usr/local/bin/hifi-tuning.sh").is_file():
                run_cmd(["/usr/local/bin/hifi-tuning.sh"], timeout=15)
            if need_lms_restart:
                log.write("Reiniciando Lyrion Music Server para aplicar ajustes...\n")
                log.flush()
                run_cmd(["systemctl", "restart", "lyrionmusicserver.service"], timeout=45)

            log.write(f"Archivos actualizados: {len(updated)}\n")
            for u in updated[:20]:
                log.write(f"  + {u}\n")
            log.write(f"=== AUREA OS actualizado a v{ver} correctamente ===\n")
            log.flush()

        tmp_tar.unlink(missing_ok=True)
        shutil.rmtree(tmp_dir, ignore_errors=True)
        upd(4, 92, "Verificando versión instalada y actualizando caché...")
        check_updates()
        write_job_status({
            "running": False,
            "pid": None,
            "target": "aurea",
            "state": "done",
            "step": "4/4",
            "step_idx": 4,
            "total_steps": 4,
            "percent": 100,
            "message": f"AUREA OS actualizado a v{ver} ({len(updated)} archivos). Recarga la página para ver los cambios.",
        })
        if need_signal_restart:
            # Delay restart by 2s so the UI receives the completed job status cleanly first
            subprocess.Popen(
                ["/bin/sh", "-c", "sleep 2 && systemctl restart hifi-signal.service"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    except Exception as e:
        tmp_tar.unlink(missing_ok=True)
        shutil.rmtree(tmp_dir, ignore_errors=True)
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\nERROR OTA: {e}\n")
        write_job_status({"running": False, "pid": None, "target": "aurea", "state": "error", "message": str(e)})


def run_worker_rollback():
    backup_dir = Path("/var/backups/aurea-ota-prev")
    pid = os.getpid()
    try:
        write_job_status({"running": True, "pid": pid, "target": "rollback", "state": "running", "step": "1/4", "step_idx": 1, "total_steps": 4, "percent": 20, "message": "Verificando respaldo OTA anterior..."})
        if not backup_dir.is_dir():
            raise RuntimeError("No hay ningún respaldo OTA anterior disponible.")
        prev_ver = "anterior"
        if (backup_dir / "version").is_file():
            prev_ver = (backup_dir / "version").read_text(encoding="utf-8", errors="ignore").strip().lstrip("vV") or "anterior"

        write_job_status({"running": True, "pid": pid, "target": "rollback", "state": "running", "step": "2/4", "step_idx": 2, "total_steps": 4, "percent": 55, "message": f"Restaurando archivos de AUREA v{prev_ver}..."})
        restore_map = [
            (backup_dir / "custom.js", Path("/var/lib/squeezeboxserver/prefs/material-skin/custom.js"), 0o644, "squeezeboxserver", "nogroup"),
            (backup_dir / "desktop.css", Path("/var/lib/squeezeboxserver/prefs/material-skin/css/desktop.css"), 0o644, "squeezeboxserver", "nogroup"),
            (backup_dir / "mobile.css", Path("/var/lib/squeezeboxserver/prefs/material-skin/css/mobile.css"), 0o644, "squeezeboxserver", "nogroup"),
            (backup_dir / "app.py", Path("/opt/hifi-signal/app.py"), 0o644, "audio", "audio"),
            (backup_dir / "index.html", Path("/opt/hifi-signal/index.html"), 0o644, "audio", "audio"),
            (backup_dir / "lyrionmusicserver", Path("/etc/default/lyrionmusicserver"), 0o644, "root", "root"),
        ]
        restored = []
        need_signal = False
        need_lms = False
        for src, dst, mode, user, group in restore_map:
            if src.is_file():
                _install_file(src, dst, mode, user, group)
                restored.append(str(dst))
                if dst.name == "app.py":
                    need_signal = True
                if dst.name == "lyrionmusicserver":
                    need_lms = True

        if prev_ver != "anterior":
            AUREA_VERSION_FILE.write_text(prev_ver + "\n", encoding="utf-8")
            os.chmod(AUREA_VERSION_FILE, 0o644)

        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"Restaurados {len(restored)} archivo(s) a v{prev_ver}.\n")
        if need_lms:
            run_cmd(["systemctl", "restart", "lyrionmusicserver.service"], timeout=45)
        check_updates()
        write_job_status({
            "running": False,
            "pid": None,
            "target": "aurea",
            "state": "done",
            "step": "4/4",
            "step_idx": 4,
            "total_steps": 4,
            "percent": 100,
            "message": f"Rollback completado a v{prev_ver} ({len(restored)} archivos). Recarga la página.",
        })
        if need_signal:
            subprocess.Popen(
                ["/bin/sh", "-c", "sleep 2 && systemctl restart hifi-signal.service"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
    except Exception as e:
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\nERROR ROLLBACK: {e}\n")
        write_job_status({"running": False, "pid": None, "target": "rollback", "state": "error", "message": str(e)})


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status":
        print(json.dumps(get_status(), ensure_ascii=False))
    elif cmd == "check":
        res = check_updates()
        res["rollback"] = get_rollback_info()
        res["job"] = read_job_status()
        print(json.dumps(res, ensure_ascii=False))
    elif cmd == "upgrade-aurea":
        spawn_worker("aurea")
    elif cmd == "upgrade-rollback":
        spawn_worker("rollback")
    elif cmd == "upgrade-apt":
        spawn_worker("apt")
    elif cmd == "upgrade-lms":
        spawn_worker("lms")
    elif cmd == "_worker_aurea":
        run_worker_aurea()
    elif cmd == "_worker_rollback":
        run_worker_rollback()
    elif cmd == "_worker_apt":
        run_worker_apt()
    elif cmd == "_worker_lms":
        run_worker_lms()
    else:
        print(json.dumps({"ok": False, "error": "Comando desconocido"}))
        sys.exit(2)


if __name__ == "__main__":
    main()
