<p align="center">
  <img src="docs/images/aurea-banner.svg" alt="AUREA OS — Bit-Perfect Hi-Fi Audio Streamer" width="100%"/>
</p>

<p align="center">
  <a href="https://github.com/cejas999/aurea/releases/tag/v1.6.1"><img src="https://img.shields.io/badge/Release-v1.6.1-e5c07b?style=for-the-badge&labelColor=0d1117" alt="Release v1.6.1"/></a>
  <img src="https://img.shields.io/badge/Kernel-6.12%20PREEMPT__RT-54c688?style=for-the-badge&labelColor=0d1117" alt="Kernel PREEMPT_RT"/>
  <img src="https://img.shields.io/badge/Audio-Bit--Perfect%2016%2F44.1-38e8ff?style=for-the-badge&labelColor=0d1117" alt="Bit-Perfect"/>
  <img src="https://img.shields.io/badge/DSP-CamillaDSP%20v4.1.3-c99a4b?style=for-the-badge&labelColor=0d1117" alt="CamillaDSP"/>
  <img src="https://img.shields.io/badge/Boot-UEFI%20%2B%20Legacy%20BIOS-8e9ab0?style=for-the-badge&labelColor=0d1117" alt="UEFI + BIOS"/>
  <img src="https://img.shields.io/badge/RAM-2%20GB%20a%2064%20GB-54c688?style=for-the-badge&labelColor=0d1117" alt="Adaptive RAM"/>
</p>

<p align="center">
  <b>Sistema operativo Hi-Fi de referencia</b> construido sobre <b>Debian 12 (Bookworm) PREEMPT_RT</b>.<br/>
  100% <b>Bit-Perfect</b>, multiidioma (<b>Español / English</b>), ultra liviano, silencioso, clonable y compatible con cualquier PC o Mini PC x86_64.
</p>

<p align="center">
  <a href="https://aureahifi.com"><img src="https://img.shields.io/badge/🌐_Sitio_Oficial-aureahifi.com-e5c07b?style=for-the-badge&labelColor=0d1117" alt="aureahifi.com"/></a>
  <a href="docs/MANUAL_ES.md"><img src="https://img.shields.io/badge/📘_Manual_Completo-Español-54c688?style=for-the-badge&labelColor=0d1117" alt="Manual Español"/></a>
  <a href="docs/MANUAL_EN.md"><img src="https://img.shields.io/badge/📘_Complete_Manual-English-38e8ff?style=for-the-badge&labelColor=0d1117" alt="English Manual"/></a>
</p>

---

