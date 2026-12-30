#!/usr/bin/env python3
"""AUREA OS Silent Boot Splash & Ready Dashboard (+ optional Live-USB Installer) on tty1.

Pure ANSI/Unicode framebuffer console UI:
  - 0 MB GPU/DRM overhead
  - 100% safe with PREEMPT_RT and `options i915 modeset=0`
  - Works on every x86_64 PC (Intel, AMD, UEFI, Legacy BIOS, monitor or headless)
"""
import json
import os
import re
import select
import shutil
import subprocess
import sys
import termios
import time
import tty
import urllib.request
from pathlib import Path

GOLD = "\033[38;2;229;192;123m"
GREEN = "\033[38;2;84;198;136m"
CYAN = "\033[38;2;56;232;255m"
RED = "\033[38;2;248;113;113m"
WHITE = "\033[97m"
MUTED = "\033[38;2;142;154;176m"
DIM = "\033[38;2;75;85;104m"
BOLD = "\033[1m"
RESET = "\033[0m"
CLEAR = "\033[2J\033[H"
HIDE_CURSOR = "\033[?25l"
SHOW_CURSOR = "\033[?25h"

INSTALL_HELPER = "/usr/local/sbin/aurea-install-disk.sh"


def run_cmd(args, timeout=8):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout).stdout.strip()
    except Exception:
        return ""


def service_active(name: str) -> bool:
    try:
        r = subprocess.run(["systemctl", "is-active", "--quiet", name], timeout=3)
        return r.returncode == 0
    except Exception:
        return False


def http_ready(url: str) -> bool:
    try:
        with urllib.request.urlopen(url, timeout=1.0) as resp:
            return resp.status < 500
    except Exception:
        return False


def get_hostname() -> str:
    try:
        h = Path("/etc/hostname").read_text(encoding="utf-8").strip()
        return h or "streamer"
    except OSError:
        return "streamer"


def get_ips() -> list:
    out = run_cmd(["hostname", "-I"])
    ips = [ip for ip in out.split() if ":" not in ip and not ip.startswith("127.")]
    return ips


def get_hotspot_active() -> bool:
    out = run_cmd(["nmcli", "-t", "-f", "NAME", "connection", "show", "--active"])
    return "Streamer-Setup" in out.splitlines()


def get_usb_dac_name() -> str:
    try:
        lines = Path("/proc/asound/cards").read_text(encoding="utf-8", errors="ignore").splitlines()
        for i, line in enumerate(lines):
            if "USB-Audio" in line and i + 1 < len(lines):
                return lines[i + 1].strip()
    except OSError:
        pass
    return ""


def is_running_from_usb() -> bool:
    try:
        out = run_cmd([INSTALL_HELPER, "list"], timeout=10)
        d = json.loads(out)
        return bool(d.get("running_from_usb"))
    except Exception:
        return False


def term_size():
    try:
        s = shutil.get_terminal_size((80, 24))
        return max(60, s.columns), max(20, s.lines)
    except Exception:
        return 80, 24


