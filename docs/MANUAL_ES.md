# 📘 Manual Completo de Usuario — AUREA OS v1.6.0

<p align="center">
  <b>Guía oficial paso a paso de todas las funciones de AUREA OS</b><br/>
  <a href="MANUAL_EN.md">🇺🇸 Read in English</a> · <a href="../README.md">🏠 Volver al README</a>
</p>

---

## 📑 Índice
1. [Introducción y arquitectura Bit-Perfect](#-1-introducción-y-arquitectura-bit-perfect)
2. [Requisitos y compatibilidad](#-2-requisitos-y-compatibilidad)
3. [Instalación desde cero (USB Live → Disco interno)](#-3-instalación-desde-cero-usb-live--disco-interno)
4. [Primer encendido y Asistente Guiado (7 pasos)](#-4-primer-encendido-y-asistente-guiado-7-pasos)
5. [Navegación principal (PC, tablet y celular)](#-5-navegación-principal-pc-tablet-y-celular)
6. [Panel de Control AUREA (`/signal`) — Guía de cada sección](#-6-panel-de-control-aurea-signal--guía-de-cada-sección)
   - [6.1 Fuentes y Discos](#61-fuentes-y-discos)
   - [6.2 Reproducción y DSP](#62-reproducción-y-dsp)
   - [6.3 Apariencia e Idioma](#63-apariencia-e-idioma)
   - [6.4 Red y Wi-Fi](#64-red-y-wi-fi)
   - [6.5 Sistema (Mantenimiento, OTA, Respaldo e Instalador)](#65-sistema-mantenimiento-ota-respaldo-e-instalador)
   - [6.6 Ruta de Señal (Auditoría Bit-Perfect en vivo)](#66-ruta-de-señal-auditoría-bit-perfect-en-vivo)
7. [CamillaDSP y CamillaGUI bajo demanda](#-7-camilladsp-y-camillagui-bajo-demanda)
8. [Copia de música por red (Samba) y acceso SSH](#-8-copia-de-música-por-red-samba-y-acceso-ssh)
9. [Instalar AUREA como App (PWA) y HTTPS local](#-9-instalar-aurea-como-app-pwa-y-https-local)
10. [Solución rápida de problemas (FAQ)](#-10-solución-rápida-de-problemas-faq)

---

## 🎯 1. Introducción y arquitectura Bit-Perfect

**AUREA OS** es un sistema operativo Hi-Fi construido sobre **Debian 12 (Bookworm) con kernel `PREEMPT_RT` (`6.12`)**, diseñado para entregar **audio 100% Bit-Perfect a 16-bit / 44.1 kHz** con la mínima carga de CPU, mínimo calor y cero escrituras innecesarias en el disco SSD.

### Ruta de señal
```text
FLAC Local / Deezer Hi-Fi (LOSSLESS 16/44.1)
   ↓
Squeezelite (RAM Play: 32 / 64 / 128 MB fijados en RAM, sin control de volumen digital)
   ↓
ALSA Loopback (hw:Loopback,1,0 · S32_LE · 44100 Hz · sin dmix)
   ↓
CamillaDSP v4.1.3 (0.0 dB bloqueado en perfiles puros · sincronía de reloj USB ASYNC · 0 clips)
   ↓
DAC USB (mixer hardware fijado al 100% / 0.00 dB)
```

### Optimizaciones internas automáticas
- **Aislamiento de núcleos e IRQs:** separa las interrupciones del DAC USB (`xhci_hcd`), `camilladsp` y `squeezelite` en núcleos dedicados de audio, dejando red (LAN/Wi-Fi), SATA, LMS, Nginx y Samba en los núcleos del sistema (`kernel.timer_migration = 0`).
- **Jerarquía en Tiempo Real (`PREEMPT_RT`):** `IRQ USB (FIFO 75)` > `CamillaDSP (FIFO 60)` > `Squeezelite (FIFO 50)`.
- **Escalado térmico adaptativo:** `schedutil` / `intel_pstate` (`balance_power`) para mínimo consumo y temperatura, manteniendo los puertos USB siempre encendidos (`autosuspend = -1`).
- **Servicios bajo demanda:** `CamillaGUI` consume **`0 MB` de RAM** cuando está cerrado y se apaga solo tras 10 min sin uso. El panel de Ajustes pausa su sondeo (`0%` CPU) mientras no está abierto.
- **Cero escrituras continuas al SSD:** `journald` en RAM volátil (`Storage=volatile`, máx. `16 MB`) y log de CamillaDSP en `/run/camilladsp/camilladsp.log`.

---

## 💻 2. Requisitos y compatibilidad

- **Arquitectura:** cualquier PC o Mini PC `x86_64` (Intel o AMD, con microcódigo Intel + AMD incluido).
- **RAM:** de **2 GB a 64 GB**. El perfil adaptativo (`aurea-hw-profile.sh`) ajusta automáticamente **RAM Play** y **ZRAM LZ4**:
  - `≥ 6 GB` → `128 MB` RAM Play, sin ZRAM.
  - `3 – 5 GB` → `64 MB` RAM Play + ZRAM LZ4 `512 MB`.
  - `1 – 2 GB` → `32 MB` RAM Play + ZRAM LZ4 `384–512 MB`.
- **Arranque:** híbrido **UEFI** y **Legacy BIOS / CSM**.
- **Almacenamiento destino:** NVMe (incl. Intel VMD), SATA SSD/HDD, eMMC o USB (≥ 8 GB).
- **Red:** Ethernet (recomendado) y Wi-Fi universal (Intel, Realtek `rtw88`/`rtw89`, Atheros, MediaTek).
- **Audio:** cualquier DAC USB estéreo o multicanal (incluyendo **Okto Research dac8 PRO 8ch**).

---

## 🚀 3. Instalación desde cero (USB Live → Disco interno)

1. **Descarga** la imagen maestra `AUREA-v1.6.0-x86_64.img.xz` (`544 MB`) desde [GitHub Releases](https://github.com/cejas999/aurea/releases/tag/v1.6.0).
2. **Grábala en una memoria USB (≥ 8 GB)** directamente *(sin descomprimir)* con **BalenaEtcher** o **Rufus**.
3. **Arranca el PC desde la USB**:
   - Verás la pantalla de carga silenciosa **`AUREA OS`** con barra de progreso en vivo.
   - El sistema inicia en **modo USB Live** sin borrar ningún disco interno automáticamente.
4. **Elige cómo instalar en el disco interno:**
   - **Opción A — Con monitor y teclado:** cuando aparezca **`SISTEMA LISTO`**, pulsa **`ENTER`**, elige tu SSD/NVMe/eMMC con las flechas, confirma, espera ~1 minuto a que termine, retira la USB al apagarse el equipo y enciéndelo de nuevo.
   - **Opción B — Sin monitor (headless):** entra desde tu navegador a `http://streamer.local` (o a la IP de tu router, o al Wi-Fi de emergencia `Streamer-Setup` → `http://10.42.0.1`), abre **`☰ AUREA` → `Sistema` → `Instalar AUREA en Disco Interno`**, elige el disco, confirma, espera ~1 minuto, pulsa **Apagar** y retira la USB.

> Al primer arranque desde el disco interno, AUREA **autoexpande** la partición raíz al 100% del disco (`sgdisk -e` + `resize2fs`) y genera claves SSH y `machine-id` únicos.

---

## 🧙‍♂️ 4. Primer encendido y Asistente Guiado (7 pasos)

En el primer arranque se abre automáticamente el asistente estilo Volumio en **`/signal/setup`** (también puedes volver a abrirlo cuando quieras desde **Sistema → Asistente de Configuración Inicial → Abrir Asistente**):

| Paso | Nombre | Función |
|---|---|---|
| **1** | **Idioma** | Elige **Español** o **English** (todo el asistente cambia al instante sin recargar) y tu **zona horaria**. El idioma se sincroniza con AUREA y Lyrion Music Server. |
| **2** | **Nombre** | Define el nombre en red del equipo (ej. `streamer` → `http://streamer.local` y `\\streamer\musica`). |
| **3** | **Salida** | Muestra el **DAC USB** detectado y confirma la ruta **Bit-Perfect 16-bit / 44.1 kHz**. |
| **4** | **Red** | Comprueba Ethernet o permite escanear y conectar tu red Wi-Fi. |
| **5** | **Música** | Lista discos USB o SSD externos detectados para montarlos en tu biblioteca en 1 clic. |
| **6** | **Deezer** | *(Opcional)* Pega tu token **ARL** para habilitar **Deezer Hi-Fi (`LOSSLESS` 16/44.1)**. |
| **7** | **Listo** | Muestra el resumen (URL, carpeta Samba, idioma y estado Bit-Perfect) y abre AUREA. |

La barra inferior muestra **`Paso X de 7`** junto con los botones **`Omitir`**, **`Anterior`** y **`Siguiente` / `Finalizar`**.

---

## 📱 5. Navegación principal (PC, tablet y celular)

- **Inicio:** muestra **`Últimos Álbumes Agregados`** con botón **`▶` de reproducción directa** sobre cada carátula y etiqueta de origen (`Local` / `Deezer`).
- **Mi Música:** acceso directo a toda tu colección con botones rápidos para alternar bibliotecas virtuales (`Todas` / `Música` / `Variada`), botón **Buscar** (lupa) y selector de **vista** (lista/cuadrícula).
- **Menú lateral `☰ AUREA`:**
  - `Mi Música` — Navegación por biblioteca.
  - `Deezer` — Acceso directo al menú de Deezer.
  - `Aplicaciones` — Plugins y servicios adicionales (Radio Paradise, etc.).
  - `Fuentes y Discos` / `Reproducción y DSP` / `Editor DSP` (abre CamillaGUI en pestaña nueva) / `Apariencia` / `Red y Wi-Fi` / `Sistema` / `Panel Avanzado LMS` (modo oscuro).
- **En celulares:** barra inferior fija de 4 botones para uso con una sola mano (se oculta automáticamente en *Reproduciendo ahora* y *Ajustes*).
- **Favicon dinámico:** la pestaña del navegador cambia de icono según esté en **Play**, **Pause** o en espera.
- **Reconexión automática:** si el Mini PC se reinicia, aparece la pantalla **`Reconectando con AUREA...`** y recarga sola al volver.

---

## 🎛️ 6. Panel de Control AUREA (`/signal`) — Guía de cada sección

### 6.1 Fuentes y Discos
- **Estadísticas de la biblioteca:** artistas, álbumes, pistas y duración total.
- **Bibliotecas virtuales:** cambia la biblioteca activa (`Todas`, `Música`, `Variada`, etc.) o dispara un reescaneo.
- **Deezer Hi-Fi (`LOSSLESS` 16/44.1):** pega tu token ARL para vincular la cuenta, ver estado o desvincular. Incluye blindaje anti-borrado si el equipo arranca sin internet.
- **Gestión de discos Plug & Play:**
  - **Montar / Desmontar** discos externos (`ext4`, `ntfs`, `exfat`, `fat32`, `btrfs`, `xfs`) con `noatime`.
  - **Formatear disco vacío** (solo permite discos sin particiones por seguridad; nunca toca el disco del SO).
  - **Comprobar / Reparar (`fsck`)** particiones directamente desde la web.
  - **Cambiar etiqueta** de un disco de música.
  - Rutas **Samba** listas para copiar y pegar en Windows o macOS.

### 6.2 Reproducción y DSP
- **Descubrimiento Inteligente (estilo Roon Radio):** elige qué ocurre automáticamente cuando termina un álbum o lista:
  - `Desactivado`
  - `Deezer Smart Radio (Estilo Roon Radio)` — FLAC 16/44.1 con respaldo local si cae internet.
  - `Deezer Flow` — Mezcla personalizada infinita.
  - `Biblioteca Local · Mismo género` — 100% sin internet.
  - `Biblioteca Local · Mezcla inteligente` — Toda tu colección local.
  *(Nota: este ajuste se guarda por dispositivo/jugador).*
- **Salida de Audio (DAC):** detecta DACs USB conectados, memoriza tu perfil preferido por modelo y fija el mixer hardware al **100% / 0.00 dB**.
- **Perfiles CamillaDSP:** cambia entre estéreo puro (`stereo_default_44k.yml`) o multicanal (`okto_8ch_44k.yml`, etc.), y botón para abrir **Estudio CamillaGUI**.

### 6.3 Apariencia e Idioma
- **Idioma del Sistema (`Español` / `English`):** se sincroniza en el panel AUREA, el menú lateral, el asistente inicial y **Lyrion Music Server**.
- **Color de acento:**
  - **Oro Champán AUREA** (referencia High-End).
  - **Esmeralda Manifest** (inspirado en Volumio Manifest).
  - **Platino & Cian** (estudio digital).
- **Atmósfera de carátula:** `Intenso`, `Sutil` o `OLED`.
- **Insignia Bit-Perfect:** mostrar u ocultar el indicador superior.

### 6.4 Red y Wi-Fi
- Estado actual de **Ethernet** y **Wi-Fi** (IP, SSID, señal).
- **Escaneo, conexión y olvido** de redes Wi-Fi.
- **Hotspot de respaldo automático:** si el equipo arranca sin Ethernet ni Wi-Fi conocido, tras ~25 segundos crea la red:
  - **Red:** `Streamer-Setup`
  - **Clave:** `12345678`
  - **Web:** `http://10.42.0.1/signal#network`

### 6.5 Sistema (Mantenimiento, OTA, Respaldo e Instalador)
- **Métricas en vivo (bajo demanda):** kernel, uptime, temperatura CPU, RAM, CPU %, frecuencia y espacio en discos. *(Solo se leen mientras la pestaña está abierta).*
- **Asistente de Configuración Inicial:** botón **`Abrir Asistente`** para volver a lanzar el wizard de 7 pasos.
- **Respaldo Maestro (`.tar.gz`):** descarga tus perfiles FIR/CamillaDSP, memoria de DACs, Deezer, bibliotecas y apariencia.
- **Actualizaciones del Sistema (OTA):** comprueba y actualiza **AUREA OS** en 1 clic desde GitHub (preservando Wi-Fi, Deezer, música y filtros), además de **Debian APT**, **Lyrion Music Server** y **CamillaDSP**. Incluye botón **Rollback** para volver a la versión OTA anterior si lo necesitas.
- **Limpieza y Mantenimiento + SSD TRIM:** limpia caché APT, registros antiguos, temporales (> 24 h), plantillas LMS reconstruibles y ejecuta **`fstrim`** en el SSD/NVMe sin interrumpir el audio.
- **Instalar en Disco Interno** *(solo cuando arrancas desde USB Live)*.
- **Control de energía:** reiniciar o apagar el Mini PC de forma segura.

### 6.6 Ruta de Señal (Auditoría Bit-Perfect en vivo)
Verifica automáticamente los 5 puntos clave:
1. `volume_fixed_100` — Volumen digital de LMS bloqueado (`digitalVolumeControl = 0`).
2. `replay_gain_off` — ReplayGain desactivado.
3. `camilla_unity_0db` — CamillaDSP en ganancia unitaria **`0.0 dB`** sin mute.
4. `zero_clips` — **`0`** muestras recortadas (*clips*).
5. `rate_44100_locked` — Frecuencia fijada en **`44.1 kHz`**.

Veredictos: **`BIT_PERFECT`** (puro 100%), **`ENHANCED`** (DSP/FIR activo en 64-bit), **`STANDBY`** (en espera) o **`WARNING`** (revisar ruta).

---

## 🎚️ 7. CamillaDSP y CamillaGUI bajo demanda

- En **perfiles puros** (sin filtros activos), AUREA mantiene **`0.0 dB`**, **hash SHA-256 idéntico** (`0 / 88,200` muestras alteradas) y volumen bloqueado.
- Cuando **apagas o desconectas** un DAC USB externo, CamillaDSP queda en espera limpia (`-w`, **`0%` CPU**, sin bucles de reinicio).
- **CamillaGUI** funciona por **activación bajo demanda por socket**:
  - Cerrado: **`0 MB` de RAM**.
  - Al pulsar **Editor DSP**: se abre en `< 1 s`.
  - Tras **10 minutos** sin uso: se apaga automáticamente y devuelve la RAM al sistema.

---

## 📂 8. Copia de música por red (Samba) y acceso SSH

| Servicio | Dirección / Usuario | Notas |
|---|---|---|
| **Interfaz Web AUREA** | `http://streamer.local` | O `http://<nombre>.local` / IP local |
| **Panel de Control** | `http://streamer.local/signal` | También dentro de `☰ AUREA` |
| **Carpeta de Música (Samba)** | `\\streamer\musica` | Copia tus carpetas FLAC directo desde PC/Mac |
| **Estudio CamillaGUI** | `http://streamer.local/gui/index.html` | Se activa bajo demanda al abrirlo |
| **Panel Avanzado LMS** | `/DarkLogic/settings/index.html` | Modo oscuro |
| **SSH** | Usuario: `audiohifi` · Clave: `audio` | Se recomienda cambiar la contraseña |

---

## 📲 9. Instalar AUREA como App (PWA) y HTTPS local

- La imagen `v1.6.0` ya incluye de fábrica el manifiesto oficial AUREA (`manifest.json`), iconos PNG (`192×192` y `512×512` `any` + `maskable`) y Service Worker pass-through (`/sw.js`).
- En **Android / Chrome**: abre AUREA, toca **`⋮` → Agregar a la pantalla principal → Instalar / Crear acceso directo**.
- **HTTPS local (opcional):** se puede generar una CA local propia (`aurea-ca.crt`) por equipo para obtener candado válido sin internet ni abrir puertos en el router. *(Los certificados nunca se incluyen en la imagen ni en GitHub por seguridad).*

---

## 🛠️ 10. Solución rápida de problemas (FAQ)

- **No aparece audio / `STANDBY`:** verifica que el DAC USB esté encendido y seleccionado en **Reproducción y DSP**. En equipos sin DAC USB conectado, CamillaDSP espera en silencio (`-w`).
- **No encuentro el Mini PC en la red:** espera ~25 s sin cable Ethernet y conéctate al Wi-Fi **`Streamer-Setup`** (clave `12345678`), luego abre `http://10.42.0.1/signal#network`.
- **«Seguir reproduciendo» (Descubrimiento Inteligente) no funciona en un segundo Mini PC:** recuerda activarlo en **Reproducción y DSP → Descubrimiento Inteligente**, ya que es un ajuste por jugador.
- **Quiero volver atrás tras una actualización OTA:** ve a **Sistema → Actualizaciones** y pulsa **Rollback**.
- **Quiero empezar de cero la configuración sin reinstalar:** ve a **Sistema → Asistente de Configuración Inicial → Abrir Asistente**.
