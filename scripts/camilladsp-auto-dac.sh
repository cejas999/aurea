#!/usr/bin/env python3
import os
import re
import subprocess
import sys
from pathlib import Path
import yaml

STATEFILE = Path("/etc/camilladsp/statefile.yml")
CONFIG_DIR = Path("/etc/camilladsp/configs")
ACTIVE_LINK = Path("/etc/camilladsp/active_config.yml")
PROFILES_MAP = Path("/etc/camilladsp/dac_profiles.yml")


def load_profiles_map():
    default_map = {
        "by_card": {
            "DAC8PRO": "okto_8ch_44k.yml",
            "OKTO": "okto_8ch_44k.yml",
            "D30": "stereo_default_44k.yml",
        },
        "default_usb": "stereo_default_44k.yml",
        "fallback_internal": "stereo_default_44k.yml",
    }
    if PROFILES_MAP.is_file():
        try:
            data = yaml.safe_load(PROFILES_MAP.read_text(encoding="utf-8")) or {}
            default_map.update(data)
            if not isinstance(default_map.get("by_card"), dict):
                default_map["by_card"] = {}
        except Exception:
            pass
    return default_map


def detect_first_usb_card():
    usb_card = None
    usb_idx = None
    cards = set()
    try:
        for line in Path("/proc/asound/cards").read_text(encoding="utf-8", errors="ignore").splitlines():
            m = re.match(r"^\s*(\d+)\s+\[([^\s\]]+)\s*\]:\s*([^\s]+)", line)
            if m:
                idx, cid, drv = m.group(1), m.group(2), m.group(3)
                cards.add(idx)
                cards.add(cid)
                if drv == "USB-Audio" and usb_card is None:
                    usb_card = cid
                    usb_idx = idx
    except OSError:
        pass
    return usb_card, usb_idx, cards


def detect_usb_max_channels(card_idx):
    if card_idx is None:
        return 2
    try:
        stream0 = Path(f"/proc/asound/card{card_idx}/stream0").read_text(encoding="utf-8", errors="ignore")
        chans = [int(x) for x in re.findall(r"Channels:\s*(\d+)", stream0)]
        return max(chans) if chans else 2
    except OSError:
        return 2


def ensure_usb_dac_unity_mixer(card_id):
    """Ensure every ALSA UAC2 playback control on the USB DAC is at 100% / 0.00 dB and unmuted."""
    if not card_id:
        return
    try:
        r = subprocess.run(["/usr/bin/amixer", "-c", card_id, "scontrols"], capture_output=True, text=True, timeout=5)
        if r.returncode != 0:
            return
        for line in r.stdout.splitlines():
            m = re.match(r"^Simple mixer control '([^']+)',(\d+)", line.strip())
            if m:
                ctrl_spec = f"{m.group(1)},{m.group(2)}"
                subprocess.run(
                    ["/usr/bin/amixer", "-c", card_id, "sset", ctrl_spec, "100%", "unmute"],
                    capture_output=True, text=True, timeout=5
                )
    except Exception:
        pass


def choose_profile(usb_card, usb_idx, pmap):
    by_card = pmap.get("by_card") or {}
    if usb_card:
        if usb_card in by_card:
            cand = CONFIG_DIR / by_card[usb_card]
            if cand.is_file():
                return cand
        up = usb_card.upper()
        for key, fname in by_card.items():
            if key.upper() in up:
                cand = CONFIG_DIR / fname
                if cand.is_file():
                    return cand
        if detect_usb_max_channels(usb_idx) >= 8:
            okto_cfg = CONFIG_DIR / "okto_8ch_44k.yml"
            if okto_cfg.is_file():
                return okto_cfg
        return CONFIG_DIR / pmap.get("default_usb", "stereo_default_44k.yml")
    return CONFIG_DIR / pmap.get("fallback_internal", "stereo_default_44k.yml")


def main():
    pmap = load_profiles_map()
    usb_card, usb_idx, _ = detect_first_usb_card()
    target_cfg = choose_profile(usb_card, usb_idx, pmap)
    if not target_cfg.is_file():
        target_cfg = CONFIG_DIR / "stereo_default_44k.yml"
    if not target_cfg.is_file():
        sys.exit(0)

    if usb_card:
        ensure_usb_dac_unity_mixer(usb_card)

    target_dev = f"hw:{usb_card},0,0" if usb_card else "hw:0,0"

    content = target_cfg.read_text(encoding="utf-8")
    m = re.search(
        r"(playback:\s*\n(?:[ \t]+.*\n)*?[ \t]+device:\s*[\"']?)([^\"'\n]+)([\"']?)",
        content,
    )
    if m and m.group(2).strip() != target_dev:
        new_content = content[: m.start(2)] + target_dev + content[m.end(2) :]
        target_cfg.write_text(new_content, encoding="utf-8")

    resolved = str(target_cfg.resolve())
    try:
        if ACTIVE_LINK.is_symlink() or ACTIVE_LINK.exists():
            ACTIVE_LINK.unlink()
        ACTIVE_LINK.symlink_to(resolved)
    except OSError:
        pass

    st = {}
    if STATEFILE.is_file():
        try:
            st = yaml.safe_load(STATEFILE.read_text(encoding="utf-8")) or {}
        except Exception:
            st = {}
    changed = False
    if st.get("config_path") != resolved:
        st["config_path"] = resolved
        changed = True
    # Lock main fader to 0.0 dB / unmuted in statefile when starting a pure Bit-Perfect profile
    try:
        cfg_data = yaml.safe_load(target_cfg.read_text(encoding="utf-8")) or {}
        pipeline = cfg_data.get("pipeline") or []
        has_active_dsp = any(not step.get("bypassed", False) for step in pipeline)
        if not has_active_dsp:
            vols = st.get("volume")
            mutes = st.get("mute")
            if isinstance(vols, list) and vols and abs(float(vols[0])) > 0.001:
                vols[0] = 0.0
                changed = True
            if isinstance(mutes, list) and mutes and bool(mutes[0]):
                mutes[0] = False
                changed = True
    except Exception:
        pass
    if changed:
        STATEFILE.write_text(yaml.safe_dump(st, default_flow_style=False), encoding="utf-8")

    print(f"AUREA Auto-DAC: card={usb_card or 'internal'} -> profile={target_cfg.name} ({target_dev})")


if __name__ == "__main__":
    main()
