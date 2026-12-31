#!/usr/bin/env python3
"""AUREA Universal Live-USB -> Internal/External Disk Installer (Hybrid UEFI + Legacy BIOS)."""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ENV = dict(os.environ, LC_ALL="C", LANG="C", PATH="/usr/sbin:/usr/bin:/sbin:/bin")
JOB_FILE = Path("/var/tmp/aurea-install-job.json")
LOG_FILE = Path("/var/tmp/aurea-install.log")
MNT_DIR = Path("/var/tmp/aurea-install-mnt")
DISK_RE = re.compile(r"^(sd[a-z]+|nvme\d+n\d+|mmcblk\d+|vd[a-z]+)$")

RSYNC_EXCLUDES = [
    "--exclude=/dev/*",
    "--exclude=/proc/*",
    "--exclude=/sys/*",
    "--exclude=/tmp/*",
    "--exclude=/run/*",
    "--exclude=/mnt/*",
    "--exclude=/media/*",
    "--exclude=/lost+found",
    "--exclude=/var/tmp/*",
    "--exclude=/var/cache/apt/archives/*.deb",
    "--exclude=/var/cache/apt/archives/partial/*",
    "--exclude=/var/cache/apt/pkgcache.bin",
    "--exclude=/var/cache/apt/srcpkgcache.bin",
    "--exclude=/var/log/journal/*",
    "--exclude=/var/log/nginx/*",
    "--exclude=/var/log/installer/*",
    "--exclude=/root/.cache/*",
    "--exclude=/home/*/.cache/*",
    "--exclude=/etc/aurea-firstboot-pending",
    "--exclude=/swapfile",
    "--exclude=*.bak-aurea",
    "--exclude=/var/lib/squeezeboxserver/cache/tmp/*",
]


def run_cmd(args, timeout=60):
    return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=timeout)


def fmt_size(val) -> str:
    try:
        b = int(val)
    except (TypeError, ValueError):
        return str(val or "")
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if b < 1024 or unit == "TB":
            return f"{b:.1f} {unit}" if unit in ("GB", "TB") else f"{int(b)} {unit}"
        b /= 1024.0
    return str(val)


def get_os_disk():
    src = run_cmd(["findmnt", "-n", "-o", "SOURCE", "/"]).stdout.strip()
    if not src:
        return None
    pk = run_cmd(["lsblk", "-n", "-o", "PKNAME", src]).stdout.strip()
    if pk:
        return pk.splitlines()[0].strip()
    return os.path.basename(src)


def get_lsblk():
    r = run_cmd(["lsblk", "-J", "-b", "-o", "NAME,KNAME,PKNAME,TYPE,SIZE,FSTYPE,LABEL,MODEL,TRAN,RM"])
    if r.returncode != 0:
        return []
    try:
        return json.loads(r.stdout).get("blockdevices", [])
    except Exception:
        return []


def pid_alive(pid) -> bool:
    if not pid:
        return False
    try:
        os.kill(int(pid), 0)
        return True
    except OSError:
        return False


def read_job() -> dict:
    job = {
        "running": False,
        "target": None,
        "state": "idle",
        "step": "",
        "step_idx": 0,
        "total_steps": 6,
        "percent": 0,
        "message": "",
        "log_tail": [],
    }
    if JOB_FILE.is_file():
        try:
            job.update(json.loads(JOB_FILE.read_text(encoding="utf-8")))
            if job.get("running") and not pid_alive(job.get("pid")):
                job["running"] = False
                if job.get("state") == "running":
                    job["state"] = "error"
                    job["message"] = "El proceso de instalación finalizó inesperadamente."
        except Exception:
            pass
    if LOG_FILE.is_file():
        try:
            job["log_tail"] = LOG_FILE.read_text(encoding="utf-8", errors="ignore").splitlines()[-18:]
        except OSError:
            pass
    return job


def write_job(data: dict):
    JOB_FILE.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    try:
        os.chmod(JOB_FILE, 0o644)
    except OSError:
        pass


