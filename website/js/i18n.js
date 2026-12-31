/* ==========================================================================
   AUREA Hi-Fi (aureahifi.com) — Diccionario bilingüe ES / EN
   Autodetección del navegador + cambio instantáneo manual.
   ========================================================================== */
window.AUREA_I18N = {
  es: {
    meta: {
      title: "AUREA OS — Sistema Operativo de Audio Hi-Fi Bit-Perfect | aureahifi.com",
      desc: "Transforma cualquier PC o Mini PC x86_64 en un streamer audiófilo de referencia. 100% Bit-Perfect 16-bit / 44.1 kHz demostrado con SHA-256, RAM Play, CamillaDSP 64-bit y 0.82 W."
    },
    nav: {
      signal: "Ruta de Señal",
      proof: "Pruebas Reales",
      interface: "Interfaz",
      install: "Instalar",
      support: "Apoyar",
      manual: "Manual",
      download: "Descargar"
    },
    hero: {
      eyebrow: "DEBIAN 12 PREEMPT_RT · CAMILLADSP 64-BIT · OPEN SOURCE",
      title_1: "Música",
      title_em: "exactamente",
      title_2: "como fue grabada.",
      lead: "Sistema operativo Hi-Fi de referencia para cualquier PC o Mini PC x86_64. Entrega digital 100% Bit-Perfect a 16-bit / 44.1 kHz verificada matemáticamente con SHA-256, RAM Play y menos de 1 vatio de consumo.",
      cta_download: "Descargar AUREA OS",
      cta_explore: "Explorar Ruta de Señal",
      stat_1_val: "0 / 88,200",
      stat_1_lbl: "Muestras alteradas (SHA-256)",
      stat_2_val: "0.82 W",
      stat_2_lbl: "Intel N100 reproduciendo",
      stat_3_val: "544 MB",
      stat_3_lbl: "Imagen maestra UEFI + BIOS",
      stat_4_val: "2–64 GB",
      stat_4_lbl: "Perfil adaptativo de RAM",
      scroll: "Descubre la ingeniería"
    },
    ribbon: {
      i1: "Kernel 6.12 PREEMPT_RT",
      i2: "CamillaDSP v4.1.3 · 64-Bit",
      i3: "Squeezelite RAM Play 128 MB",
      i4: "Lyrion Music Server 9.1.1",
      i5: "Deezer Hi-Fi LOSSLESS",
      i6: "Okto dac8 PRO · 8ch FIR",
      i7: "Aislamiento RT de Núcleos & IRQs",
      i8: "Cero Escrituras Continuas al SSD"
    },
    signal: {
      kicker: "ARQUITECTURA DE REFERENCIA",
      title: "Cada bit protegido desde el almacenamiento hasta tu DAC.",
      lead: "Sin mezcladores del sistema, sin remuestreo oculto, sin atenuación digital accidental. Haz clic en cada etapa de la cadena para inspeccionar la ingeniería en tiempo real.",
      hint: "SELECCIONA UNA ETAPA PARA INSPECCIONAR",
      stages: [
        {
          num: "01",
          short: "Fuente",
          name: "FLAC Local & Deezer Hi-Fi",
          badge: "16-BIT / 44.1 kHz LOSSLESS",
          summary: "Lectura directa desde SSD/NVMe local o flujo sin pérdida de Deezer Hi-Fi (calidad CD FLAC 16/44.1) gestionado por Lyrion Music Server 9.1.1 afinado.",
          specs: [
            ["Servidor", "Lyrion Music Server 9.1.1 (--quiet --nosb1slimp3sync)"],
            ["Descubrimiento", "Estilo Roon Radio (Don't Stop The Music + Deezer Smart Radio)"],
            ["Protección ARL", "Blindaje anti-borrado de sesión al arrancar sin internet"],
            ["Afinidad CPU", "Aislado en núcleos de sistema (CPU 0–1) lejos del DAC"]
          ]
        },
        {
          num: "02",
          short: "RAM Play",
          name: "Squeezelite RAM Play",
          badge: "VmLck 128 MB · 0 B/s DISCO",
          summary: "Cada canción se decodifica y fija en memoria RAM física bloqueada antes de reproducirse, eliminando actividad de disco e interrupciones de almacenamiento durante la escucha.",
          specs: [
            ["Buffer adaptativo", "128 MB (≥6 GB) · 64 MB (3–5 GB) · 32 MB (2 GB RAM)"],
            ["Control de volumen", "Desactivado por completo (digitalVolumeControl=0 · sin -V)"],
            ["ReplayGain", "Bloqueado en OFF (replayGainMode=0) por guardián 24/7"],
            ["Prioridad RT", "SCHED_FIFO 50 · Aislado en núcleos de audio"]
          ]
        },
        {
          num: "03",
          short: "Loopback",
          name: "ALSA Loopback Hardware",
          badge: "S32_LE · 44100/1 · SIN DMIX",
          summary: "Puente directo a nivel de kernel (hw:Loopback,1,0) en formato entero de 32 bits sin pasar por PulseAudio, PipeWire ni dmix. Cero latencia oculta, cero conversión.",
          specs: [
            ["Interfaz", "Acceso exclusivo hw: directo en espacio de kernel"],
            ["Formato", "S32_LE (empaquetado bit-exacto 16/24-bit sin dither)"],
            ["Timer kernel", "kernel.timer_migration = 0 · sched_rt_runtime_us = 980000"],
            ["Estabilidad", "Watchdog ALSA automático en segundo plano"]
          ]
        },
        {
          num: "04",
          short: "Motor DSP",
          name: "CamillaDSP v4.1.3",
          badge: "0.0 dB PURO · 64-BIT FIR",
          summary: "Motor audiófilo en Rust a precisión flotante de 64 bits. En perfiles puros mantiene 0.0 dB blindados (SHA-256 idéntico). Cuando deseas corrección de sala o crossover activo 8ch, ofrece hasta 65,536 taps FIR.",
          specs: [
            ["Sincronía de reloj", "enable_rate_adjust: true · resampler: null (reloj maestro DAC)"],
            ["Prioridad RT", "SCHED_FIFO 60 · Afinidad dedicada de audio"],
            ["CamillaGUI", "Activación bajo demanda por socket: 0 MB RAM en reposo"],
            ["DAC apagado", "Modo espera limpia (-w): 0% CPU y 0 reinicios"]
          ]
        },
        {
          num: "05",
          short: "DAC USB",
          name: "Salida DAC USB ASYNC",
          badge: "IRQ FIFO 75 · MIXER 100%",
          summary: "El cristal maestro de tu DAC dicta el pulso. AUREA fija el mezclador hardware del DAC al 100% (0.00 dB), evita la suspensión USB y dedica una línea IRQ exclusiva de máxima prioridad.",
          specs: [
            ["Prioridad IRQ", "SCHED_FIFO 75 en irq/*-xhci_hcd (máxima jerarquía RT)"],
            ["Aislamiento IRQ", "xhci_hcd fijado en CPU 2 separado de LAN/Wi-Fi/SATA"],
            ["Energía USB", "usbcore.autosuspend=-1 · power/control=on siempre activo"],
            ["Auto-DAC", "Detecta estéreo y multicanal (ej. Okto Research dac8 PRO 8ch)"]
          ]
        }
      ]
    },
    proof: {
      kicker: "TRANSPARENCIA AUDIÓFILA",
      title: "No prometemos Bit-Perfect. Lo demostramos bit por bit.",
      lead: "Cada afirmación de AUREA OS está respaldada por mediciones reales en hardware Intel N100 y Celeron N3350, sin aditivos de marketing.",
      sha_tag: "PRUEBA MATEMÁTICA EN VIVO · 1 SEGUNDO ESTÉREO (88,200 MUESTRAS S32_LE)",
      sha_title: "Verificación SHA-256 de CamillaDSP v4.1.3",
      sha_desc: "Alterna entre ganancia unitaria blindada (0.0 dB) y atenuación digital (-6.0 dB) para comprobar cómo AUREA protege la integridad exacta de cada muestra PCM.",
      btn_unity: "0.0 dB · Perfil Puro",
      btn_atten: "-6.0 dB · Atenuado",
      sha_in_lbl: "SHA-256 Entrada (PCM)",
      sha_out_lbl: "SHA-256 Salida (DAC)",
      sha_alt_lbl: "Muestras alteradas",
      sha_verdict_ok: "BIT-PERFECT · HASH IDÉNTICO",
      sha_verdict_warn: "SEÑAL ATENUADA DIGITALMENTE",
      bento_1_tag: "BEELINK S12 PRO · INTEL N100",
      bento_1_val: "0.82 W",
      bento_1_title: "Reproduciendo música en vivo",
      bento_1_desc: "Solo 2.05 % de CPU total y 0.17 % en el panel de control mientras transmite FLAC Bit-Perfect por USB.",
      bento_2_tag: "BMAX B1 PLUS · PASIVO SIN VENTILADOR",
      bento_2_val: "47 °C",
      bento_2_title: "0.75 % CPU y 1.86 W en espera",
      bento_2_desc: "En un Celeron N3350 de 2 núcleos sin ventilador, bajamos 7 °C y cortamos el consumo casi a la mitad.",
      bento_3_tag: "ACTIVACIÓN POR SOCKET",
      bento_3_val: "0 MB",
      bento_3_title: "CamillaGUI bajo demanda",
      bento_3_desc: "Despierta en 0.85 s cuando abres el Editor DSP y se apaga solo tras 10 min sin uso liberando 53 MB.",
      bento_4_tag: "VIDA ÚTIL DEL ALMACENAMIENTO",
      bento_4_val: "0 B/s",
      bento_4_title: "Cero escrituras continuas al SSD",
      bento_4_desc: "Registros journald 100 % en RAM volátil (16 MB máx.), log DSP en /run y discos montados con noatime.",
      bento_5_tag: "COMPATIBILIDAD UNIVERSAL",
      bento_5_val: "2–64 GB",
      bento_5_title: "Desde Mini PCs modestos hasta estaciones",
      bento_5_desc: "Arranque híbrido UEFI + Legacy BIOS, microcódigo Intel + AMD, NVMe/SATA/eMMC y Wi-Fi universal."
    },
    showcase: {
      kicker: "INTERFAZ DE ESTUDIO",
      title: "Diseño obsidiana fluido a 60 fps en PC, tablet y celular.",
      lead: "Prueba en vivo las tres firmas cromáticas de AUREA OS y recorre sus pantallas reales: escritorio, asistente guiado de 7 pasos, móvil y mantenimiento.",
      accent_lbl: "FIRMA DE COLOR EN VIVO",
      accents: {
        gold: "Oro Champán",
        emerald: "Esmeralda Manifest",
        cyan: "Platino & Cian"
      },
      tabs: {
        desktop: "Escritorio",
        wizard: "Asistente 7 Pasos",
        mobile: "App Móvil (PWA)",
        cleanup: "Limpieza & TRIM"
      },
      captions: {
        desktop: "Inicio AUREA en escritorio: Últimos Álbumes Agregados con reproducción directa ▶, cola persistente, tema obsidiana reactivo e indicador Bit-Perfect en vivo.",
        wizard: "Asistente Inicial v1.6.0 estilo Volumio: 7 pasos guiados (Idioma · Nombre · Salida DAC · Red · Música · Deezer · Listo) con cambio instantáneo ES / EN.",
        mobile: "Experiencia móvil de referencia e instalable como PWA: navegación inferior para una sola mano, cuadrícula limpia y scroll táctil instantáneo.",
        cleanup: "Limpieza segura del sistema + SSD TRIM (fstrim), actualizaciones OTA en 1 clic con Rollback y auditoría de discos (fsck) desde el navegador."
      }
    },
    pillars: {
      kicker: "FILOSOFÍA OPEN-SOURCE",
      title: "Libertad audiófila sin suscripciones ni ataduras.",
      lead: "Construido por pasión a la música de alta fidelidad. Sin cuentas obligatorias en la nube, sin funciones bloqueadas tras muros de pago.",
      items: [
        {
          tag: "01 · SIN NUBE OBLIGATORIA",
          title: "100 % tuyo, incluso sin internet",
          desc: "Tus discos locales FLAC, perfiles FIR de CamillaDSP, bibliotecas y configuraciones funcionan totalmente offline. Sin telemetría, sin licencias que caduquen."
        },
        {
          tag: "02 · ACTUALIZACIONES OTA",
          title: "Actualiza en 1 clic con Rollback seguro",
          desc: "Actualiza AUREA OS desde el navegador en segundos sin perder tu Wi-Fi, Deezer, filtros ni biblioteca. Si algo no te convence, vuelves atrás con 1 botón."
        },
        {
          tag: "03 · INSTALADOR UNIVERSAL",
          title: "Arranca desde USB Live e instala donde elijas",
          desc: "Prueba AUREA sin borrar nada. Cuando estés listo, instala en tu SSD, NVMe o eMMC presionando ENTER en pantalla o desde la web (headless)."
        },
        {
          tag: "04 · LISTO PARA MULTICANAL",
          title: "Estéreo puro hoy, 8 canales FIR mañana",
          desc: "Preparado de fábrica tanto para un DAC estéreo clásico como para sistemas activos triamplificados con Okto Research dac8 PRO y filtros de 65,536 taps."
        }
      ]
    },
    download: {
      kicker: "DESCARGA OFICIAL · GITHUB RELEASES",
      title: "De una memoria USB a sonido de referencia en 3 minutos.",
      lead: "Imagen maestra híbrida UEFI + Legacy BIOS, limpia de claves personales y lista para expandirse automáticamente al 100 % de tu disco.",
      latest_badge: "ÚLTIMA VERSIÓN ESTABLE",
      btn_download: "Descargar Imagen Maestra",
      btn_release: "Ver notas en GitHub",
      btn_manual: "Leer Manual Completo",
      copy_sha: "Copiar SHA-256",
      copied_sha: "¡SHA-256 copiado!",
      meta_size: "Tamaño comprimido",
      meta_raw: "Tamaño en disco",
      meta_arch: "Arquitectura",
      meta_boot: "Arranque",
      step_1_t: "Descarga y graba en USB",
      step_1_d: "Graba el archivo .img.xz directamente (sin descomprimir) en una memoria USB ≥ 8 GB usando BalenaEtcher o Rufus.",
      step_2_t: "Arranca e instala en tu SSD",
      step_2_d: "Inicia tu PC o Mini PC desde la USB. Al ver SISTEMA LISTO, pulsa ENTER o entra a http://streamer.local para elegir el disco interno.",
      step_3_t: "Configura en 30 segundos",
      step_3_d: "Completa el asistente guiado de 7 pasos (idioma, nombre .local, DAC USB, Wi-Fi, discos y Deezer Hi-Fi) y disfruta tu música Bit-Perfect."
    },
    support: {
      kicker: "APOYA EL PROYECTO",
      title: "100 % gratuito y Open-Source. Impulsado por audiófilos.",
      lead: "AUREA OS es y seguirá siendo libre de suscripciones. Si disfrutas escuchando tu música con él y deseas apoyar su desarrollo, nuevas pruebas de hardware y el alojamiento de aureahifi.com, cualquier contribución impulsa directamente el proyecto.",
      c1_title: "Buy Me a Coffee",
      c1_desc: "Apoyo rápido con un café simbólico para mantener el proyecto activo.",
      c1_cta: "Invitar un café",
      c2_title: "PayPal",
      c2_desc: "Contribución directa única o libre desde cualquier país.",
      c2_cta: "Donar con PayPal",
      c3_title: "GitHub Sponsors",
      c3_desc: "Patrocinio mensual transparente o estrellar el repositorio oficial.",
      c3_cta: "Apoyar en GitHub",
      star_note: "¿No puedes donar hoy? Dejar una ⭐ estrella en GitHub y compartir AUREA OS con otros amantes del audio ayuda muchísimo."
    },
    footer: {
      tagline: "Hecho con dedicación para escuchar música exactamente como fue grabada.",
      col_project: "Proyecto",
      col_docs: "Documentación",
      col_community: "Comunidad",
      l_arch: "Ruta de Señal",
      l_proof: "Pruebas SHA-256",
      l_download: "Descargar Imagen",
      l_manual_es: "Manual Completo (ES)",
      l_manual_en: "Complete Manual (EN)",
      l_changelog: "Historial de Versiones",
      l_github: "Repositorio GitHub",
      l_issues: "Reportar un problema",
      l_support: "Apoyar AUREA OS",
      copy: "© 2026 AUREA Hi-Fi (aureahifi.com). Proyecto Open-Source."
    }
  },

  en: {
    meta: {
      title: "AUREA OS — Reference Bit-Perfect Hi-Fi Audio OS | aureahifi.com",
      desc: "Turn any x86_64 PC or Mini PC into a reference audiophile streamer. Mathematically verified 16-bit / 44.1 kHz Bit-Perfect (SHA-256), RAM Play, 64-bit CamillaDSP, and 0.82 W power draw."
    },
    nav: {
      signal: "Signal Path",
      proof: "Real Proof",
      interface: "Interface",
      install: "Install",
      support: "Support",
      manual: "Manual",
      download: "Download"
    },
    hero: {
      eyebrow: "DEBIAN 12 PREEMPT_RT · 64-BIT CAMILLADSP · OPEN SOURCE",
      title_1: "Music",
      title_em: "exactly",
      title_2: "as it was recorded.",
      lead: "A reference Hi-Fi operating system for any x86_64 PC or Mini PC. Mathematically proven 100% Bit-Perfect 16-bit / 44.1 kHz delivery via SHA-256 verification, RAM Play, and under 1 watt of power.",
      cta_download: "Download AUREA OS",
      cta_explore: "Explore Signal Path",
      stat_1_val: "0 / 88,200",
      stat_1_lbl: "Altered samples (SHA-256)",
      stat_2_val: "0.82 W",
      stat_2_lbl: "Intel N100 during playback",
      stat_3_val: "544 MB",
      stat_3_lbl: "UEFI + BIOS master image",
      stat_4_val: "2–64 GB",
      stat_4_lbl: "Adaptive RAM profile",
      scroll: "Explore the engineering"
    },
    ribbon: {
      i1: "Kernel 6.12 PREEMPT_RT",
      i2: "CamillaDSP v4.1.3 · 64-Bit",
      i3: "Squeezelite 128 MB RAM Play",
      i4: "Lyrion Music Server 9.1.1",
      i5: "Deezer Hi-Fi LOSSLESS",
      i6: "Okto dac8 PRO · 8ch FIR",
      i7: "RT CPU Core & IRQ Isolation",
      i8: "Zero Continuous SSD Writes"
    },
    signal: {
      kicker: "REFERENCE ARCHITECTURE",
      title: "Every single bit protected from storage to your DAC.",
      lead: "No OS mixers, no hidden resampling, no accidental digital attenuation. Click any stage in the pipeline to inspect the real-time kernel engineering.",
      hint: "SELECT A STAGE TO INSPECT",
      stages: [
        {
          num: "01",
          short: "Source",
          name: "Local FLAC & Deezer Hi-Fi",
          badge: "16-BIT / 44.1 kHz LOSSLESS",
          summary: "Direct reads from local SSD/NVMe drives or lossless Deezer Hi-Fi streams (16/44.1 CD FLAC) orchestrated by a lean, tuned Lyrion Music Server 9.1.1.",
          specs: [
            ["Server", "Lyrion Music Server 9.1.1 (--quiet --nosb1slimp3sync)"],
            ["Smart Discovery", "Roon Radio style (Don't Stop The Music + Deezer Smart Radio)"],
            ["ARL Guard", "Anti-wipe token protection when booting offline"],
            ["CPU Affinity", "Pinned to system cores (CPU 0–1) away from USB DAC"]
          ]
        },
        {
          num: "02",
          short: "RAM Play",
          name: "Squeezelite RAM Play",
          badge: "VmLck 128 MB · 0 B/s DISK",
          summary: "Each track is decoded and locked into physical RAM before playback, eliminating storage I/O and disk interrupts while you listen.",
          specs: [
            ["Adaptive Buffer", "128 MB (≥6 GB) · 64 MB (3–5 GB) · 32 MB (2 GB RAM)"],
            ["Digital Volume", "Completely disabled (digitalVolumeControl=0 · no -V)"],
            ["ReplayGain", "Locked OFF (replayGainMode=0) by 24/7 guardian"],
            ["RT Priority", "SCHED_FIFO 50 · Pinned to dedicated audio cores"]
          ]
        },
        {
          num: "03",
          short: "Loopback",
          name: "ALSA Hardware Loopback",
          badge: "S32_LE · 44100/1 · NO DMIX",
          summary: "Direct kernel-space audio bridge (hw:Loopback,1,0) in 32-bit integer format bypassing PulseAudio, PipeWire, and dmix. Zero hidden latency, zero conversion.",
          specs: [
            ["Interface", "Exclusive kernel hw: device access"],
            ["Format", "S32_LE (bit-exact 16/24-bit packing, zero dither)"],
            ["Kernel Timers", "kernel.timer_migration = 0 · sched_rt_runtime_us = 980000"],
            ["Resilience", "Automatic background ALSA stall watchdog"]
          ]
        },
        {
          num: "04",
          short: "DSP Engine",
          name: "CamillaDSP v4.1.3",
          badge: "0.0 dB PURE · 64-BIT FIR",
          summary: "Rust-powered 64-bit floating-point audio engine. Pure profiles lock 0.0 dB unity (identical SHA-256). Whenever you need room correction or 8-channel active crossovers, run up to 65,536-tap FIR filters.",
          specs: [
            ["Clock Sync", "enable_rate_adjust: true · resampler: null (DAC master clock)"],
            ["RT Priority", "SCHED_FIFO 60 · Dedicated audio core affinity"],
            ["CamillaGUI", "Socket-activated on demand: 0 MB RAM while idle"],
            ["DAC Powered Off", "Clean wait mode (-w): 0% CPU and zero restart loops"]
          ]
        },
        {
          num: "05",
          short: "USB DAC",
          name: "USB ASYNC DAC Output",
          badge: "IRQ FIFO 75 · MIXER 100%",
          summary: "Your DAC's master oscillator owns the clock. AUREA locks the hardware mixer at 100% (0.00 dB), disables USB autosuspend, and dedicates a top-priority IRQ core.",
          specs: [
            ["IRQ Priority", "SCHED_FIFO 75 on irq/*-xhci_hcd (highest RT tier)"],
            ["IRQ Isolation", "xhci_hcd isolated on CPU 2 apart from LAN/Wi-Fi/SATA"],
            ["USB Power", "usbcore.autosuspend=-1 · power/control=on always awake"],
            ["Auto-DAC", "Auto-detects stereo & multichannel (e.g., Okto dac8 PRO 8ch)"]
          ]
        }
      ]
    },
    proof: {
      kicker: "AUDIOPHILE TRANSPARENCY",
      title: "We don't claim Bit-Perfect. We prove it bit for bit.",
      lead: "Every claim behind AUREA OS is backed by real measurements on Intel N100 and fanless Celeron N3350 hardware — zero snake oil.",
      sha_tag: "LIVE MATHEMATICAL PROOF · 1 SECOND STEREO (88,200 S32_LE SAMPLES)",
      sha_title: "CamillaDSP v4.1.3 SHA-256 Verification",
      sha_desc: "Toggle between locked unity gain (0.0 dB) and digital attenuation (-6.0 dB) to see how AUREA safeguards every single PCM sample.",
      btn_unity: "0.0 dB · Pure Profile",
      btn_atten: "-6.0 dB · Attenuated",
      sha_in_lbl: "Input SHA-256 (PCM)",
      sha_out_lbl: "Output SHA-256 (DAC)",
      sha_alt_lbl: "Altered samples",
      sha_verdict_ok: "BIT-PERFECT · IDENTICAL HASH",
      sha_verdict_warn: "DIGITALLY ATTENUATED SIGNAL",
      bento_1_tag: "BEELINK S12 PRO · INTEL N100",
      bento_1_val: "0.82 W",
      bento_1_title: "Actively playing music",
      bento_1_desc: "Only 2.05% total CPU and 0.17% in the control backend while streaming Bit-Perfect FLAC over USB.",
      bento_2_tag: "BMAX B1 PLUS · FANLESS PASSIVE",
      bento_2_val: "47 °C",
      bento_2_title: "0.75% CPU & 1.86 W idle",
      bento_2_desc: "On a fanless dual-core Celeron N3350, we dropped temperatures by 7 °C and nearly halved power draw.",
      bento_3_tag: "SOCKET ACTIVATION",
      bento_3_val: "0 MB",
      bento_3_title: "On-demand CamillaGUI",
      bento_3_desc: "Wakes in 0.85 s when you open the DSP Editor and stops automatically after 10 min idle, freeing 53 MB.",
      bento_4_tag: "STORAGE LONGEVITY",
      bento_4_val: "0 B/s",
      bento_4_title: "Zero continuous SSD writes",
      bento_4_desc: "Volatile RAM journald (16 MB cap), DSP logs in /run, and all drives mounted with noatime.",
      bento_5_tag: "UNIVERSAL COMPATIBILITY",
      bento_5_val: "2–64 GB",
      bento_5_title: "From modest Mini PCs to flagship rigs",
      bento_5_desc: "Hybrid UEFI + Legacy BIOS boot, Intel & AMD microcode, NVMe/SATA/eMMC, and universal Wi-Fi."
    },
    showcase: {
      kicker: "STUDIO INTERFACE",
      title: "Fluid 60 fps obsidian UI across desktop, tablet, and phone.",
      lead: "Test all three signature AUREA OS colorways live and inspect the real screens: desktop player, 7-step setup wizard, mobile PWA, and system maintenance.",
      accent_lbl: "LIVE COLOR SIGNATURE",
      accents: {
        gold: "Champagne Gold",
        emerald: "Emerald Manifest",
        cyan: "Platinum & Cyan"
      },
      tabs: {
        desktop: "Desktop",
        wizard: "7-Step Wizard",
        mobile: "Mobile App (PWA)",
        cleanup: "Cleanup & TRIM"
      },
      captions: {
        desktop: "AUREA Desktop Home: Recently Added Albums with direct ▶ quick-play, persistent queue, reactive obsidian theme, and live Bit-Perfect badge.",
        wizard: "v1.6.0 Volumio-style Setup Wizard: 7 guided steps (Language · Name · DAC Output · Network · Music · Deezer · Done) with instant ES / EN switch.",
        mobile: "Flagship mobile experience installable as a PWA: one-handed bottom thumb bar, crisp 2-column grid, and native touch scrolling.",
        cleanup: "Safe system cleanup + SSD TRIM (fstrim), 1-click GitHub OTA updates with Rollback, and web-based disk health checks (fsck)."
      }
    },
    pillars: {
      kicker: "OPEN-SOURCE PHILOSOPHY",
      title: "Audiophile freedom without subscriptions or lock-in.",
      lead: "Built out of love for high-fidelity music. No mandatory cloud accounts, no features locked behind monthly paywalls.",
      items: [
        {
          tag: "01 · ZERO CLOUD LOCK-IN",
          title: "100% yours, even completely offline",
          desc: "Your local FLAC drives, CamillaDSP FIR filters, virtual libraries, and settings work 100% offline. No telemetry, no expiring licenses."
        },
        {
          tag: "02 · 1-CLICK OTA UPDATES",
          title: "Seamless updates with instant Rollback",
          desc: "Upgrade AUREA OS straight from your browser in seconds while preserving Wi-Fi, Deezer, filters, and music. Roll back in 1 click anytime."
        },
        {
          tag: "03 · UNIVERSAL INSTALLER",
          title: "Boot from Live USB, install where you choose",
          desc: "Try AUREA without touching internal disks. When ready, install to any SSD, NVMe, or eMMC by pressing ENTER or using the headless web installer."
        },
        {
          tag: "04 · MULTICHANNEL READY",
          title: "Pure stereo today, 8-channel FIR tomorrow",
          desc: "Ready out of the box for classic stereo USB DACs or active tri-amped rigs powered by Okto Research dac8 PRO and 65,536-tap FIR convolution."
        }
      ]
    },
    download: {
      kicker: "OFFICIAL DOWNLOAD · GITHUB RELEASES",
      title: "From a USB stick to reference audio in 3 minutes.",
      lead: "Hybrid UEFI + Legacy BIOS master image, factory-clean of personal keys, and designed to auto-expand to 100% of your target drive.",
      latest_badge: "LATEST STABLE RELEASE",
      btn_download: "Download Master Image",
      btn_release: "Release notes on GitHub",
      btn_manual: "Read Complete Manual",
      copy_sha: "Copy SHA-256",
      copied_sha: "SHA-256 copied!",
      meta_size: "Compressed size",
      meta_raw: "Uncompressed",
      meta_arch: "Architecture",
      meta_boot: "Bootloader",
      step_1_t: "Download & flash to USB",
      step_1_d: "Flash the .img.xz file directly (no need to extract) to any ≥ 8 GB USB stick using BalenaEtcher or Rufus.",
      step_2_t: "Boot & install to your SSD",
      step_2_d: "Boot your PC or Mini PC from USB. At SISTEMA LISTO, press ENTER or visit http://streamer.local to pick your internal drive.",
      step_3_t: "Set up in 30 seconds",
      step_3_d: "Complete the 7-step setup wizard (language, .local hostname, USB DAC, Wi-Fi, drives & Deezer Hi-Fi) and enjoy Bit-Perfect music."
    },
    support: {
      kicker: "SUPPORT THE PROJECT",
      title: "100% free & Open-Source. Community-powered.",
      lead: "AUREA OS is and will remain free of subscriptions. If you love listening to your music with it and want to support development, hardware testing, and hosting for aureahifi.com, every contribution directly powers the project.",
      c1_title: "Buy Me a Coffee",
      c1_desc: "Quick symbolic coffee to keep development moving forward.",
      c1_cta: "Buy a coffee",
      c2_title: "PayPal",
      c2_desc: "Direct one-time contribution in any amount from anywhere.",
      c2_cta: "Donate via PayPal",
      c3_title: "GitHub Sponsors",
      c3_desc: "Transparent monthly sponsorship or starring the official repo.",
      c3_cta: "Support on GitHub",
      star_note: "Can't donate right now? Leaving a ⭐ star on GitHub and sharing AUREA OS with fellow audiophiles helps enormously."
    },
    footer: {
      tagline: "Crafted with dedication to play music exactly as it was recorded.",
      col_project: "Project",
      col_docs: "Documentation",
      col_community: "Community",
      l_arch: "Signal Path",
      l_proof: "SHA-256 Proof",
      l_download: "Download Image",
      l_manual_es: "Manual Completo (ES)",
      l_manual_en: "Complete Manual (EN)",
      l_changelog: "Release History",
      l_github: "GitHub Repository",
      l_issues: "Report an Issue",
      l_support: "Support AUREA OS",
      copy: "© 2026 AUREA Hi-Fi (aureahifi.com). Open-Source Project."
    }
  }
};
