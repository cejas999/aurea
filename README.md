# AUREA · Bit-Perfect Hi-Fi Audio Streamer OS

Sistema operativo y capa de control **AUREA** construido sobre **Debian 12 (Bookworm)** con kernel **`PREEMPT_RT`** (`6.12-rt-amd64`), diseñado para reproducción **Bit-Perfect estricta a 16-bit / 44.1 kHz** con **RAM Play**, **CamillaDSP** (hasta 8 canales / FIR 65,536 taps), **Lyrion Music Server (LMS)**, **Deezer Hi-Fi FLAC** y compatibilidad universal con PCs modernos y de bajos recursos (2 GB – 64 GB RAM).

## Arquitectura del repositorio

```text
backend/      Servidor de control y auditoría Bit-Perfect (aiohttp :5055, proxied en /signal)
ui/           Personalización de interfaz AUREA v1.2 sobre Material Skin (escritorio, tablet y móvil)
scripts/      Instalador híbrido UEFI+BIOS, constructor de imagen .img.xz, auto-DAC,
              perfil adaptativo low-RAM/ZRAM, limpieza del sistema, discos, Wi-Fi y guardián Bit-Perfect
systemd/      Servicios y timers optimizados (jerarquía RT, arranque no bloqueante, wait-online rápido)
config/       ALSA Loopback estricto, Nginx, Samba, sysctl, limits, modprobe, udev y perfiles CamillaDSP
```

## Características principales

- **Audio Bit-Perfect verificado bit a bit (SHA-256)**
  - Pipeline estricto: `FLAC/Deezer LOSSLESS` → `Squeezelite (RAM Play adaptativo)` → `ALSA Loopback (S32_LE / 44100 Hz)` → `CamillaDSP v4.1.3 (0.0 dB)` → `DAC USB ASYNC`.
  - **Sincronización de reloj sin remuestreo** (`enable_rate_adjust: true`, `resampler: null`).
  - **Jerarquía Tiempo Real determinista**: `USB xHCI IRQ (SCHED_FIFO 75)` > `CamillaDSP (60)` > `Squeezelite (50)`.
  - **Blindaje 24/7**: volumen digital desactivado, ReplayGain OFF, fader puro bloqueado en `0.0 dB` y mixer hardware USB al `100%`.
- **Compatibilidad universal (2 GB – 64 GB RAM)**
  - Arranque híbrido **UEFI (`BOOTX64.EFI`) + Legacy BIOS/CSM (`i386-pc`)**.
  - Microcode **Intel + AMD**, `MODULES=most` (NVMe/VMD, SATA, eMMC, USB/UAS, VirtIO), firmwares Ethernet/Wi-Fi completos.
  - Perfil adaptativo automático al arrancar (`scripts/aurea-hw-profile.sh`): `128 MB` RAM Play (≥ 6 GB), `64 MB` (3–5 GB), `32 MB` (1–2 GB) + **ZRAM LZ4** automático en `< 5 GB RAM`.
- **Mantenimiento e instalación**
  - Herramienta integrada de **Limpieza del Sistema + SSD TRIM** (`Sistema` → `Limpieza y Mantenimiento`).
  - Instalador **Live USB → Disco Interno** con bloqueo anti-colisión `udev`, UUIDs únicos y swap adaptativo.
  - Red portable: mDNS (`http://streamer.local`), Samba (`\\streamer\musica`) y hotspot de emergencia **`Streamer-Setup`** (clave `12345678`, `http://10.42.0.1/signal#network`).

## Versiones

- **`v1.3`** — Pantalla de carga silenciosa **AUREA OS** en `tty1` con barra de progreso en vivo e instalador interactivo (`ENTER` en USB Live), **Asistente Web de Configuración Inicial** (4 pasos: idioma, zona horaria, nombre del equipo `.local`, red Wi-Fi y DAC/Deezer), GRUB silencioso y `NetworkManager-wait-online` sin errores en arranque sin red (`SuccessExitStatus=1`).
- **`v1.2.1`** — Perfil adaptativo low-RAM/ZRAM, parche anti-corrupción ARL de Deezer (`LOSSLESS` 16/44.1), limpieza del sistema + SSD TRIM y UI AUREA v1.2.

> **Nota de seguridad:** Este repositorio contiene únicamente código fuente, scripts y plantillas limpias. No incluye tokens ARL de Deezer, credenciales Wi-Fi, bases de datos personales ni llaves SSH.
