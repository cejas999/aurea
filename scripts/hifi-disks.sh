#!/usr/bin/env python3
import fcntl
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

ENV = dict(os.environ, LC_ALL="C", LANG="C", PATH="/usr/sbin:/usr/bin:/sbin:/bin")
MUSIC_BASE = Path("/mnt/musica")
DISKS_DIR = MUSIC_BASE / "discos"
USB_DIR = MUSIC_BASE / "usb"
STATE_DIR = Path("/run/hifi-disks")
SUPPORTED_FS = {"ext4", "ext3", "ext2", "ntfs", "ntfs3", "exfat", "vfat", "fat32", "btrfs", "xfs", "f2fs", "hfsplus"}
EFI_PARTTYPES = {"c12a7328-f81f-11d2-ba4b-00a0c93ec93b", "0xef"}
SKIP_BOOT_LABELS = {"boot", "efi", "aurea_efi", "aurea_root", "system", "recovery", "volumio", "esp", "system_drv"}


def run_cmd(args, timeout=30):
    return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=timeout)


def get_os_disk_name():
    src = run_cmd(["findmnt", "-n", "-o", "SOURCE", "/"]).stdout.strip()
    if not src:
        return None
    pk = run_cmd(["lsblk", "-n", "-o", "PKNAME", src]).stdout.strip()
    if pk:
        return pk.splitlines()[0].strip()
    return os.path.basename(src)


def get_lsblk():
    r = run_cmd(["lsblk", "-J", "-b", "-o", "NAME,KNAME,PKNAME,TYPE,SIZE,FSTYPE,LABEL,MODEL,TRAN,MOUNTPOINT,FSAVAIL,FSUSE%,RM,PARTTYPE"])
    if r.returncode != 0:
        return []
    try:
        return json.loads(r.stdout).get("blockdevices", [])
    except Exception:
        return []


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


def is_system_or_boot_partition(node: dict) -> bool:
    pt = (node.get("parttype") or "").lower()
    if pt in EFI_PARTTYPES:
        return True
    lbl = (node.get("label") or "").strip().lower()
    if lbl in SKIP_BOOT_LABELS:
        return True
    fs = (node.get("fstype") or "").lower()
    try:
        size_b = int(node.get("size") or 0)
    except (TypeError, ValueError):
        size_b = 0
    # Skip tiny FAT boot/EFI partitions (< 600 MB) from other OSes during auto-mount
    if fs in ("vfat", "fat32") and 0 < size_b < 600 * 1024 * 1024:
        return True
    return False


def sanitize_label(label, fallback):
    s = (label or "").strip()
    s = re.sub(r"[^A-Za-z0-9._-]+", "_", s).strip("._-")
    return s[:48] if s else fallback


def is_mountpoint(path: Path) -> bool:
    return run_cmd(["mountpoint", "-q", str(path)]).returncode == 0