def list_targets():
    os_disk = get_os_disk()
    running_from_usb = False
    os_info = None
    targets = []

    for disk in get_lsblk():
        dkname = disk.get("kname") or disk.get("name")
        if disk.get("type") != "disk":
            continue
        if re.match(r"^(loop|zram|ram|sr|fd|mmcblk\d+(boot|rpmb))", dkname):
            continue
        if not DISK_RE.match(dkname):
            continue
        tran = (disk.get("tran") or ("eMMC" if dkname.startswith("mmcblk") else ("virtio" if dkname.startswith("vd") else "interno"))).upper()
        model = (disk.get("model") or dkname).strip()
        size_b = int(disk.get("size") or 0)
        rm = bool(disk.get("rm"))

        if dkname == os_disk:
            running_from_usb = (tran == "USB") or rm
            os_info = {"kname": dkname, "model": model, "tran": tran, "size": fmt_size(size_b), "is_usb": running_from_usb}
            continue

        # Support >= 6 GiB targets (so nominal 8 GB eMMC/SSDs ~7.2 GiB are always included)
        if size_b < 6 * 1024 * 1024 * 1024:
            continue

        children = disk.get("children") or []
        labels = []
        has_music = False
        for ch in children:
            lbl = (ch.get("label") or "").strip()
            fs = (ch.get("fstype") or "").strip()
            if lbl:
                labels.append(f"{lbl} ({fs})" if fs else lbl)
                if "music" in lbl.lower() or "música" in lbl.lower():
                    has_music = True
            elif fs:
                labels.append(fs)
        if not children and disk.get("label"):
            lbl = disk.get("label").strip()
            labels.append(lbl)
            if "music" in lbl.lower() or "música" in lbl.lower():
                has_music = True

        targets.append({
            "kname": dkname,
            "dev": f"/dev/{dkname}",
            "model": model,
            "tran": tran,
            "size": fmt_size(size_b),
            "size_bytes": size_b,
            "is_internal": tran in ("NVME", "SATA", "EMMC", "INTERNO", "ATA", "VIRTIO", "SAS", "SCSI"),
            "contents": ", ".join(labels) if labels else "Disco vacío / sin particiones",
            "has_music_warning": has_music,
        })

    targets.sort(key=lambda x: (not x["is_internal"], -x["size_bytes"]))
    print(json.dumps({
        "ok": True,
        "running_from_usb": running_from_usb,
        "os_disk": os_info,
        "targets": targets,
        "job": read_job(),
    }, ensure_ascii=False))


def spawn_install(kname: str):
    if not DISK_RE.match(kname):
        print(json.dumps({"ok": False, "error": f"Disco inválido: {kname}"}))
        sys.exit(1)
    os_disk = get_os_disk()
    if kname == os_disk:
        print(json.dumps({"ok": False, "error": "PROHIBIDO: No se puede instalar sobre el mismo disco desde el que arrancó AUREA."}))
        sys.exit(1)
    if not Path(f"/dev/{kname}").exists():
        print(json.dumps({"ok": False, "error": f"Disco /dev/{kname} no encontrado."}))
        sys.exit(1)
    job = read_job()
    if job.get("running"):
        print(json.dumps({"ok": False, "error": "Ya hay una instalación en curso."}))
        sys.exit(1)

    LOG_FILE.write_text(f"=== Iniciando instalación de AUREA en /dev/{kname} ===\n", encoding="utf-8")
    os.chmod(LOG_FILE, 0o644)
    proc = subprocess.Popen(
        [sys.executable, __file__, "_worker", kname],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        env=ENV,
    )
    write_job({
        "running": True,
        "pid": proc.pid,
        "target": kname,
        "state": "running",
        "step": "1/6",
        "step_idx": 1,
        "total_steps": 6,
        "percent": 5,
        "message": f"Preparando /dev/{kname}...",
    })
    print(json.dumps({"ok": True, "message": f"Instalando AUREA en /dev/{kname}..."}))


def log_line(msg: str):
    with LOG_FILE.open("a", encoding="utf-8") as f:
        f.write(msg + "\n")


def run_logged(args, timeout=600):
    with LOG_FILE.open("a", encoding="utf-8") as log:
        p = subprocess.run(args, stdout=log, stderr=subprocess.STDOUT, env=ENV, timeout=timeout)
    if p.returncode != 0:
        raise RuntimeError(f"Comando falló ({p.returncode}): {' '.join(args)}")


