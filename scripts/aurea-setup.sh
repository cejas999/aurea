#!/usr/bin/env python3
"""AUREA First-Run Setup Helper (root-only via sudoers)."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ENV = dict(os.environ, LC_ALL="C", LANG="C", PATH="/usr/sbin:/usr/bin:/sbin:/bin")
SETUP_FILE = Path("/etc/aurea-setup.json")
ALLOWED_LANGS = {
    "es": ("es_CO.UTF-8", "es_CO:es"),
    "en": ("en_US.UTF-8", "en_US:en"),
}


def run_cmd(args, timeout=20):
    return subprocess.run(args, capture_output=True, text=True, env=ENV, timeout=timeout)


def sanitize_hostname(name: str) -> str:
    s = (name or "").strip().lower()
    s = re.sub(r"[^a-z0-9-]+", "-", s).strip("-")
    s = re.sub(r"-{2,}", "-", s)[:32]
    return s or "streamer"


def read_status() -> dict:
    done = False
    lang = "es"
    tz = "America/Bogota"
    if SETUP_FILE.is_file():
        try:
            d = json.loads(SETUP_FILE.read_text(encoding="utf-8"))
            done = bool(d.get("completed"))
            if d.get("language") in ALLOWED_LANGS:
                lang = d["language"]
            if d.get("timezone"):
                tz = str(d["timezone"])
        except Exception:
            pass
    host = "streamer"
    try:
        host = Path("/etc/hostname").read_text(encoding="utf-8").strip() or "streamer"
    except OSError:
        pass
    return {"ok": True, "completed": done, "hostname": host, "language": lang, "timezone": tz}


def apply_setup(payload_raw: str):
    d = json.loads(payload_raw or "{}")
    new_host = sanitize_hostname(d.get("hostname", "streamer"))
    lang = d.get("language", "es")
    if lang not in ALLOWED_LANGS:
        lang = "es"
    tz = (d.get("timezone") or "America/Bogota").strip()
    if not re.match(r"^[A-Za-z0-9_/+.-]{3,64}$", tz):
        tz = "America/Bogota"

    old_host = read_status()["hostname"]

    # 1. Hostname (updates mDNS http://<host>.local & Samba \\<host>\musica)
    if new_host != old_host:
        Path("/etc/hostname").write_text(new_host + "\n", encoding="utf-8")
        run_cmd(["hostnamectl", "set-hostname", new_host])
        hosts_p = Path("/etc/hosts")
        if hosts_p.is_file():
            txt = hosts_p.read_text(encoding="utf-8", errors="ignore")
            if re.search(r"^127\.0\.1\.1\s+", txt, flags=re.M):
                txt = re.sub(r"^127\.0\.1\.1\s+.*$", f"127.0.1.1\t{new_host}", txt, flags=re.M)
            else:
                txt += f"\n127.0.1.1\t{new_host}\n"
            hosts_p.write_text(txt, encoding="utf-8")
        run_cmd(["systemctl", "restart", "avahi-daemon.service"])
        run_cmd(["systemctl", "restart", "smbd.service"])

    # 2. Timezone (non-fatal if tzdata lacks custom name)
    run_cmd(["timedatectl", "set-timezone", tz])

    # 3. Locale default (non-fatal)
    loc, loc_lang = ALLOWED_LANGS[lang]
    Path("/etc/default/locale").write_text(f"LANG={loc}\nLANGUAGE={loc_lang}\n", encoding="utf-8")

    # 4. Save completion flag
    SETUP_FILE.write_text(
        json.dumps(
            {
                "completed": True,
                "hostname": new_host,
                "language": lang,
                "timezone": tz,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    os.chmod(SETUP_FILE, 0o644)

    print(json.dumps({
        "ok": True,
        "completed": True,
        "hostname": new_host,
        "hostname_changed": new_host != old_host,
        "language": lang,
        "timezone": tz,
        "url": f"http://{new_host}.local",
    }, ensure_ascii=False))


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status":
        print(json.dumps(read_status(), ensure_ascii=False))
    elif cmd == "apply":
        raw = sys.stdin.read()
        apply_setup(raw)
    elif cmd == "reset":
        if SETUP_FILE.exists():
            SETUP_FILE.unlink()
        print(json.dumps({"ok": True, "completed": False}))
    else:
        sys.stderr.write("Uso: aurea-setup.sh <status|apply|reset>\n")
        sys.exit(2)


if __name__ == "__main__":
    main()
