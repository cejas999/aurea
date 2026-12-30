# 📘 Complete User Manual — AUREA OS v1.6.0

<p align="center">
  <b>Official step-by-step guide covering every feature in AUREA OS</b><br/>
  <a href="MANUAL_ES.md">🇪🇸 Leer en Español</a> · <a href="../README.md">🏠 Back to README</a>
</p>

---

## 📑 Table of Contents
1. [Overview & Bit-Perfect Architecture](#-1-overview--bit-perfect-architecture)
2. [Requirements & Compatibility](#-2-requirements--compatibility)
3. [Fresh Installation (Live USB → Internal Drive)](#-3-fresh-installation-live-usb--internal-drive)
4. [First Boot & Guided Setup Wizard (7 Steps)](#-4-first-boot--guided-setup-wizard-7-steps)
5. [Main Navigation (Desktop, Tablet & Mobile)](#-5-main-navigation-desktop-tablet--mobile)
6. [AUREA Control Panel (`/signal`) — Feature Guide](#-6-aurea-control-panel-signal--feature-guide)
   - [6.1 Sources & Disks](#61-sources--disks)
   - [6.2 Playback & DSP](#62-playback--dsp)
   - [6.3 Appearance & Language](#63-appearance--language)
   - [6.4 Network & Wi-Fi](#64-network--wi-fi)
   - [6.5 System (Cleanup, OTA, Backup & Installer)](#65-system-cleanup-ota-backup--installer)
   - [6.6 Signal Path (Live Bit-Perfect Audit)](#66-signal-path-live-bit-perfect-audit)
7. [CamillaDSP & On-Demand CamillaGUI](#-7-camilladsp--on-demand-camillagui)
8. [Copying Music (Samba) & SSH Access](#-8-copying-music-samba--ssh-access)
9. [Installing AUREA as an App (PWA) & Local HTTPS](#-9-installing-aurea-as-an-app-pwa--local-https)
10. [Quick Troubleshooting (FAQ)](#-10-quick-troubleshooting-faq)

---

## 🎯 1. Overview & Bit-Perfect Architecture

**AUREA OS** is a dedicated Hi-Fi audio streamer OS built on **Debian 12 (Bookworm) with a `PREEMPT_RT` (`6.12`) kernel**, engineered for **100% Bit-Perfect 16-bit / 44.1 kHz playback** with minimal CPU load, low heat, and zero continuous SSD writes.

### Signal Path
```text
Local FLAC / Deezer Hi-Fi (LOSSLESS 16/44.1)
   ↓
Squeezelite (RAM Play: 32 / 64 / 128 MB locked in RAM, digital volume disabled)
   ↓
ALSA Loopback (hw:Loopback,1,0 · S32_LE · 44100 Hz · no dmix)
   ↓
CamillaDSP v4.1.3 (0.0 dB locked on pure profiles · USB ASYNC clock sync · 0 clips)
   ↓
USB DAC (hardware mixer locked at 100% / 0.00 dB)
```

### Automatic Runtime Optimizations
- **Adaptive CPU & IRQ isolation:** isolates USB DAC interrupts (`xhci_hcd`), `camilladsp`, and `squeezelite` on clean audio cores while keeping LAN/Wi-Fi, SATA, LMS, Nginx, and Samba on system cores (`kernel.timer_migration = 0`).
- **Real-Time Priority Hierarchy (`PREEMPT_RT`):** `USB IRQ (FIFO 75)` > `CamillaDSP (FIFO 60)` > `Squeezelite (FIFO 50)`.
- **Cool adaptive scaling:** `schedutil` / `intel_pstate` (`balance_power`) for ultra-low idle heat & power while keeping USB ports permanently awake (`autosuspend = -1`).
- **On-demand services:** `CamillaGUI` uses **`0 MB` RAM** when closed and stops automatically after 10 minutes idle. The Settings overlay pauses polling (`0%` CPU) while hidden.
- **Zero continuous SSD writes:** volatile RAM `journald` (`Storage=volatile`, max `16 MB`) and CamillaDSP log stored in `/run/camilladsp/camilladsp.log`.

---

## 💻 2. Requirements & Compatibility

- **CPU Architecture:** any `x86_64` PC or Mini PC (Intel or AMD, includes both Intel & AMD microcode).
- **RAM:** **2 GB to 64 GB**. Adaptive hardware profile (`aurea-hw-profile.sh`) automatically tunes **RAM Play** and **ZRAM LZ4**:
  - `≥ 6 GB` → `128 MB` RAM Play, ZRAM off.
  - `3 – 5 GB` → `64 MB` RAM Play + `512 MB` ZRAM LZ4.
  - `1 – 2 GB` → `32 MB` RAM Play + `384–512 MB` ZRAM LZ4.
- **Boot Mode:** hybrid **UEFI** and **Legacy BIOS / CSM**.
- **Storage:** NVMe (incl. Intel VMD), SATA SSD/HDD, eMMC, or USB (≥ 8 GB).
- **Networking:** Ethernet (recommended) and universal Wi-Fi (Intel, Realtek `rtw88`/`rtw89`, Atheros, MediaTek).
- **Audio Output:** any stereo or multichannel USB DAC (including **Okto Research dac8 PRO 8ch**).

---

## 🚀 3. Fresh Installation (Live USB → Internal Drive)

1. **Download** `AUREA-v1.6.0-x86_64.img.xz` (`544 MB`) from [GitHub Releases](https://github.com/cejas999/aurea/releases/tag/v1.6.0).
2. **Flash it directly** *(no need to extract)* to a **≥ 8 GB USB drive** using **BalenaEtcher** or **Rufus**.
3. **Boot the target PC from the USB drive**:
   - You will see the silent **`AUREA OS`** boot screen with a live progress bar.
   - AUREA starts in **Live USB mode** without erasing any internal disk.
4. **Install to an internal disk:**
   - **Option A — With monitor & keyboard:** once **`SISTEMA LISTO`** appears, press **`ENTER`**, select your SSD/NVMe/eMMC using arrow keys, confirm, wait ~1 minute, remove the USB after shutdown, and power back on.
   - **Option B — Headless:** open `http://streamer.local` (or fallback Wi-Fi `Streamer-Setup` → `http://10.42.0.1`), go to **`☰ AUREA` → `System` → `Install AUREA to Internal Disk`**, pick the disk, confirm, wait ~1 minute, click **Shut Down**, and unplug the USB.

> On first boot from the internal disk, AUREA automatically **expands** the root partition to 100% of the drive (`sgdisk -e` + `resize2fs`) and generates unique SSH host keys and `machine-id`.

---

## 🧙‍♂️ 4. First Boot & Guided Setup Wizard (7 Steps)

On first boot, AUREA automatically opens its **Volumio-inspired setup wizard** at **`/signal/setup`** (and you can re-launch it anytime from **System → First-Run Setup Wizard → Launch Wizard**):

| Step | Tab | Purpose |
|---|---|---|
| **1** | **Language** | Choose **Español** or **English** (switches the entire wizard live without reload) and your **time zone**. Syncs automatically with AUREA and Lyrion Music Server. |
| **2** | **Name** | Set your device hostname (e.g., `streamer` → `http://streamer.local` & `\\streamer\musica`). |
| **3** | **Output** | Displays detected **USB DACs** and confirms **Bit-Perfect 16-bit / 44.1 kHz** routing. |
| **4** | **Network** | Shows Ethernet status or lets you scan and join a Wi-Fi network. |
| **5** | **Music** | Lists external USB/SSD drives for 1-click mounting into your library. |
| **6** | **Deezer** | *(Optional)* Paste your **ARL** token to enable **Deezer Hi-Fi (`LOSSLESS` 16/44.1)**. |
| **7** | **Done** | Shows your summary (URL, Samba share, language, Bit-Perfect status) and launches AUREA. |

The fixed footer shows **`Step X of 7`** with **`Skip`**, **`Previous`**, and **`Next` / `Done`**.

---

## 📱 5. Main Navigation (Desktop, Tablet & Mobile)

- **Home:** displays **`Recently Added Albums`** with a direct **`▶` quick-play button** on each cover and source badge (`Local` / `Deezer`).
- **My Music:** browse your library with quick virtual library pills (`All` / `Music` / `Variada`), **Search** icon, and **view toggle** (list/grid).
- **`☰ AUREA` side drawer:**
  - `My Music`, `Deezer`, `Apps`, `Sources & Disks`, `Playback & DSP`, `DSP Editor` (opens CamillaGUI in a new tab), `Appearance`, `Network & Wi-Fi`, `System`, and `Advanced LMS Panel` (dark mode).
- **Mobile thumb navigation:** 4-button bottom bar for one-handed use (auto-hides on *Now Playing* and *Settings*).
- **Dynamic favicon:** updates automatically between **Play**, **Pause**, and idle states.
- **Auto-reconnect overlay:** shows **`Reconnecting to AUREA...`** during restarts and reloads automatically once online.

---

## 🎛️ 6. AUREA Control Panel (`/signal`) — Feature Guide

### 6.1 Sources & Disks
- **Library stats:** artists, albums, tracks, and total duration.
- **Virtual libraries:** switch active library or trigger a rescan.
- **Deezer Hi-Fi (`LOSSLESS` 16/44.1):** paste your ARL token to link, check status, or unlink. Protected against accidental token wipe when booting offline.
- **Plug & Play Disk Manager:**
  - **Mount / Unmount** external drives (`ext4`, `ntfs`, `exfat`, `fat32`, `btrfs`, `xfs`) with `noatime`.
  - **Format blank drive** (safely restricted to unpartitioned drives only; never touches the OS disk).
  - **Check / Repair (`fsck`)** partitions directly from the web UI.
  - **Rename label** on music drives.
  - Copy-ready **Samba** paths for Windows and macOS.

### 6.2 Playback & DSP
- **Smart Discovery (Roon Radio style):** choose what plays automatically when an album or queue finishes:
  - `Off`
  - `Deezer Smart Radio (Roon Radio Style)` — FLAC 16/44.1 with local fallback if offline.
  - `Deezer Flow` — Infinite personalized mix.
  - `Local Library · Same genre` — 100% offline.
  - `Local Library · Smart mix` — Shuffles across your entire local library.
  *(Stored per player/device).*
- **Audio Output (DAC):** detects USB DACs, remembers preferred profile per DAC model, and locks hardware mixer at **100% / 0.00 dB**.
- **CamillaDSP Profiles:** switch between pure stereo (`stereo_default_44k.yml`) or multichannel (`okto_8ch_44k.yml`, etc.), plus direct launch to **CamillaGUI Studio**.

### 6.3 Appearance & Language
- **System Language (`Español` / `English`):** syncs across the AUREA panel, drawer, setup wizard, and **Lyrion Music Server**.
- **Accent color:** **Champagne Gold**, **Emerald Manifest**, or **Platinum & Cyan**.
- **Artwork backdrop:** `Vivid`, `Subtle`, or `OLED`.
- **Bit-Perfect badge:** toggle header badge visibility.

### 6.4 Network & Wi-Fi
- Live **Ethernet** and **Wi-Fi** status (IP, SSID, signal strength).
- **Scan, connect, and forget** Wi-Fi networks.
- **Emergency fallback Hotspot:** if no Ethernet or known Wi-Fi is found after ~25 s, AUREA starts:
  - **SSID:** `Streamer-Setup`
  - **Password:** `12345678`
  - **URL:** `http://10.42.0.1/signal#network`

### 6.5 System (Cleanup, OTA, Backup & Installer)
- **Live metrics (on demand):** kernel, uptime, CPU temperature, RAM, CPU %, clock speed, and disk usage. *(Only queried while this tab is open).*
- **First-Run Setup Wizard:** click **`Launch Wizard`** to re-run the 7-step setup anytime.
- **Master Config Backup (`.tar.gz`):** downloads your CamillaDSP/FIR configs, DAC memory, Deezer config, libraries, and appearance.
- **System Updates (OTA):** 1-click GitHub OTA updates for **AUREA OS** (keeps Wi-Fi, Deezer, music, and DSP filters untouched), plus **Debian APT**, **Lyrion Music Server**, and **CamillaDSP**. Includes a **Rollback** button to revert to the previous OTA version.
- **Cleanup & Maintenance + SSD TRIM:** clears APT cache, old logs, temp files (> 24 h), rebuildable LMS template cache, and runs **`fstrim`** without interrupting playback.
- **Install to Internal Disk** *(shown when booted from Live USB)*.
- **Power controls:** safe reboot or shutdown.

### 6.6 Signal Path (Live Bit-Perfect Audit)
Continuously verifies 5 checks:
1. `volume_fixed_100` — LMS digital volume disabled (`digitalVolumeControl = 0`).
2. `replay_gain_off` — ReplayGain disabled.
3. `camilla_unity_0db` — CamillaDSP locked at **`0.0 dB`** unity gain, unmuted.
4. `zero_clips` — **`0`** clipped samples.
5. `rate_44100_locked` — Sample rate locked at **`44.1 kHz`**.

Verdicts: **`BIT_PERFECT`** (100% pure), **`ENHANCED`** (64-bit DSP/FIR active), **`STANDBY`** (idle), or **`WARNING`** (check path).

---

## 🎚️ 7. CamillaDSP & On-Demand CamillaGUI

- On **pure profiles** (no active filters), AUREA locks **`0.0 dB`**, preserving **identical SHA-256 bit-exact output** (`0 / 88,200` altered samples).
- When an external USB DAC is **powered off or unplugged**, CamillaDSP waits cleanly (`-w`, **`0%` CPU**, zero restart loops).
- **CamillaGUI** uses **socket activation on demand**:
  - Idle: **`0 MB` RAM**.
  - On click (**DSP Editor**): wakes up in `< 1 s`.
  - After **10 minutes** idle: shuts down automatically and frees RAM.

---

## 📂 8. Copying Music (Samba) & SSH Access

| Service | Address / Login | Notes |
|---|---|---|
| **AUREA Web UI** | `http://streamer.local` | Or `http://<hostname>.local` / local IP |
| **Control Panel** | `http://streamer.local/signal` | Also inside `☰ AUREA` |
| **Music Folder (Samba)** | `\\streamer\musica` | Copy FLAC folders straight from PC/Mac |
| **CamillaGUI Studio** | `http://streamer.local/gui/index.html` | Starts on demand when opened |
| **Advanced LMS Panel** | `/DarkLogic/settings/index.html` | Dark mode |
| **SSH** | User: `audiohifi` · Pass: `audio` | Changing the default password is recommended |

---

## 📲 9. Installing AUREA as an App (PWA) & Local HTTPS

- `v1.6.0` ships with the official AUREA `manifest.json`, separated `192×192` & `512×512` `any`/`maskable` PNG icons, and a zero-cache pass-through Service Worker (`/sw.js`).
- **Android / Chrome:** open AUREA, tap **`⋮` → Add to Home screen → Install / Create shortcut**.
- **Optional local HTTPS:** a private local Root CA (`aurea-ca.crt`) can be generated per device for a valid padlock without internet or port forwarding. *(Private keys and certs are never included in the master image or GitHub).*

---

## 🛠️ 10. Quick Troubleshooting (FAQ)

- **No sound / `STANDBY`:** verify your USB DAC is powered on and selected under **Playback & DSP**. When disconnected, CamillaDSP waits silently (`-w`).
- **Cannot find the Mini PC on the network:** wait ~25 s without Ethernet and join Wi-Fi **`Streamer-Setup`** (password `12345678`), then browse to `http://10.42.0.1/signal#network`.
- **Smart Discovery is off on a second Mini PC:** enable it per player under **Playback & DSP → Smart Discovery**.
- **Need to revert an OTA update:** open **System → Updates** and click **Rollback**.
- **Want to re-run initial setup without reflashing:** open **System → First-Run Setup Wizard → Launch Wizard**.