def unmount_target_disk(kname: str):
    dev = f"/dev/{kname}"
    out = run_cmd(["lsblk", "-rn", "-o", "NAME,MOUNTPOINTS", dev]).stdout
    mps = []
    child_devs = []
    for line in out.splitlines():
        parts = line.split(None, 1)
        if not parts:
            continue
        cname = parts[0].strip()
        if cname and cname != kname:
            cdev = f"/dev/{cname}"
            if Path(cdev).exists():
                child_devs.append(cdev)
        if len(parts) == 2 and parts[1].strip():
            for mp in parts[1].splitlines():
                if mp.strip() and mp.strip() != "[SWAP]":
                    mps.append(mp.strip())

    fm = run_cmd(["findmnt", "-rn", "-o", "SOURCE,TARGET"]).stdout
    for line in fm.splitlines():
        parts = line.split(None, 1)
        if len(parts) == 2 and parts[0].startswith(dev):
            mps.append(parts[1].strip())

    for mp in sorted(set(mps), key=len, reverse=True):
        log_line(f"Desmontando {mp}...")
        run_cmd(["umount", "-lf", mp])

    swaps = run_cmd(["swapon", "--noheadings", "--show=NAME"]).stdout.splitlines()
    for sw in swaps:
        if sw.strip().startswith(dev):
            run_cmd(["swapoff", sw.strip()])

    # Release any LVM or mdraid holders residing exclusively on this target disk
    if shutil.which("mdadm"):
        for cdev in child_devs:
            run_cmd(["mdadm", "--stop", cdev])
    if Path("/sbin/pvs").exists() or Path("/usr/sbin/pvs").exists():
        pvs = run_cmd(["pvs", "--noheadings", "-o", "pv_name,vg_name"]).stdout.splitlines()
        for line in pvs:
            parts = line.split()
            if len(parts) == 2 and parts[0].startswith(dev):
                run_cmd(["vgchange", "-an", parts[1]])

    # Wipe old filesystem signatures on child partitions first to prevent udev re-mounting ghosts
    for cdev in child_devs:
        run_cmd(["wipefs", "-a", cdev])


def wait_for_block_nodes(paths, timeout_s=10.0):
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        if all(Path(p).is_block_device() for p in paths):
            return True
        time.sleep(0.25)
    return all(Path(p).is_block_device() for p in paths)


def cleanup_mnt():
    if MNT_DIR.exists():
        for sub in ("sys/firmware/efi/efivars", "run", "sys", "proc", "dev/pts", "dev", "boot/efi"):
            p = MNT_DIR / sub
            if run_cmd(["mountpoint", "-q", str(p)]).returncode == 0:
                run_cmd(["umount", "-lf", str(p)])
        if run_cmd(["mountpoint", "-q", str(MNT_DIR)]).returncode == 0:
            run_cmd(["umount", "-lf", str(MNT_DIR)])