def center(text: str, visible_len: int, width: int) -> str:
    pad = max(0, (width - visible_len) // 2)
    return (" " * pad) + text


def draw_boot_screen(pct: int, step_text: str):
    w, h = term_size()
    bar_w = min(46, w - 16)
    filled = int(bar_w * max(0, min(100, pct)) / 100)
    bar = f"{GOLD}{'━' * filled}{DIM}{'━' * (bar_w - filled)}{RESET}"
    top_pad = max(1, (h - 11) // 2)

    lines = [CLEAR + HIDE_CURSOR]
    lines.append("\n" * top_pad)
    title = "A U R E A   O S"
    sub = "B I T - P E R F E C T   A U D I O"
    lines.append(center(f"{BOLD}{GOLD}{title}{RESET}", len(title), w))
    lines.append("")
    lines.append(center(f"{MUTED}{sub}{RESET}", len(sub), w))
    lines.append("\n")
    pct_str = f"{pct:3d}%"
    lines.append(center(f"{bar}  {WHITE}{pct_str}{RESET}", bar_w + 6, w))
    lines.append("")
    lines.append(center(f"{WHITE}{step_text}{RESET}", len(step_text), w))
    lines.append("\n\n")
    foot = "Cargando sistema · Por favor espera..."
    lines.append(center(f"{DIM}{foot}{RESET}", len(foot), w))
    sys.stdout.write("\n".join(lines))
    sys.stdout.flush()


def draw_ready_screen(from_usb: bool):
    w, h = term_size()
    host = get_hostname()
    ips = get_ips()
    hotspot = get_hotspot_active()
    dac = get_usb_dac_name()
    ip_str = ips[0] if ips else ("10.42.0.1" if hotspot else "Esperando red...")
    dac_str = dac if dac else "En espera de DAC USB (44.1 kHz listo)"

    top_pad = max(1, (h - 16) // 2)
    lines = [CLEAR + HIDE_CURSOR]
    lines.append("\n" * top_pad)

    title = "A U R E A   O S"
    badge = "●  SISTEMA LISTO · BIT-PERFECT 44.1 kHz"
    lines.append(center(f"{BOLD}{GOLD}{title}{RESET}", len(title), w))
    lines.append("")
    lines.append(center(f"{GREEN}{BOLD}{badge}{RESET}", len(badge), w))
    lines.append("")

    box_w = min(64, w - 6)
    inner = box_w - 4
    lines.append(center(f"{DIM}╭{'─' * (box_w - 2)}╮{RESET}", box_w, w))

    def box_row(label: str, value: str, vcolor: str = WHITE):
        raw = f"{label}: {value}"
        if len(raw) > inner:
            value = value[: max(0, inner - len(label) - 5)] + "..."
            raw = f"{label}: {value}"
        pad = " " * max(0, inner - len(raw))
        return center(
            f"{DIM}│{RESET} {MUTED}{label}:{RESET} {vcolor}{BOLD}{value}{RESET}{pad} {DIM}│{RESET}",
            box_w,
            w,
        )

    lines.append(box_row("Acceso Web", f"http://{host}.local", GOLD))
    lines.append(box_row("Dirección IP", f"http://{ip_str}", CYAN))
    lines.append(box_row("Carpeta Música", f"\\\\{host}\\musica", WHITE))
    lines.append(box_row("DAC Detectado", dac_str, GREEN if dac else MUTED))
    if hotspot:
        lines.append(box_row("Wi-Fi Setup", "Streamer-Setup  (Clave: 12345678)", GOLD))
    lines.append(center(f"{DIM}╰{'─' * (box_w - 2)}╯{RESET}", box_w, w))
    lines.append("")

    if from_usb:
        cta = "Modo USB Live · Presiona [ ENTER ] para instalar en disco interno"
        lines.append(center(f"{GOLD}{BOLD}{cta}{RESET}", len(cta), w))
    else:
        cta = "Controla AUREA desde tu celular, tablet o PC en la dirección superior"
        lines.append(center(f"{MUTED}{cta}{RESET}", len(cta), w))

    hint = "Consola técnica: Ctrl + Alt + F2"
    lines.append("")
    lines.append(center(f"{DIM}{hint}{RESET}", len(hint), w))
    sys.stdout.write("\n".join(lines))
    sys.stdout.flush()


def run_interactive_installer():
    fd = sys.stdin.fileno()
    old_settings = termios.tcgetattr(fd)
    try:
        tty.setraw(fd)
        while True:
            raw = run_cmd([INSTALL_HELPER, "list"], timeout=12)
            try:
                data = json.loads(raw)
            except Exception:
                data = {"targets": []}
            targets = data.get("targets") or []
            idx = 0

            while True:
                w, _ = term_size()
                lines = [CLEAR + HIDE_CURSOR, ""]
                lines.append(center(f"{BOLD}{GOLD}AUREA OS · INSTALADOR EN DISCO INTERNO{RESET}", 38, w))
                lines.append("")
                if not targets:
                    lines.append(center(f"{RED}No se detectaron discos destino (>= 6 GB).{RESET}", 42, w))
                    lines.append("")
                    lines.append(center(f"{MUTED}Presiona [ Q ] para volver...{RESET}", 29, w))
                else:
                    msg = "Usa ↑ / ↓ para elegir el disco destino, ENTER para instalar o Q para salir:"
                    lines.append(center(f"{MUTED}{msg}{RESET}", len(msg), w))
                    lines.append("")
                    for i, t in enumerate(targets):
                        sel = i == idx
                        mark = f"{GOLD}▸ " if sel else "  "
                        warn = "  ⚠ MÚSICA" if t.get("has_music_warning") else ""
                        row_txt = f"{t['dev']}  ·  {t['model']}  ({t['tran']} · {t['size']}){warn}"
                        col = f"{BOLD}{WHITE}" if sel else MUTED
                        lines.append(center(f"{mark}{col}{row_txt}{RESET}", len(row_txt) + 2, w))
                sys.stdout.write("\n".join(lines))
                sys.stdout.flush()

                ch = sys.stdin.read(1)
                if ch in ("q", "Q", "\x1b"):
                    if ch == "\x1b":
                        # Check arrow sequence
                        if select.select([sys.stdin], [], [], 0.08)[0]:
                            seq = sys.stdin.read(2)
                            if seq == "[A" and targets:
                                idx = (idx - 1) % len(targets)
                            elif seq == "[B" and targets:
                                idx = (idx + 1) % len(targets)
                            continue
                    return
                elif ch in ("\r", "\n") and targets:
                    chosen = targets[idx]
                    break

            # Confirm destructive install
            termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)
            sys.stdout.write(CLEAR + SHOW_CURSOR + "\n\n")
            print(f"  {RED}{BOLD}ATENCIÓN:{RESET} Se borrarán TODOS los datos de {BOLD}{chosen['dev']}{RESET} ({chosen['model']} · {chosen['size']})")
            if chosen.get("has_music_warning"):
                print(f"  {RED}{BOLD}⚠ Este disco parece contener música.{RESET}")
            ans = input(f"\n  Escribe exactamente '{chosen['kname']}' para confirmar (o ENTER para cancelar): ").strip()
            if ans != chosen["kname"]:
                tty.setraw(fd)
                continue

            sys.stdout.write(CLEAR + HIDE_CURSOR)
            run_cmd([INSTALL_HELPER, "install", chosen["kname"]], timeout=15)
            while True:
                st_raw = run_cmd([INSTALL_HELPER, "status"], timeout=8)
                try:
                    job = json.loads(st_raw).get("job") or {}
                except Exception:
                    job = {}
                w, _ = term_size()
                lines = [CLEAR + HIDE_CURSOR, "\n\n"]
                lines.append(center(f"{BOLD}{GOLD}INSTALANDO AUREA OS EN {chosen['dev']}{RESET}", 32, w))
                lines.append("")
                step = f"Paso {job.get('step', '...')} · {job.get('message', 'Procesando...')}"
                lines.append(center(f"{WHITE}{step}{RESET}", len(step), w))
                lines.append("")
                for log_ln in (job.get("log_tail") or [])[-8:]:
                    lines.append(f"  {DIM}{log_ln[: w - 4]}{RESET}")
                sys.stdout.write("\n".join(lines))
                sys.stdout.flush()

                if not job.get("running"):
                    print("\n")
                    if job.get("state") == "done":
                        print(f"  {GREEN}{BOLD}✓ ¡Instalación completada con éxito!{RESET}")
                        print(f"  {WHITE}Apagando en 5 segundos... retira la memoria USB al apagarse.{RESET}")
                        sys.stdout.flush()
                        time.sleep(5)
                        subprocess.run(["systemctl", "poweroff"])
                    else:
                        print(f"  {RED}{BOLD}✗ Error: {job.get('message', 'desconocido')}{RESET}")
                        print(f"  {MUTED}Presiona ENTER para volver...{RESET}")
                        sys.stdout.flush()
                        sys.stdin.read(1)
                    return
                time.sleep(1.5)
    finally:
        try:
            termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)
        except Exception:
            pass
        sys.stdout.write(SHOW_CURSOR)
        sys.stdout.flush()


def main():
    # Ensure we only run on an interactive tty
    if not sys.stdout.isatty():
        return

    stages = [
        (12, "Iniciando núcleo en tiempo real (PREEMPT_RT)..."),
        (28, "Configurando hardware, red y almacenamiento..."),
        (48, "Detectando DAC USB y sincronizando reloj 44.1 kHz..."),
        (72, "Cargando motor Bit-Perfect (Squeezelite + CamillaDSP)..."),
        (88, "Iniciando Lyrion Music Server e interfaz AUREA..."),
        (100, "AUREA OS está listo"),
    ]

    draw_boot_screen(stages[0][0], stages[0][1])
    t0 = time.monotonic()

    # Wait for real service readiness milestones (max ~35s safety cap)
    while time.monotonic() - t0 < 35:
        hw_ok = service_active("aurea-hw-profile") or (time.monotonic() - t0 > 3)
        net_ok = service_active("NetworkManager") and (get_ips() or service_active("auto-hotspot") or (time.monotonic() - t0 > 8))
        dac_ok = bool(get_usb_dac_name()) or (time.monotonic() - t0 > 6)
        audio_ok = service_active("squeezelite") and service_active("camilladsp")
        web_ok = service_active("nginx") and service_active("hifi-signal") and http_ready("http://127.0.0.1/signal/api/status")

        if web_ok and audio_ok:
            draw_boot_screen(100, stages[5][1])
            time.sleep(0.5)
            break
        elif audio_ok:
            draw_boot_screen(*stages[4])
        elif dac_ok and net_ok:
            draw_boot_screen(*stages[3])
        elif net_ok:
            draw_boot_screen(*stages[2])
        elif hw_ok:
            draw_boot_screen(*stages[1])
        else:
            draw_boot_screen(*stages[0])
        time.sleep(0.5)

    from_usb = is_running_from_usb()
    if not from_usb:
        # Installed system: wait briefly if network IP is just coming up, draw final Ready Dashboard once,
        # and exit cleanly! With RemainAfterExit=yes, tty1 keeps the dashboard displayed using 0 MB RAM & 0% CPU.
        for _ in range(6):
            if get_ips() or get_hotspot_active():
                break
            time.sleep(1.0)
        draw_ready_screen(False)
        return

    last_refresh = 0.0

    # Live USB mode only: updates IP/DAC every 6s and listens for ENTER to launch interactive disk installer
    while True:
        now = time.monotonic()
        if now - last_refresh >= 6.0:
            draw_ready_screen(from_usb)
            last_refresh = now
        try:
            r, _, _ = select.select([sys.stdin], [], [], 1.0)
            if r:
                ch = sys.stdin.read(1)
                if from_usb and ch in ("\r", "\n"):
                    run_interactive_installer()
                    last_refresh = 0.0
        except Exception:
            time.sleep(2.0)


if __name__ == "__main__":
    main()