## 📑 Tabla de contenidos
- [✨ ¿Qué es AUREA OS?](#-qué-es-aurea-os)
- [🖼️ Galería de la interfaz](#️-galería-de-la-interfaz)
- [🎛️ Ruta de audio Bit-Perfect (verificada bit a bit)](#️-ruta-de-audio-bit-perfect-verificada-bit-a-bit)
- [⚡ Jerarquía en Tiempo Real (PREEMPT_RT)](#-jerarquía-en-tiempo-real-preempt_rt)
- [💻 Compatibilidad universal y PCs de bajos recursos](#-compatibilidad-universal-y-pcs-de-bajos-recursos)
- [🚀 Instalación rápida en 3 pasos](#-instalación-rápida-en-3-pasos)
- [🧙‍♂️ Asistente Web de Configuración Inicial](#️-asistente-web-de-configuración-inicial)
- [🧹 Limpieza del Sistema y mantenimiento SSD](#-limpieza-del-sistema-y-mantenimiento-ssd)
- [🌐 Accesos de red y credenciales por defecto](#-accesos-de-red-y-credenciales-por-defecto)
- [📁 Estructura del repositorio](#-estructura-del-repositorio)
- [📜 Historial de versiones](#-historial-de-versiones)
- [🔒 Seguridad y privacidad](#-seguridad-y-privacidad)

---

## ✨ ¿Qué es AUREA OS?

**AUREA OS** transforma cualquier Mini PC o computador `x86_64` (desde un Celeron antiguo con 2 GB de RAM hasta un Intel N100/N150 o AMD moderno) en un **streamer de audio digital audiófilo** con acabado comercial:

- 🎯 **Bit-Perfect real a 16-bit / 44.1 kHz**, demostrado matemáticamente con hash **SHA-256 idéntico** entre entrada y salida (`0` muestras alteradas de `88,200`).
- 🧠 **RAM Play adaptativo (32 / 64 / 128 MB)**: las canciones se decodifican y fijan en RAM física (`VmLck`), logrando **`0 bytes` de lectura en disco** durante la reproducción.
- 🕰️ **Sincronización de reloj sin remuestreo** (`enable_rate_adjust: true`, `resampler: null`): el bucle ALSA se alinea al cristal maestro `USB ASYNC` del DAC sin modificar ni un solo bit.
- 🎚️ **CamillaDSP v4.1.3 integrado**: listo tanto para estéreo puro (`0.0 dB` blindado) como para sistemas multicanal/triamplificados **Okto Research dac8 PRO (8 canales, FIR 65,536 taps `F64_LE`)**.
- 🎵 **Lyrion Music Server + Deezer Hi-Fi (`LOSSLESS` 16/44.1)**: incluye parche anti-borrado de ARL al reiniciar sin conexión y Descubrimiento Inteligente estilo Roon Radio.
- 🔄 **Actualizaciones OTA en 1 clic**: actualiza interfaz, panel y scripts en cualquier Mini PC desde **Sistema → Actualizaciones** sin volver a flashear la imagen ni perder tus ajustes.
- 📱 **Experiencia móvil de referencia**: barra inferior de navegación para una mano, subbarra `Mi Música` en 2 filas sin recortes y panel de Ajustes con 5 pestañas siempre visibles.
- 🖥️ **Pantalla de carga silenciosa en `tty1`**: barra de progreso en vivo, panel con IP/DAC/Samba e **instalador interactivo con tecla `ENTER`** al arrancar desde USB Live.
- 🧙‍♂️ **Asistente Web de Primer Arranque (4 pasos)**: configura idioma, zona horaria, nombre `.local`, Wi-Fi y Deezer en 30 segundos desde el celular o PC.
- 📦 **Imagen maestra diminuta (`544 MB` comprimida)**: se graba directo en USB sin descomprimir y se autoexpande al 100% del SSD/NVMe/eMMC destino.
- 🌐 **Multiidioma (`Español` / `English`)** sincronizado con **Lyrion Music Server**, panel de control, menú lateral y **Asistente Inicial de 7 pasos estilo Volumio**.
- 📱 **PWA instalable en Android y escritorio** con iconos PNG (`192×192` / `512×512`) y Service Worker pass-through (`/sw.js`).

---

## 🖼️ Galería de la interfaz

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/home-desktop.png" alt="Inicio AUREA en escritorio" width="100%"/>
      <br/><b>🏠 Inicio AUREA (Escritorio)</b><br/>
      <sub>Tema obsidiana y oro champán, <i>Últimos Álbumes Agregados</i>, cola persistente e indicador Bit-Perfect en vivo.</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/setup-wizard.png" alt="Asistente Web de Configuración Inicial" width="100%"/>
      <br/><b>🧙‍♂️ Asistente Inicial (4 pasos)</b><br/>
      <sub>Se abre automáticamente en el primer encendido para elegir idioma, zona horaria, nombre <code>.local</code>, Wi-Fi y Deezer.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/system-cleanup.png" alt="Limpieza y Mantenimiento del Sistema" width="100%"/>
      <br/><b>🧹 Limpieza y Mantenimiento + SSD TRIM</b><br/>
      <sub>Limpia caché APT, registros antiguos, temporales y ejecuta <code>fstrim</code> sin interrumpir el audio Bit-Perfect.</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/home-mobile.png" alt="Interfaz móvil de AUREA" width="240"/>
      <br/><b>📱 Diseño Responsivo Móvil</b><br/>
      <sub>Cuadrícula de 2 columnas, lupa circular única en barra superior y menú táctil de respuesta instantánea.</sub>
    </td>
  </tr>
</table>

---

## 🎛️ Ruta de audio Bit-Perfect (verificada bit a bit)

```mermaid
flowchart LR
    A["🎵 FLAC Local / Deezer LOSSLESS<br/>16-bit / 44.1 kHz"] --> B["⚡ Squeezelite RAM Play<br/>VmLck 128 MB · sin -V / sin -u"]
    B --> C["🔁 ALSA Loopback (hw)<br/>S32_LE · 44100/1 · sin dmix"]
    C --> D["🎚️ CamillaDSP v4.1.3<br/>0.0 dB · Reloj DAC Sync · 0 clips"]
    D --> E["🔊 DAC USB ASYNC<br/>Mixer HW 100% · Reloj maestro"]
```

### 🔬 Prueba matemática SHA-256 en `CamillaDSP v4.1.3`
| Escenario probado (1 s estéreo = 88,200 muestras `S32_LE`) | Volumen | Hash SHA-256 entrada = salida | Muestras alteradas | Resultado |
|---|---:|---:|---:|---|
| `stereo_default_44k.yml` (16-bit empaquetado en `S32_LE`) | **`0.0 dB`** | **`True` (idéntico)** | **`0 / 88,200`** | ✅ **Bit-Perfect** |
| `stereo_default_44k.yml` (24-bit empaquetado en `S32_LE`) | **`0.0 dB`** | **`True` (idéntico)** | **`0 / 88,200`** | ✅ **Bit-Perfect** |
| `okto_8ch_44k.yml` (solo Mixer `0.0 dB`, sin FIR) | **`0.0 dB`** | **`True` (idéntico)** | **`0 / 88,200`** | ✅ **Bit-Perfect** |
| `stereo_default_44k.yml` (moviendo la barra en CamillaGUI) | `-6.0 dB` | `False` | `88,198 / 88,200` | ⚠️ Atenuado digital |

> **🛡️ Blindaje automático:** Mientras esté activo un perfil puro sin filtros, AUREA bloquea **LMS (`digitalVolumeControl=0`, `replayGainMode=0`)**, **CamillaDSP (`0.0 dB`, `mute=false`)** y el **mixer hardware del DAC (`100% / 0.00 dB`)**. Cuando activas un perfil con filtros DSP/FIR (ej. `eq_sala_44k.yml` o `okto_8ch_44k.yml`), te permite ajustar headroom libremente para evitar clipping.

---

## ⚡ Jerarquía en Tiempo Real (`PREEMPT_RT`)

Configurada automáticamente por `scripts/hifi-tuning.sh` y unidades `systemd`:

| Prioridad RT | Proceso / Hilo | Función |
|---|---|---|
| **`SCHED_FIFO 75`** | `irq/*-xhci_hcd` | Interrupciones del controlador USB del DAC (máxima prioridad) |
| **`SCHED_FIFO 60`** | `camilladsp` | Motor de convolución FIR 64-bit y paso Bit-Exact |
| **`SCHED_FIFO 50`** | `squeezelite` | Hilo de salida de audio desde RAM Play |

Optimizaciones adicionales incluidas:
- 🎯 **Aislamiento adaptativo de núcleos e IRQs (`hifi-tuning.sh` + `kernel.timer_migration=0`)**: separa físicamente las interrupciones del DAC USB (`xhci_hcd`), `camilladsp` y `squeezelite` en núcleos dedicados de audio, aislando red (LAN/Wi-Fi), SATA, LMS, Nginx y Samba en los núcleos del sistema.
- ❄️ **Escalado térmico adaptativo sin jitter**: `schedutil` / `intel_pstate` (`balance_power`) para mínimo calor y consumo en reposo (< `1 W` en Intel N100), manteniendo los puertos USB siempre despiertos (`autosuspend=-1`, `power/control=on`).
- 🧠 **Servicios 100% bajo demanda**: `CamillaGUI` activado por socket (`systemd-socket-proxyd`, **`0 MB` de RAM** cuando el editor está cerrado y apagado automático tras 10 min de inactividad), `aurea-splash` con liberación inmediata de RAM tras pintar `tty1`, `udisks2` eliminado y sondeo cero del panel oculto (`0%` CPU mientras Ajustes está cerrado).
- 🚫 **Sin interrupciones innecesarias**: módulos `bluetooth`/`btusb`, `kvm`, `pcspkr` y `pnd2_edac` en lista negra.
- 💾 **Cero escrituras continuas al SSD**: `journald` 100% en RAM (`Storage=volatile`, `16 MB` máx.), log de CamillaDSP en `/run/camilladsp/camilladsp.log` (`-l warn` + `-w` sin bucles de reinicio con DAC apagado), `noatime` en discos y `access_log off` en Nginx.
- 🌐 **Kernel `sysctl`**: `vm.swappiness=1`, `vm.vfs_cache_pressure=50`, `kernel.sched_rt_runtime_us=980000`, `kernel.timer_migration=0`, buffers TCP de 16 MB y `tcp_fastopen=3`.

---

## 💻 Compatibilidad universal y PCs de bajos recursos

| Componente | Soporte incluido |
|---|---|
| **Procesadores** | `x86_64` Intel y AMD (incluye `intel-microcode` + `amd64-microcode`) |
| **Arranque** | Híbrido **UEFI** (`BOOTX64.EFI` + entrada `aurea`) y **Legacy BIOS / CSM** (`i386-pc`) |
| **Almacenamiento** | NVMe (incl. Intel VMD), SATA SSD/HDD, eMMC (`mmcblk*`), USB/UAS y VirtIO (`>= 6 GB`) |
| **Red y Wi-Fi** | Intel (`iwlwifi`), Realtek (`rtw88`/`rtw89` con `disable_aspm=y`), Atheros, MediaTek y Ethernet |
| **Audio** | Cualquier DAC USB estéreo o multicanal (incluido **Okto Research dac8 PRO 8ch**) |
| **Estabilidad Intel RT** | `options i915 modeset=0` + splash ANSI en `tty1` (cero bloqueos en Mini PCs headless) |

### Perfil adaptativo automático (`scripts/aurea-hw-profile.sh`)
| RAM del equipo | Perfil | Buffer RAM Play | ZRAM LZ4 automático |
|---|---|---|---|
| **≥ 6 GB** (Beelink N100, etc.) | `reference` | **`128 MB`** (`65536:65536`) | Desactivado (0% overhead) |
| **3 – 5 GB** | `balanced` | **`64 MB`** (`32768:32768`) | `512 MB` comprimido |
| **1 – 2 GB** (PCs antiguos) | `low_ram` | **`32 MB`** (`16384:16384`) | `384–512 MB` comprimido |

> 📊 **Consumo real medido en arranque instalado (`AUREA v1.3`):** `2.1 GB` en disco, `~808 MiB` de RAM usados (con `128 MB` RAM Play bloqueados), `12.5 s` de arranque en espacio de usuario y `0` servicios fallidos.

---

## 🚀 Instalación rápida en 3 pasos

1. **Descarga la imagen** desde [Releases → `v1.6.1`](https://github.com/cejas999/aurea/releases/tag/v1.6.1):
   - `AUREA-v1.6.1-x86_64.img.xz` (**545 MB** comprimida · `2.77 GiB` sin comprimir)
   - SHA-256: `9775f2a98fe987c3584aba13891409f55ca51cfd51ef8118340e1d20419d11e8`
2. **Grábala en una memoria USB (≥ 8 GB)** directamente *(sin descomprimir)* con **BalenaEtcher** o **Rufus**.
3. **Arranca el PC destino desde la USB**:
   - Verás desde el segundo 0 la pantalla silenciosa **`AUREA OS`** con barra de progreso y porcentaje en vivo (`5% → 100%`) sin textos de kernel ni `fsck`, seguida del resumen limpio (`Acceso Web`, `Dirección IP` y `DAC Detectado`).
   - Entra desde tu celular o PC a `http://streamer.local` (o vía Wi-Fi de respaldo `Streamer-Setup`) → **`☰ AUREA` → `Sistema` → `Instalar AUREA en Disco Interno`**, elige el SSD/NVMe/eMMC, sigue el progreso real en la **ventana flotante**, pulsa **Apagar Mini PC**, retira la USB y enciende (en disco instalado arranca silenciosamente directo al `login:` estándar).

---

## 🧙‍♂️ Asistente Web de Configuración Inicial (7 pasos · estilo Volumio)

En el primer arranque de cualquier instalación nueva, AUREA abre automáticamente **`/signal/setup`** (también puedes reabrirlo desde **Sistema → Abrir Asistente**):

1. 🌍 **Idioma y zona horaria**: cambia instantáneamente entre **Español** / **English** (sincronizado con LMS).
2. 🏷️ **Nombre del dispositivo**: actualiza `http://<nombre>.local` (mDNS) y `\\<nombre>\musica` (Samba).
3. 🎧 **Salida de audio (DAC)**: detecta tu DAC USB y confirma el modo **Bit-Perfect 16/44.1**.
4. 📶 **Red y Wi-Fi**: verifica Ethernet o te permite escanear y conectar tu Wi-Fi.
5. 💾 **Biblioteca de música**: detecta discos USB/SSD externos para montarlos en 1 clic.
6. 🎵 **Deezer Hi-Fi (opcional)**: vincula tu token ARL en calidad `LOSSLESS` 16/44.1.
7. ✅ **Listo**: resumen de accesos (URL, Samba, idioma, estado Bit-Perfect) y botón **Abrir AUREA**.

---

## 🧹 Limpieza del Sistema y mantenimiento SSD

Disponible en **`☰ AUREA` → `Sistema` → `Limpieza y Mantenimiento del Sistema`** (0% consumo cuando está cerrado):

- 📦 **Caché APT** (`/var/cache/apt/archives` + índices `pkgcache.bin`).
- 🗂️ **Registros antiguos** (`journalctl --rotate --vacuum-size=8M`, logs rotados y `/var/log/installer`).
- 🗑️ **Temporales antiguos (> 24 h)** en `/tmp` y `/var/tmp`.
- ⚡ **SSD / NVMe TRIM (`fstrim`)** bajo demanda.
- 🖼️ *(Opcional)* Caché temporal reconstruible de plantillas LMS (sin tocar biblioteca, carátulas ni Deezer).
- 🧠 *(Opcional)* Liberar caché de archivos en RAM respetando intactos los MB bloqueados de **RAM Play**.

---

## 🌐 Accesos de red y credenciales por defecto

| Servicio | Acceso | Notas |
|---|---|---|
| **Interfaz AUREA** | `http://streamer.local` | O `http://<nombre-que-elijas>.local` |
| **Panel de control / Ruta de señal** | `http://streamer.local/signal` | También integrado en el menú `☰ AUREA` |
| **Estudio CamillaGUI (DSP)** | `http://streamer.local/gui/index.html` | Se abre desde `Editor DSP` |
| **Panel Avanzado LMS (oscuro)** | `/DarkLogic/settings/index.html` | Accesible desde el menú lateral |
| **Carpeta de música (Samba)** | `\\streamer\musica` | Acceso directo lectura/escritura desde Windows / Mac |
| **Hotspot Wi-Fi de emergencia** | Red: `Streamer-Setup` · Clave: `12345678` | Se activa solo tras 25 s si no hay red (`http://10.42.0.1`) |
| **SSH** | Usuario: `audiohifi` · Clave: `audio` | Se recomienda cambiar la contraseña si expones el equipo |

---

## 📁 Estructura del repositorio

```text
aurea/
├── backend/
│   ├── app.py                   # API aiohttp (:5055) + guardián Bit-Perfect 24/7
│   ├── index.html               # Panel AUREA Reference Audio (5 pestañas)
│   ├── setup.html               # Asistente guiado estilo Volumio (7 pasos, ES/EN)
│   ├── manifest.json            # Manifiesto PWA oficial (iconos any + maskable)
│   ├── sw.js                    # Service Worker pass-through (sin caché obsoleto)
│   ├── i18n/                    # Paquetes multiidioma (es.json, en.json)
│   └── aurea-icon*.{svg,png}    # Iconos vectoriales y PNG PWA (192 / 512)
├── ui/
│   ├── custom.js                # Shell AUREA v1.2 sobre Material Skin
│   └── aurea.css                # Tema obsidiana rápido (60 fps) con acentos dinámicos
├── scripts/
│   ├── aurea-splash.py          # Pantalla de carga silenciosa + instalador tty1
│   ├── aurea-setup.sh           # Helper root del Asistente Inicial
│   ├── aurea-hw-profile.sh      # Perfil adaptativo RAM Play + ZRAM LZ4
│   ├── aurea-install-disk.sh    # Instalador híbrido UEFI + BIOS (anti-colisión udev)
│   ├── aurea-build-image.sh     # Constructor de imagen maestra .img.xz limpia
│   ├── aurea-firstboot.sh       # Autoexpansión GPT/ext4 y claves SSH únicas
│   ├── aurea-bitperfect-guard.py# Bloqueo Bit-Perfect al arranque
│   ├── camilladsp-auto-dac.sh   # Auto-DAC USB + memoria de perfil + mixer 100%
│   ├── hifi-tuning.sh           # Gobernador performance + jerarquía RT IRQ
│   ├── hifi-cleanup.sh          # Limpieza segura + SSD TRIM
│   ├── hifi-disks.sh            # Automontaje Plug & Play (flock + noatime)
│   ├── hifi-wifi.sh             # Gestor Wi-Fi / Ethernet con compatibilidad Realtek
│   ├── hifi-updates.sh          # Comprobador/actualizador APT, LMS y CamillaDSP
│   └── auto-hotspot.sh          # Punto de acceso de respaldo Streamer-Setup
├── systemd/                     # Servicios, timers, camillagui-proxy.socket y wait-online
├── config/                      # ALSA, Nginx, Samba, sysctl, journald volátil, modprobe, udev, CamillaDSP
└── docs/
    ├── MANUAL_ES.md             # Manual completo de usuario (Español)
    ├── MANUAL_EN.md             # Complete user manual (English)
    └── images/                  # Banner SVG y capturas verificadas
```

---

## 📜 Historial de versiones

| Versión | Destacado |
|---|---|
| **`v1.6.1`** ⭐ | **Arranque silencioso desde el segundo 0 + Ventanas flotantes + Ruta de Señal siempre verde**: eliminación de `mdadm`, `GRUB_TIMEOUT=0` + `GRUB_RECORDFAIL_TIMEOUT=0` + `console=tty3`, splash temprano en `initramfs` (`5% → 100%` con pasos restantes) en USB Live, pantalla Live limpia (solo URL, IP y DAC), `login:` directo en discos instalados, ventanas flotantes con progreso real (`rsync` / OTA / APT / LMS) para el instalador y las actualizaciones, y comprobaciones verde esmeralda (`BIT-PERFECT · 100% PURO`) independientes del tema. |
| **`v1.6.0`** | **Multiidioma (`Español` / `English`) + Asistente Inicial estilo Volumio + Imagen Maestra actualizada**: nuevo asistente guiado de **7 pasos** (`Idioma · Nombre · Salida · Red · Música · Deezer · Listo`) con barra superior de navegación y pie fijo (`Paso X de 7 · Omitir · Anterior · Siguiente`), cambio de idioma instantáneo sincronizado con **Lyrion Music Server**, botón para reabrir el asistente desde **Sistema** y nueva imagen maestra con **todas** las optimizaciones `v1.5.1`–`v1.6.0`. |
| **`v1.5.2`** | **PWA instalable en Android / escritorio**: manifiesto oficial AUREA con iconos `any` y `maskable` separados (`192×192` y `512×512`), `id: "/"`, Service Worker minimalista (`/sw.js` sin caché obsoleto) e integración OTA automática en `hifi-updates.sh`. |
| **`v1.5.1`** | **Ultra-Liviano & Aislamiento Hi-Fi RT (sin tocar plugins LMS)**: **0% sondeo del panel oculto** + sesión HTTP persistente y caché en `hifi-signal`, **CamillaGUI bajo demanda por socket (`0 MB` RAM en reposo)**, liberación de RAM de `aurea-splash` y eliminación de `udisks2` (`~100 MB` menos de RAM), **aislamiento adaptativo de núcleos e IRQs USB DAC vs Red/SATA** (`timer_migration=0`), **cero escrituras continuas al SSD** (`journald` volátil en RAM + log DSP en `/run`) y espera limpia `camilladsp -w` cuando el DAC externo está apagado. |
| **`v1.5.0`** | **Inspirado en Volumio (sin tocar CamillaDSP)**: **Watchdog de reproducción y ALSA**, **reparación (`fsck`) y etiquetado de discos** desde la web, **`sgdisk -e` + `fsck.fat`** al primer arranque, imagen más liviana (`01_nodoc`), **auto-desmuteo HDA Intel/Realtek**, botón **Rollback OTA**, botón **`▶` directo** y etiquetas de origen en álbumes recientes, pantalla **«Reconectando con AUREA...»**, **favicon dinámico Play/Pause** e **iconos PWA PNG (`192×192` y `512×512`)**. |
| **`v1.4.4`** | **Imagen maestra completa (`583 MB`)**: actualizador OTA en 1 clic (con recarga sin caché móvil y resumen de novedades), navegación móvil rediseñada con scroll táctil fluido (`touch-action: pan-y`), `Mi Música` en 2 filas sin recortes, 5 pestañas fijas en Ajustes y corrección de LMS 9.1.1 (`--quiet --nosb1slimp3sync`) + sincronía automática de bibliotecas virtuales. |
| **`v1.3.1`** | **Descubrimiento Inteligente estilo Roon Radio** (*Don't Stop The Music* + Deezer Smart Radio / Flow / Biblioteca Local en 1 clic), LMS 9.1.1 optimizado y `dbhighmem` adaptativo automático según la RAM. |
| **`v1.3`** | Pantalla de carga silenciosa `AUREA OS` en `tty1` + barra de progreso e instalador `ENTER`, Asistente Web de 4 pasos, GRUB silencioso y `NetworkManager-wait-online` sin `[FAILED]` offline. |
| **`v1.2.1`** | Perfil adaptativo low-RAM/ZRAM (`2–64 GB`), parche anti-corrupción ARL de Deezer (`LOSSLESS` 16/44.1), sincronía de reloj sin remuestreo, blindaje `0.0 dB` y Limpieza + SSD TRIM. |
| **`v1.2`** | Arranque híbrido UEFI + Legacy BIOS, `amd64-microcode`, instalador anti-colisión `udev`, nueva interfaz AUREA v1.2 (escritorio, tablet y móvil) y optimizaciones profundas de Debian. |

---

## 🔒 Seguridad y privacidad

- 🧹 Este repositorio contiene **únicamente código fuente, scripts y plantillas limpias**.
- 🚫 Nunca incluye tokens ARL de Deezer, contraseñas Wi-Fi, bases de datos locales ni llaves SSH (bloqueados por `.gitignore` y eliminados automáticamente por `aurea-build-image.sh`).

<p align="center">
  <sub>Hecho con dedicación para escuchar música <b>exactamente como fue grabada</b> · <b>AUREA OS</b></sub>
</p>