def run_worker(kname: str):
    dev = f"/dev/{kname}"
    sep = "p" if kname[-1].isdigit() else ""
    part_bios = f"{dev}{sep}1"
    part_efi = f"{dev}{sep}2"
    part_root = f"{dev}{sep}3"
    pid = os.getpid()
    lock_sentinel = Path(f"/run/aurea-installing-{kname}")

    def set_step(step_idx: int, percent: int, msg: str):
        step = f"{step_idx}/6"
        log_line(f"=== [{step} · {percent}%] {msg} ===")
        write_job({
            "running": True,
            "pid": pid,
            "target": kname,
            "state": "running",
            "step": step,
            "step_idx": step_idx,
            "total_steps": 6,
            "percent": max(0, min(100, int(percent))),
            "message": msg,
        })

    def run_rsync_with_progress(src: str, dst: str):
        cmd = ["rsync", "-aHAXx", "--numeric-ids", "--info=progress2", "--no-inc-recursive", *RSYNC_EXCLUDES, src, dst]
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=ENV, bufsize=1)
        last_update = 0.0
        last_pct = 28
        buf = ""
        with LOG_FILE.open("a", encoding="utf-8") as log:
            while True:
                ch = proc.stdout.read(1)
                if not ch:
                    break
                if ch in ("\r", "\n"):
                    line = buf.strip()
                    buf = ""
                    if not line:
                        continue
                    m = re.search(r"(\d{1,3})%", line)
                    if m:
                        rp = max(0, min(100, int(m.group(1))))
                        mapped = 28 + int(rp * 0.50)  # 28% -> 78%
                        now = time.monotonic()
                        if mapped != last_pct and (now - last_update >= 0.8 or rp == 100):
                            last_pct = mapped
                            last_update = now
                            write_job({
                                "running": True,
                                "pid": pid,
                                "target": kname,
                                "state": "running",
                                "step": "3/6",
                                "step_idx": 3,
                                "total_steps": 6,
                                "percent": mapped,
                                "message": f"Copiando sistema AUREA al disco ({rp}% copiado)...",
                            })
                    else:
                        log.write(line + "\n")
                else:
                    buf += ch
        rc = proc.wait(timeout=600)
        if rc != 0:
            raise RuntimeError(f"Error copiando el sistema con rsync (código {rc})")

    try:
        # Block hifi-disks.sh udev auto-mount on this disk for the entire duration of installation
        lock_sentinel.write_text(str(pid), encoding="utf-8")

        set_step(1, 8, f"Limpiando particiones previas y creando tabla GPT híbrida (UEFI + BIOS) en {dev}...")
        unmount_target_disk(kname)
        run_cmd(["wipefs", "-a", dev])
        run_logged(["sgdisk", "-Z", dev])
        # p1: 1 MiB BIOS boot partition (Legacy BIOS GRUB), p2: 128 MiB EFI System, p3: 100% ext4 Root
        run_logged(["sgdisk", "-n", "1:2048:+1M", "-t", "1:ef02", "-c", "1:BIOS_BOOT", dev])
        run_logged(["sgdisk", "-n", "2:0:+128M", "-t", "2:ef00", "-c", "2:EFI", dev])
        run_logged(["sgdisk", "-n", "3:0:0", "-t", "3:8300", "-c", "3:AUREA_ROOT", dev])
        run_cmd(["partprobe", dev], timeout=15)
        run_cmd(["udevadm", "settle", "--timeout=5"], timeout=15)
        if not wait_for_block_nodes([part_bios, part_efi, part_root], timeout_s=10.0):
            raise RuntimeError(f"No aparecieron los nodos de partición ({part_efi}, {part_root}) tras particionar {dev}")

        set_step(2, 18, f"Formateando {part_efi} (FAT32) y {part_root} (ext4 al 100% del disco)...")
        run_cmd(["wipefs", "-a", part_efi])
        run_cmd(["wipefs", "-a", part_root])
        run_logged(["mkfs.vfat", "-F", "32", "-n", "AUREA_EFI", part_efi])
        run_logged(["mkfs.ext4", "-F", "-q", "-m", "1", "-L", "AUREA_ROOT", part_root])
        run_cmd(["udevadm", "settle", "--timeout=3"], timeout=10)

        root_uuid = run_cmd(["blkid", "-s", "UUID", "-o", "value", part_root]).stdout.strip()
        efi_uuid = run_cmd(["blkid", "-s", "UUID", "-o", "value", part_efi]).stdout.strip()
        if not root_uuid or not efi_uuid:
            raise RuntimeError("No se pudieron leer los UUID recién creados del disco destino")

        set_step(3, 28, "Copiando sistema AUREA al disco elegido (esto toma ~40–90 s)...")
        MNT_DIR.mkdir(parents=True, exist_ok=True)
        run_logged(["mount", "-o", "noatime", part_root, str(MNT_DIR)])
        (MNT_DIR / "boot/efi").mkdir(parents=True, exist_ok=True)
        run_logged(["mount", part_efi, str(MNT_DIR / "boot/efi")])

        run_rsync_with_progress("/", f"{MNT_DIR}/")

        set_step(4, 80, "Configurando UUID único, login directo en consola y arranque universal UEFI + BIOS...")
        for d in (
            "dev", "proc", "sys", "tmp", "run", "media",
            "mnt/musica", "mnt/musica/usb", "mnt/musica/discos",
            "var/cache/apt/archives/partial", "var/lib/apt/lists/partial",
            "var/log/nginx",
        ):
            (MNT_DIR / d).mkdir(parents=True, exist_ok=True)
        os.chmod(MNT_DIR / "tmp", 0o1777)
        run_cmd(["chown", "audio:audio", str(MNT_DIR / "mnt/musica"), str(MNT_DIR / "mnt/musica/usb"), str(MNT_DIR / "mnt/musica/discos")])
        run_cmd(["chmod", "777", str(MNT_DIR / "mnt/musica"), str(MNT_DIR / "mnt/musica/usb"), str(MNT_DIR / "mnt/musica/discos")])

        fstab_lines = [
            "# AUREA Hi-Fi Installed fstab (unique target UUIDs, zero collision with Live USB)",
            f"UUID={root_uuid}  /          ext4  errors=remount-ro,noatime  0  1",
            f"UUID={efi_uuid}   /boot/efi  vfat  umask=0077                 0  1",
        ]

        # On low-RAM PCs (< 5 GB), create a 1 GB swapfile on the installed disk automatically
        mem_kb = 8000000
        try:
            for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
                if line.startswith("MemTotal:"):
                    mem_kb = int(line.split()[1])
                    break
        except Exception:
            pass
        if mem_kb < 5242880:
            swap_path = MNT_DIR / "swapfile"
            log_line("PC con < 5 GB RAM detectado: creando /swapfile de 1 GB en el disco destino...")
            r_sf = run_cmd(["fallocate", "-l", "1G", str(swap_path)], timeout=60)
            if r_sf.returncode != 0:
                run_logged(["dd", "if=/dev/zero", f"of={swap_path}", "bs=1M", "count=1024"], timeout=120)
            os.chmod(swap_path, 0o600)
            run_logged(["mkswap", str(swap_path)])
            fstab_lines.append("/swapfile none swap sw 0 0")

        (MNT_DIR / "etc/fstab").write_text("\n".join(fstab_lines) + "\n", encoding="utf-8")

        # Fresh unique machine-id on first boot of installed disk
        mid = MNT_DIR / "etc/machine-id"
        mid.write_text("uninitialized\n", encoding="utf-8")
        os.chmod(mid, 0o644)
        dbus_mid = MNT_DIR / "var/lib/dbus/machine-id"
        try:
            if dbus_mid.exists() or dbus_mid.is_symlink():
                dbus_mid.unlink()
            dbus_mid.parent.mkdir(parents=True, exist_ok=True)
            dbus_mid.symlink_to("/etc/machine-id")
        except OSError:
            pass

        for sub in ("dev", "dev/pts", "proc", "sys", "run"):
            run_logged(["mount", "--bind", f"/{sub}", str(MNT_DIR / sub)])
        has_efivars = Path("/sys/firmware/efi/efivars").is_dir()
        if has_efivars:
            run_cmd(["mount", "--bind", "/sys/firmware/efi/efivars", str(MNT_DIR / "sys/firmware/efi/efivars")])

        nvram_cmd = "(grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=aurea || true)" if has_efivars else "true"
        bios_cmd = f"( [ -d /usr/lib/grub/i386-pc ] && grub-install --target=i386-pc --recheck {dev} || true )"
        run_logged([
            "chroot", str(MNT_DIR), "/bin/bash", "-euo", "pipefail", "-c",
            "rm -f /etc/initramfs-tools/scripts/init-top/00-aurea-early; "
            "systemctl disable aurea-splash.service 2>/dev/null || true; "
            "systemctl enable getty@tty1.service 2>/dev/null || true; "
            "update-initramfs -u || true; "
            "rm -f /etc/ssh/ssh_host_* && ssh-keygen -A && "
            "grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram && "
            f"{nvram_cmd} && "
            f"{bios_cmd} && "
            "update-grub"
        ], timeout=180)

        set_step(5, 92, "Verificando arranque UEFI + BIOS, fstab y UUID de la partición raíz...")
        grub_cfg = (MNT_DIR / "boot/grub/grub.cfg").read_text(encoding="utf-8", errors="ignore")
        fstab_txt = (MNT_DIR / "etc/fstab").read_text(encoding="utf-8", errors="ignore")
        if root_uuid not in grub_cfg:
            raise RuntimeError("Validación fallida: UUID raíz no coincide en grub.cfg")
        if root_uuid not in fstab_txt or efi_uuid not in fstab_txt:
            raise RuntimeError("Validación fallida: UUIDs no coinciden en /etc/fstab")
        if not (MNT_DIR / "boot/efi/EFI/BOOT/BOOTX64.EFI").is_file():
            raise RuntimeError("Validación fallida: BOOTX64.EFI no fue creado")
        log_line(f"Verificación OK: ROOT_UUID={root_uuid}, EFI_UUID={efi_uuid}, BOOTX64.EFI + BIOS GRUB listos.")

        set_step(6, 97, "Sincronizando disco y finalizando...")
        run_cmd(["sync"])
        cleanup_mnt()
        run_cmd(["sync"])

        msg = f"¡AUREA instalado correctamente en {dev}! Pulsa 'Apagar Mini PC', retira la memoria USB y vuelve a encenderlo."
        log_line(msg)
        write_job({
            "running": False, "pid": None, "target": kname, "state": "done",
            "step": "6/6", "step_idx": 6, "total_steps": 6, "percent": 100, "message": msg
        })
    except Exception as e:
        log_line(f"ERROR: {e}")
        cleanup_mnt()
        write_job({
            "running": False, "pid": None, "target": kname, "state": "error",
            "step": "error", "step_idx": 0, "total_steps": 6, "percent": 0, "message": str(e)
        })
    finally:
        try:
            if lock_sentinel.exists():
                lock_sentinel.unlink()
        except OSError:
            pass


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "list":
        list_targets()
    elif cmd == "status":
        print(json.dumps({"ok": True, "job": read_job()}, ensure_ascii=False))
    elif cmd == "install" and len(sys.argv) >= 3:
        spawn_install(sys.argv[2].strip())
    elif cmd == "_worker" and len(sys.argv) >= 3:
        run_worker(sys.argv[2].strip())
    else:
        print(json.dumps({"ok": False, "error": "Uso inválido"}))
        sys.exit(2)
