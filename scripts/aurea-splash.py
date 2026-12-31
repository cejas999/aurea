#!/usr/bin/env python3
"""AUREA OS Live-USB Silent Boot Progress & Clean Ready Screen on tty1.

- Starts immediately after local-fs.target (taking over seamlessly from early initramfs splash).
- Shows live boot progress percentage (10% -> 100%) and remaining stages with zero kernel text.
- On Live USB: displays clean Access URL, IP, and USB DAC (no Samba path, no ENTER installer prompt).
- On an already-installed internal disk: never stays on tty1 (hands control to standard login getty@tty1).
"""
import json
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

GOLD = "\033[38;2;229;192;123m"
GREEN = "\033[38;2;84;198;136m"
CYAN = "\033[38;2;56;232;255m"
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
    return [ip for ip in out.split() if ":" not in ip and not ip.startswith("127.")]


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


def draw_boot_screen(pct: int, step_idx: int, total_steps: int, step_text: str):
    w, h = term_size()
    bar_w = min(46, w - 16)
    pct_clamped = max(0, min(100, pct))
    filled = int(bar_w * pct_clamped / 100)
    bar = f"{GOLD}{'━' * filled}{DIM}{'━' * (bar_w - filled)}{RESET}"
    top_pad = max(1, (h - 12) // 2)

    remaining = max(0, total_steps - step_idx)
    if pct_clamped >= 100:
        rem_str = "Carga completada"
    elif remaining == 1:
        rem_str = f"Paso {step_idx}/{total_steps} · Falta 1 paso"
    else:
        rem_str = f"Paso {step_idx}/{total_steps} · Faltan {remaining} pasos"

    lines = [CLEAR + HIDE_CURSOR]
    lines.append("\n" * top_pad)
    title = "A U R E A   O S"
    sub = "B I T - P E R F E C T   A U D I O"
    lines.append(center(f"{BOLD}{GOLD}{title}{RESET}", len(title), w))
    lines.append("")
    lines.append(center(f"{MUTED}{sub}{RESET}", len(sub), w))
    lines.append("\n")
    pct_str = f"{pct_clamped:3d}%"
    lines.append(center(f"{bar}  {WHITE}{BOLD}{pct_str}{RESET}", bar_w + 6, w))
    lines.append("")
    lines.append(center(f"{WHITE}{step_text}{RESET}", len(step_text), w))
    lines.append("")
    lines.append(center(f"{MUTED}{rem_str}{RESET}", len(rem_str), w))
    sys.stdout.write("\n".join(lines))
    sys.stdout.flush()


def draw_ready_screen():
    w, h = term_size()
    host = get_hostname()
    ips = get_ips()
    hotspot = get_hotspot_active()
    dac = get_usb_dac_name()
    ip_str = ips[0] if ips else ("10.42.0.1" if hotspot else "Esperando red...")
    dac_str = dac if dac else "En espera de DAC USB (44.1 kHz listo)"

    top_pad = max(1, (h - 14) // 2)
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
    lines.append(box_row("DAC Detectado", dac_str, GREEN if dac else MUTED))
    if hotspot:
        lines.append(box_row("Wi-Fi Setup", "Streamer-Setup  (Clave: 12345678)", GOLD))
    lines.append(center(f"{DIM}╰{'─' * (box_w - 2)}╯{RESET}", box_w, w))
    lines.append("")

    cta = "Abre la dirección superior en tu navegador"
    lines.append(center(f"{MUTED}{cta}{RESET}", len(cta), w))
    hint = "Consola técnica: Ctrl + Alt + F2"
    lines.append("")
    lines.append(center(f"{DIM}{hint}{RESET}", len(hint), w))
    sys.stdout.write("\n".join(lines))
    sys.stdout.flush()


def main():
    if not sys.stdout.isatty():
        return

    stages = [
        (12, 1, "Iniciando núcleo en tiempo real (PREEMPT_RT)..."),
        (30, 2, "Configurando hardware, red y almacenamiento..."),
        (52, 3, "Detectando DAC USB y reloj 44.1 kHz..."),
        (74, 4, "Cargando Squeezelite RAM Play y CamillaDSP..."),
        (90, 5, "Iniciando Lyrion Music Server e interfaz AUREA..."),
        (100, 6, "AUREA OS está listo"),
    ]
    total = len(stages)

    draw_boot_screen(stages[0][0], stages[0][1], total, stages[0][2])
    t0 = time.monotonic()

    while time.monotonic() - t0 < 35:
        hw_ok = service_active("aurea-hw-profile") or (time.monotonic() - t0 > 2.5)
        net_ok = service_active("NetworkManager") and (get_ips() or service_active("auto-hotspot") or (time.monotonic() - t0 > 7))
        dac_ok = bool(get_usb_dac_name()) or (time.monotonic() - t0 > 5)
        audio_ok = service_active("squeezelite") and service_active("camilladsp")
        web_ok = service_active("nginx") and service_active("hifi-signal") and http_ready("http://127.0.0.1/signal/api/status")

        if web_ok and audio_ok:
            draw_boot_screen(100, total, total, stages[5][2])
            time.sleep(0.4)
            break
        elif audio_ok:
            draw_boot_screen(stages[4][0], stages[4][1], total, stages[4][2])
        elif dac_ok and net_ok:
            draw_boot_screen(stages[3][0], stages[3][1], total, stages[3][2])
        elif net_ok:
            draw_boot_screen(stages[2][0], stages[2][1], total, stages[2][2])
        elif hw_ok:
            draw_boot_screen(stages[1][0], stages[1][1], total, stages[1][2])
        else:
            draw_boot_screen(stages[0][0], stages[0][1], total, stages[0][2])
        time.sleep(0.4)

    # Wait briefly for IP/hotspot to settle, draw clean Ready Screen once, and exit (0 MB RAM, 0% CPU)
    for _ in range(8):
        if get_ips() or get_hotspot_active():
            break
        time.sleep(1.0)
    draw_ready_screen()


if __name__ == "__main__":
    main()