def trigger_lms_rescan():
    try:
        data = json.dumps({"id": 1, "method": "slim.request", "params": ["-", ["rescan"]]}).encode("utf-8")
        req = urllib.request.Request(
            "http://127.0.0.1:9000/jsonrpc.js",
            data=data,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        urllib.request.urlopen(req, timeout=2).read()
    except Exception:
        pass


def get_mountpoint_for_dev(devnode: str) -> str:
    return run_cmd(["findmnt", "-n", "-o", "TARGET", "--first-only", devnode]).stdout.strip()


def find_device_info(kname: str):
    os_disk = get_os_disk_name()
    for disk in get_lsblk():
        dkname = disk.get("kname") or disk.get("name")
        is_os = dkname == os_disk
        if dkname == kname:
            return disk, disk, is_os
        for ch in disk.get("children") or []:
            ckname = ch.get("kname") or ch.get("name")
            if ckname == kname:
                return ch, disk, is_os
    return None, None, False


def mount_partition(kname: str, do_rescan=True, silent_skip=False):
    if not re.match(r"^(sd[a-z]+\d*|nvme\d+n\d+p\d+|mmcblk\d+p\d+)$", kname):
        if silent_skip:
            return None
        raise ValueError(f"Dispositivo inválido: {kname}")
    node, parent, is_os = find_device_info(kname)
    if not node:
        if silent_skip:
            return None
        raise ValueError(f"Dispositivo no encontrado: {kname}")
    if is_os:
        if silent_skip:
            return None
        raise ValueError("No se puede modificar el disco del sistema operativo")
    parent_kname = (parent.get("kname") or parent.get("name") or "") if parent else ""
    if parent_kname and Path(f"/run/aurea-installing-{parent_kname}").exists():
        if silent_skip:
            return None
        raise ValueError(f"Instalación de AUREA en curso sobre /dev/{parent_kname}")
    if silent_skip and is_system_or_boot_partition(node):
        return None

    fstype = (node.get("fstype") or "").lower()
    if fstype not in SUPPORTED_FS:
        if silent_skip:
            return None
        raise ValueError(f"Sistema de archivos no soportado o sin formato: '{fstype or 'ninguno'}'")

    devnode = f"/dev/{kname}"
    DISKS_DIR.mkdir(parents=True, exist_ok=True)
    USB_DIR.mkdir(parents=True, exist_ok=True)
    STATE_DIR.mkdir(parents=True, exist_ok=True)

    mnt = get_mountpoint_for_dev(devnode)
    if not mnt:
        r = run_cmd(["udisksctl", "mount", "-o", "noatime", "-b", devnode, "--no-user-interaction"], timeout=30)
        if r.returncode != 0:
            r = run_cmd(["udisksctl", "mount", "-b", devnode, "--no-user-interaction"], timeout=30)
        mnt = get_mountpoint_for_dev(devnode)
        if not mnt:
            fallback_dir = Path("/media/hifi") / kname
            fallback_dir.mkdir(parents=True, exist_ok=True)
            opts = "rw,nofail,noatime"
            if fstype in ("vfat", "fat32", "exfat", "ntfs", "ntfs3"):
                opts = "rw,nofail,noatime,uid=0,gid=29,umask=000"
            mres = run_cmd(["mount", "-o", opts, devnode, str(fallback_dir)], timeout=30)
            if mres.returncode != 0:
                raise RuntimeError(mres.stderr or r.stderr or "No se pudo montar la partición")
            mnt = str(fallback_dir)

    if fstype in ("ext4", "ext3", "ext2", "btrfs", "xfs", "f2fs"):
        run_cmd(["chmod", "a+rX", mnt])

    folder_name = sanitize_label(node.get("label"), kname)
    target = DISKS_DIR / folder_name
    if target.exists() and is_mountpoint(target):
        existing_src = run_cmd(["findmnt", "-n", "-o", "SOURCE", str(target)]).stdout.strip()
        if existing_src and existing_src != devnode:
            target = DISKS_DIR / f"{folder_name}_{kname}"
    target.mkdir(parents=True, exist_ok=True)
    existing_targets = [x.strip() for x in run_cmd(["findmnt", "-n", "-o", "TARGET", devnode]).stdout.splitlines() if x.strip()]
    if str(target) not in existing_targets and not is_mountpoint(target):
        bres = run_cmd(["mount", "--bind", mnt, str(target)])
        if bres.returncode != 0:
            raise RuntimeError(bres.stderr or "Error al vincular en biblioteca")

    usb_bound = False
    is_usb = (parent.get("tran") or "").lower() == "usb"
    if is_usb and not is_mountpoint(USB_DIR):
        if run_cmd(["mount", "--bind", mnt, str(USB_DIR)]).returncode == 0:
            usb_bound = True

    state_file = STATE_DIR / f"{kname}.json"
    state_file.write_text(json.dumps({
        "kname": kname,
        "devnode": devnode,
        "base_mount": mnt,
        "library_path": str(target),
        "usb_bound": usb_bound,
    }), encoding="utf-8")

    if do_rescan:
        trigger_lms_rescan()
    return str(target)


def unmount_partition(kname: str, cleanup_only=False, do_rescan=True):
    if not re.match(r"^(sd[a-z]+\d*|nvme\d+n\d+p\d+|mmcblk\d+p\d+)$", kname):
        raise ValueError(f"Dispositivo inválido: {kname}")
    node, _, is_os = find_device_info(kname)
    if is_os:
        if cleanup_only:
            return
        raise ValueError("No se puede desmontar el disco del sistema operativo")

    devnode = f"/dev/{kname}"
    state_file = STATE_DIR / f"{kname}.json"
    st = {}
    if state_file.is_file():
        try:
            st = json.loads(state_file.read_text(encoding="utf-8"))
        except Exception:
            st = {}

    run_cmd(["sync"])

    lib_path = Path(st["library_path"]) if st.get("library_path") else None
    if lib_path and is_mountpoint(lib_path):
        run_cmd(["umount", "-l", str(lib_path)] if cleanup_only else ["umount", str(lib_path)])
        if is_mountpoint(lib_path):
            run_cmd(["umount", "-l", str(lib_path)])
    if lib_path and lib_path.is_dir() and not is_mountpoint(lib_path):
        try:
            lib_path.rmdir()
        except OSError:
            pass

    if st.get("usb_bound") and is_mountpoint(USB_DIR):
        run_cmd(["umount", "-l", str(USB_DIR)])

    mounts = run_cmd(["findmnt", "-n", "-o", "TARGET", devnode]).stdout.splitlines()
    for mp in mounts:
        mp = mp.strip()
        if mp.startswith("/mnt/musica/"):
            run_cmd(["umount", "-l", mp])
            p = Path(mp)
            if p != USB_DIR and p != DISKS_DIR and p.is_dir() and not is_mountpoint(p):
                try:
                    p.rmdir()
                except OSError:
                    pass

    if not cleanup_only and Path(devnode).exists():
        r = run_cmd(["udisksctl", "unmount", "-b", devnode, "--no-user-interaction"], timeout=20)
        rem = run_cmd(["findmnt", "-n", "-o", "TARGET", devnode]).stdout.splitlines()
        for mp in rem:
            if mp.strip():
                run_cmd(["umount", mp.strip()])
        if get_mountpoint_for_dev(devnode):
            raise RuntimeError(r.stderr or "El disco sigue en uso; detén la reproducción antes de expulsarlo")

    if state_file.exists():
        state_file.unlink()

    if do_rescan:
        trigger_lms_rescan()


def format_blank_disk(kname: str, label: str = "Musica"):
    if not re.match(r"^(sd[a-z]+|nvme\d+n\d+|mmcblk\d+)$", kname):
        raise ValueError(f"Solo se permite formatear un disco completo válido (ej. sda, sdb), recibido: {kname}")
    node, _, is_os = find_device_info(kname)
    if not node or node.get("type") != "disk":
        raise ValueError(f"Disco no encontrado: {kname}")
    if is_os:
        raise ValueError("PROHIBIDO: No se puede formatear el disco del sistema operativo")
    if node.get("children"):
        raise ValueError("El disco ya tiene particiones. Por seguridad solo se formatean discos nuevos sin particiones.")

    clean_lbl = sanitize_label(label, "Musica")[:16]
    devnode = f"/dev/{kname}"

    r1 = run_cmd(["parted", "-s", devnode, "mklabel", "gpt", "mkpart", "primary", "ext4", "1MiB", "100%"], timeout=30)
    if r1.returncode != 0:
        raise RuntimeError(r1.stderr or "Error creando tabla de particiones GPT")

    run_cmd(["partprobe", devnode])
    run_cmd(["udevadm", "settle", "--timeout=5"])

    part_kname = f"{kname}p1" if kname[-1].isdigit() else f"{kname}1"
    part_dev = f"/dev/{part_kname}"
    r2 = run_cmd(["mkfs.ext4", "-F", "-L", clean_lbl, part_dev], timeout=120)
    if r2.returncode != 0:
        raise RuntimeError(r2.stderr or "Error formateando en ext4")

    run_cmd(["udevadm", "settle", "--timeout=5"])
    lib_path = mount_partition(part_kname, do_rescan=True)
    run_cmd(["chown", "audio:audio", lib_path])
    run_cmd(["chmod", "0777", lib_path])
    return {"partition": part_kname, "library_path": lib_path}


def automount_all():
    os_disk = get_os_disk_name()
    mounted_any = False
    results = []
    for disk in get_lsblk():
        dkname = disk.get("kname") or disk.get("name")
        if dkname == os_disk or disk.get("type") != "disk":
            continue
        if re.match(r"^(loop|zram|ram|mmcblk\d+boot)", dkname):
            continue
        children = disk.get("children") or []
        targets = children if children else ([disk] if disk.get("fstype") else [])
        for part in targets:
            pk = part.get("kname") or part.get("name")
            fs = (part.get("fstype") or "").lower()
            if fs not in SUPPORTED_FS or is_system_or_boot_partition(part):
                continue
            try:
                lp = mount_partition(pk, do_rescan=False, silent_skip=True)
                if lp:
                    mounted_any = True
                    results.append({"kname": pk, "library_path": lp})
            except Exception as e:
                results.append({"kname": pk, "error": str(e)})
    if mounted_any:
        trigger_lms_rescan()
    print(json.dumps({"ok": True, "mounted": results}))


def list_disks():
    os_disk = get_os_disk_name()
    st_vfs = os.statvfs(str(MUSIC_BASE))
    music_total_gb = round((st_vfs.f_blocks * st_vfs.f_frsize) / (1024**3), 1)
    music_free_gb = round((st_vfs.f_bavail * st_vfs.f_frsize) / (1024**3), 1)

    os_info = None
    extra_partitions = []
    blank_disks = []

    for disk in get_lsblk():
        dkname = disk.get("kname") or disk.get("name")
        if disk.get("type") != "disk":
            continue
        if re.match(r"^(loop|zram|ram|mmcblk\d+boot)", dkname):
            continue
        tran = (disk.get("tran") or ("eMMC" if dkname.startswith("mmcblk") else "interno")).upper()
        model = (disk.get("model") or dkname).strip()
        size = fmt_size(disk.get("size"))

        if dkname == os_disk:
            os_info = {
                "kname": dkname,
                "model": model,
                "tran": tran,
                "size": size,
                "music_total_gb": music_total_gb,
                "music_free_gb": music_free_gb,
            }
            continue

        children = disk.get("children") or []
        if not children and not disk.get("fstype"):
            blank_disks.append({
                "kname": dkname,
                "model": model,
                "tran": tran,
                "size": size,
            })
            continue

        targets = children if children else [disk]
        for part in targets:
            pk = part.get("kname") or part.get("name")
            fs = (part.get("fstype") or "").lower()
            if fs == "swap":
                continue
            devnode = f"/dev/{pk}"
            state_file = STATE_DIR / f"{pk}.json"
            lib_path = None
            if state_file.is_file():
                try:
                    lp = json.loads(state_file.read_text(encoding="utf-8")).get("library_path")
                    if lp and is_mountpoint(Path(lp)):
                        lib_path = lp
                except Exception:
                    pass
            if not lib_path:
                for mp in run_cmd(["findmnt", "-n", "-o", "TARGET", devnode]).stdout.splitlines():
                    if mp.strip().startswith("/mnt/musica/"):
                        lib_path = mp.strip()
                        break

            extra_partitions.append({
                "kname": pk,
                "disk_kname": dkname,
                "model": model,
                "tran": tran,
                "size": fmt_size(part.get("size") or disk.get("size")),
                "fstype": fs or "sin formato",
                "supported": fs in SUPPORTED_FS,
                "label": part.get("label") or pk,
                "mounted_in_library": bool(lib_path),
                "library_path": lib_path,
                "fsavail": fmt_size(part.get("fsavail")) if part.get("fsavail") else "",
                "fsuse": part.get("fsuse%") or "",
            })

    ips = [ip for ip in run_cmd(["hostname", "-I"]).stdout.strip().split() if ":" not in ip]
    print(json.dumps({
        "ok": True,
        "os_disk": os_info,
        "partitions": extra_partitions,
        "blank_disks": blank_disks,
        "samba_paths": [r"\\streamer\musica"] + ([f"\\\\{ips[0]}\\musica"] if ips else []),
    }))


def _ensure_safe_part(kname: str) -> str:
    k = (kname or "").strip()
    if not re.match(r"^(sd[a-z]+\d*|nvme\d+n\d+p\d+|mmcblk\d+p\d+|vd[a-z]+\d*)$", k):
        raise RuntimeError(f"Partición inválida: {k}")
    os_disk = get_os_disk_name()
    if os_disk and k.startswith(os_disk):
        raise RuntimeError("No se permite modificar el disco del sistema operativo.")
    dev = f"/dev/{k}"
    if not os.path.exists(dev):
        raise RuntimeError(f"No existe el dispositivo {dev}")
    return dev


def _get_fstype(dev: str) -> str:
    r = run_cmd(["blkid", "-o", "value", "-s", "TYPE", dev])
    return (r.stdout or "").strip().lower()


def check_or_repair_partition(kname: str, repair: bool = False) -> dict:
    dev = _ensure_safe_part(kname)
    fs = _get_fstype(dev)
    if fs not in ("ext4", "ext3", "ext2", "vfat", "fat32", "exfat", "ntfs", "ntfs3"):
        raise RuntimeError(f"Sistema de archivos no soportado para fsck: {fs or 'desconocido'}")

    was_mounted = any(mp.strip().startswith("/mnt/musica/") for mp in run_cmd(["findmnt", "-n", "-o", "TARGET", dev]).stdout.splitlines())
    if was_mounted:
        unmount_partition(kname, cleanup_only=False, do_rescan=False)

    try:
        if fs in ("ext4", "ext3", "ext2"):
            cmd = ["e2fsck", "-f", "-y" if repair else "-n", dev]
        elif fs in ("vfat", "fat32"):
            cmd = ["fsck.fat", "-a" if repair else "-n", dev]
        elif fs == "exfat":
            cmd = ["fsck.exfat", "-a" if repair else "-n", dev]
        else:
            cmd = ["ntfsfix", dev] if repair else ["ntfsfix", "-n", dev]
        r = run_cmd(cmd, timeout=180)
        summary = ((r.stdout or "") + "\n" + (r.stderr or "")).strip().splitlines()
        clean = r.returncode == 0
        msg = "Partición limpia (Clean)" if clean else ("Errores reparados" if repair and r.returncode == 1 else "Se detectaron errores (Dirty)")
    finally:
        if was_mounted:
            mount_partition(kname, do_rescan=True, silent_skip=True)

    return {
        "kname": kname,
        "fstype": fs,
        "clean": clean,
        "repaired": bool(repair),
        "message": msg,
        "details": " | ".join(summary[-3:])[:260],
    }


def set_partition_label(kname: str, new_label: str) -> dict:
    dev = _ensure_safe_part(kname)
    fs = _get_fstype(dev)
    lbl = sanitize_label(new_label, "")
    if not lbl:
        raise RuntimeError("Etiqueta inválida (usa solo letras, números, guión o guión bajo).")

    was_mounted = any(mp.strip().startswith("/mnt/musica/") for mp in run_cmd(["findmnt", "-n", "-o", "TARGET", dev]).stdout.splitlines())
    if was_mounted:
        unmount_partition(kname, cleanup_only=False, do_rescan=False)

    try:
        if fs in ("ext4", "ext3", "ext2"):
            r = run_cmd(["e2label", dev, lbl[:16]])
        elif fs in ("vfat", "fat32"):
            r = run_cmd(["fatlabel", dev, lbl[:11].upper()])
        elif fs == "exfat":
            r = run_cmd(["exfatlabel", dev, lbl[:15]])
        elif fs in ("ntfs", "ntfs3"):
            r = run_cmd(["ntfslabel", dev, lbl[:32]])
        else:
            raise RuntimeError(f"No se soporta renombrar {fs}")
        if r.returncode != 0:
            raise RuntimeError((r.stderr or r.stdout or "Error cambiando etiqueta").strip())
    finally:
        if was_mounted:
            mount_partition(kname, do_rescan=True, silent_skip=True)

    return {"kname": kname, "label": lbl, "message": f"Etiqueta actualizada a '{lbl}'"}


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    try:
        if cmd == "list":
            list_disks()
        elif cmd == "automount-all":
            automount_all()
        elif cmd == "automount-dev" and len(sys.argv) >= 3:
            lp = mount_partition(sys.argv[2], do_rescan=True, silent_skip=True)
            print(json.dumps({"ok": True, "skipped": lp is None, "library_path": lp}))
        elif cmd == "mount" and len(sys.argv) >= 3:
            lp = mount_partition(sys.argv[2], do_rescan=True, silent_skip=False)
            print(json.dumps({"ok": True, "library_path": lp}))
        elif cmd == "unmount" and len(sys.argv) >= 3:
            unmount_partition(sys.argv[2], cleanup_only=False, do_rescan=True)
            print(json.dumps({"ok": True}))
        elif cmd == "cleanup" and len(sys.argv) >= 3:
            unmount_partition(sys.argv[2], cleanup_only=True, do_rescan=True)
            print(json.dumps({"ok": True}))
        elif cmd == "check" and len(sys.argv) >= 3:
            print(json.dumps({"ok": True, **check_or_repair_partition(sys.argv[2], repair=False)}))
        elif cmd == "repair" and len(sys.argv) >= 3:
            print(json.dumps({"ok": True, **check_or_repair_partition(sys.argv[2], repair=True)}))
        elif cmd == "label" and len(sys.argv) >= 4:
            print(json.dumps({"ok": True, **set_partition_label(sys.argv[2], sys.argv[3])}))
        elif cmd == "format" and len(sys.argv) >= 3:
            lbl = sys.argv[3] if len(sys.argv) >= 4 else "Musica"
            res = format_blank_disk(sys.argv[2], lbl)
            print(json.dumps({"ok": True, **res}))
        else:
            sys.stderr.write("Uso inválido\n")
            sys.exit(2)
    except Exception as e:
        sys.stderr.write(str(e) + "\n")
        sys.exit(1)
