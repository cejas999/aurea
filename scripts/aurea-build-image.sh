#!/bin/bash
export LC_ALL=C LANG=C
set -euo pipefail

VERSION="${1:-v1.6.0}"
OUT_DIR="${2:-/mnt/musica/discos/MUSICA/AUREA-Imagen-Maestra}"
XZ_LEVEL="${3:-6}"
WORK_DIR="/var/tmp/aurea-img-build"
IMG_NAME="AUREA-${VERSION}-x86_64.img"
IMG_PATH="${WORK_DIR}/${IMG_NAME}"
OUT_XZ="${OUT_DIR}/${IMG_NAME}.xz"
MNT="${WORK_DIR}/mnt"
BIOS_MB=1
EFI_MB=128
FREE_MARGIN_MB=450
LOOP=""

RSYNC_EXCLUDES=(
  --exclude='/dev/*'
  --exclude='/proc/*'
  --exclude='/sys/*'
  --exclude='/tmp/*'
  --exclude='/run/*'
  --exclude='/mnt/*'
  --exclude='/media/*'
  --exclude='/lost+found'
  --exclude='/var/tmp/*'
  --exclude='/var/cache/apt/archives/*.deb'
  --exclude='/var/cache/apt/archives/partial/*'
  --exclude='/var/cache/apt/pkgcache.bin'
  --exclude='/var/cache/apt/srcpkgcache.bin'
  --exclude='/var/lib/apt/lists/*'
  --exclude='/var/log/journal/*'
  --exclude='/var/log/installer/*'
  --exclude='/var/log/nginx/*'
  --exclude='/var/log/*.log'
  --exclude='/var/log/*/*.log'
  --exclude='/root/.cache/*'
  --exclude='/root/.bash_history'
  --exclude='/home/*/.cache/*'
  --exclude='/home/*/.bash_history'
  --exclude='/etc/NetworkManager/system-connections/*'
  --exclude='/var/lib/NetworkManager/*.lease'
  --exclude='/etc/ssh/ssh_host_*'
  --exclude='/etc/ssl/aurea/*'
  --exclude='/var/www/aurea-ca.crt'
  --exclude='/etc/aurea-firstboot-pending'
  --exclude='/swapfile'
  --exclude='*.bak-aurea'
  --exclude='/var/lib/squeezeboxserver/cache/library.db*'
  --exclude='/var/lib/squeezeboxserver/cache/persist.db*'
  --exclude='/var/lib/squeezeboxserver/cache/artwork.db*'
  --exclude='/var/lib/squeezeboxserver/cache/cache.db*'
  --exclude='/var/lib/squeezeboxserver/cache/imgproxy*'
  --exclude='/var/lib/squeezeboxserver/cache/musicbrainz*'
  --exclude='/var/lib/squeezeboxserver/cache/artist_images/*'
  --exclude='/var/lib/squeezeboxserver/cache/templates/*'
  --exclude='/var/lib/squeezeboxserver/cache/tmp/*'
  --exclude='/var/lib/squeezeboxserver/cache/DownloadedPlugins/*'
  --exclude='/var/lib/squeezeboxserver/cache/updates/*'
  --exclude='/var/lib/squeezeboxserver/cache/FileCache/*'
  --exclude='/var/lib/squeezeboxserver/cache/cookies.dat'
  --exclude='/var/lib/squeezeboxserver/prefs/virtualLibraries.prefs'
  --exclude='/var/lib/squeezeboxserver/prefs/clientplaylist_*.m3u'
)

cleanup() {
  set +e
  if [ -n "$MNT" ] && [ -d "$MNT" ]; then
    for sub in run sys proc dev/pts dev boot/efi; do
      mountpoint -q "${MNT}/${sub}" && umount -lf "${MNT}/${sub}"
    done
    mountpoint -q "$MNT" && umount -lf "$MNT"
  fi
  if [ -n "$LOOP" ]; then
    losetup -d "$LOOP" 2>/dev/null || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

echo "=== [1/7] Calculating minimal optimal Hybrid UEFI+BIOS image size ==="
mkdir -p "$WORK_DIR" "$MNT" "$OUT_DIR"
chown audio:audio "$OUT_DIR"
chmod 775 "$OUT_DIR"

EMPTY_DIR="${WORK_DIR}/empty"
mkdir -p "$EMPTY_DIR"
BYTES=$(rsync -aHAXx --dry-run --stats "${RSYNC_EXCLUDES[@]}" / "$EMPTY_DIR/" \
  | awk '/^Total file size:/{gsub(/,/,"",$4); print $4}')
rm -rf "$EMPTY_DIR"
USED_MB=$(( (BYTES / 1048576) + 1 ))
# Add 15% for ext4 inodes/journal/block rounding + FREE_MARGIN_MB for safe first boot
ROOT_MB=$(( ((USED_MB * 115) / 100) + FREE_MARGIN_MB ))
# Round up to multiple of 64 MiB
ROOT_MB=$(( ((ROOT_MB + 63) / 64) * 64 ))
IMG_SIZE_MB=$(( BIOS_MB + EFI_MB + ROOT_MB + 16 ))

echo "Payload size: ${USED_MB} MiB | BIOS: ${BIOS_MB} MiB | EFI: ${EFI_MB} MiB | Root: ${ROOT_MB} MiB | Total raw .img: ${IMG_SIZE_MB} MiB"

truncate -s "${IMG_SIZE_MB}M" "$IMG_PATH"

sgdisk -Z "$IMG_PATH" >/dev/null
sgdisk -n 1:2048:+${BIOS_MB}M -t 1:ef02 -c 1:BIOS_BOOT "$IMG_PATH" >/dev/null
sgdisk -n 2:0:+${EFI_MB}M -t 2:ef00 -c 2:EFI "$IMG_PATH" >/dev/null
sgdisk -n 3:0:0 -t 3:8300 -c 3:AUREA_ROOT "$IMG_PATH" >/dev/null

LOOP=$(losetup --find --show --partscan "$IMG_PATH")
echo "Attached loop device: $LOOP"
udevadm settle --timeout=3 || sleep 1

mkfs.vfat -F 32 -n AUREA_EFI "${LOOP}p2"
mkfs.ext4 -F -q -m 1 -L AUREA_ROOT "${LOOP}p3"

mount "${LOOP}p3" "$MNT"
mkdir -p "${MNT}/boot/efi"
mount "${LOOP}p2" "${MNT}/boot/efi"

echo "=== [2/7] Copying live AUREA OS into minimal image ==="
nice -n 19 ionice -c 3 rsync -aHAXx --numeric-ids "${RSYNC_EXCLUDES[@]}" / "$MNT/"

echo "=== [3/7] Applying factory-clean sysprep inside image (host untouched) ==="
mkdir -p \
  "${MNT}/dev" "${MNT}/proc" "${MNT}/sys" "${MNT}/tmp" "${MNT}/run" \
  "${MNT}/mnt/musica" "${MNT}/mnt/musica/usb" "${MNT}/mnt/musica/discos" \
  "${MNT}/media" "${MNT}/var/lib/apt/lists/partial" "${MNT}/var/cache/apt/archives/partial" \
  "${MNT}/var/log/nginx" "${MNT}/var/lib/squeezeboxserver/cache/artist_images" \
  "${MNT}/var/lib/squeezeboxserver/cache/tmp" "${MNT}/var/lib/squeezeboxserver/cache/templates"

chmod 1777 "${MNT}/tmp"
chown -R audio:audio "${MNT}/mnt/musica"
chmod 777 "${MNT}/mnt/musica" "${MNT}/mnt/musica/usb" "${MNT}/mnt/musica/discos"
chown squeezeboxserver:nogroup \
  "${MNT}/var/lib/squeezeboxserver/cache/artist_images" \
  "${MNT}/var/lib/squeezeboxserver/cache/tmp" \
  "${MNT}/var/lib/squeezeboxserver/cache/templates"

# Portable LABEL-based fstab for Live USB / direct image flash (zero hardware UUIDs)
cat > "${MNT}/etc/fstab" <<'EOF'
# AUREA Hi-Fi Portable fstab (LABEL-based, 100% clonable)
LABEL=AUREA_ROOT  /          ext4  errors=remount-ro,noatime  0  1
LABEL=AUREA_EFI   /boot/efi  vfat  umask=0077                 0  1
EOF

# Mark machine-id as uninitialized (0644) so systemd-machine-id-commit generates & saves a unique ID cleanly
printf 'uninitialized\n' > "${MNT}/etc/machine-id"
chmod 0644 "${MNT}/etc/machine-id"
rm -f "${MNT}/var/lib/dbus/machine-id"
ln -s /etc/machine-id "${MNT}/var/lib/dbus/machine-id"

# Factory-clean Deezer prefs (keep CD FLAC 16/44.1 LOSSLESS quality, strip personal ARL/accounts)
cat > "${MNT}/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs" <<'EOF'
---
_ts_quality: 1700000000
_version: 0
quality: LOSSLESS
EOF
chown squeezeboxserver:nogroup "${MNT}/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs"
chmod 0644 "${MNT}/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs"

# Strip host-specific _client MAC block and server_uuid from server.prefs inside the image
python3 - "${MNT}/var/lib/squeezeboxserver/prefs/server.prefs" <<'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
if p.is_file():
    lines = p.read_text(encoding="utf-8", errors="ignore").splitlines(True)
    out = []
    skip = False
    for line in lines:
        if line.startswith("_client:"):
            skip = True
            continue
        if line.startswith("server_uuid:") or line.startswith("securitySecret:"):
            continue
        if skip:
            if line.startswith(" ") or line.startswith("\t") or line.strip() == "":
                continue
            skip = False
        out.append(line)
    p.write_text("".join(out), encoding="utf-8")
PY
chown squeezeboxserver:nogroup "${MNT}/var/lib/squeezeboxserver/prefs/server.prefs"

# Reset Nginx site inside image to clean factory HTTP-only (no per-host SSL certs) with AUREA PWA routes
cat > "${MNT}/etc/nginx/sites-available/streamer" <<'EOF'
upstream lms_backend {
    server 127.0.0.1:9000;
    keepalive 16;
}

upstream signal_backend {
    server 127.0.0.1:5055;
    keepalive 8;
}

server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;

    client_max_body_size 64m;

    location = /manifest.json {
        proxy_pass http://signal_backend/signal/manifest.json;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header Connection "";
    }
    location = /material/material.webmanifest {
        proxy_pass http://signal_backend/signal/manifest.json;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header Connection "";
    }
    location = /sw.js {
        proxy_pass http://signal_backend/sw.js;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header Connection "";
    }

    location /signal {
        proxy_pass http://signal_backend;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Connection "";
        proxy_buffering off;
    }

    location = /dsp {
        return 302 /gui/index.html;
    }
    location = /dsp/ {
        return 302 /gui/index.html;
    }
    location ~ ^/(gui|api|config|coeff)(/|$) {
        proxy_pass http://127.0.0.1:5005;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_buffering off;
    }

    location / {
        proxy_pass http://lms_backend;
        proxy_http_version 1.1;
        proxy_set_header Host $http_host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_read_timeout 3600s;
        proxy_buffering off;
    }
}
EOF
rm -f "${MNT}/etc/nginx/sites-available/streamer.bak-http"

# Reset CamillaDSP active config to generic stereo_default_44k.yml (hw:0,0 -> auto-DAC adapts on boot)
rm -f "${MNT}/etc/camilladsp/aurea_ui.json" "${MNT}/etc/aurea-setup.json"
cat > "${MNT}/etc/camilladsp/dac_profiles.yml" <<'EOF'
by_card:
  DAC8PRO: okto_8ch_44k.yml
  OKTO: okto_8ch_44k.yml
  D30: stereo_default_44k.yml
default_usb: stereo_default_44k.yml
fallback_internal: stereo_default_44k.yml
EOF
python3 - "${MNT}/etc/camilladsp/configs/stereo_default_44k.yml" <<'PY'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
if p.is_file():
    txt = p.read_text(encoding="utf-8")
    m = re.search(r"(playback:\s*\n(?:[ \t]+.*\n)*?[ \t]+device:\s*[\"']?)([^\"'\n]+)([\"']?)", txt)
    if m:
        p.write_text(txt[:m.start(2)] + "hw:0,0" + txt[m.end(2):], encoding="utf-8")
PY
ln -sf /etc/camilladsp/configs/stereo_default_44k.yml "${MNT}/etc/camilladsp/active_config.yml"
ln -sf /run/camilladsp/camilladsp.log "${MNT}/etc/camilladsp/camilladsp.log"
cat > "${MNT}/etc/camilladsp/statefile.yml" <<'EOF'
config_path: /etc/camilladsp/configs/stereo_default_44k.yml
mute:
- false
- false
- false
- false
- false
volume:
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
EOF
chown -h -R audio:audio "${MNT}/etc/camilladsp"

# Configure dpkg inside image to skip docs/manpages & prune unused docs/man (saves ~80-120 MB)
mkdir -p "${MNT}/etc/dpkg/dpkg.cfg.d"
cat > "${MNT}/etc/dpkg/dpkg.cfg.d/01_nodoc" <<'EOF'
path-exclude /usr/share/doc/*
path-include /usr/share/doc/*/copyright
path-exclude /usr/share/man/*
path-exclude /usr/share/groff/*
path-exclude /usr/share/info/*
path-exclude /usr/share/lintian/*
path-exclude /usr/share/linda/*
EOF
find "${MNT}/usr/share/man" "${MNT}/usr/share/info" "${MNT}/usr/share/groff" "${MNT}/usr/share/lintian" -type f -delete 2>/dev/null || true
find "${MNT}/usr/share/doc" -type f ! -name 'copyright' -delete 2>/dev/null || true

# Mark image for one-time first-boot auto-expand + SSH keygen
touch "${MNT}/etc/aurea-firstboot-pending"

echo "=== [4/7] Installing universal Hybrid UEFI + Legacy BIOS GRUB inside image via chroot ==="
mount --bind /dev "${MNT}/dev"
mount --bind /dev/pts "${MNT}/dev/pts"
mount --bind /proc "${MNT}/proc"
mount --bind /sys "${MNT}/sys"
mount --bind /run "${MNT}/run"

chroot "$MNT" /bin/bash -euo pipefail -c "
  if [ -f /usr/local/share/aurea/initramfs-aurea-early ]; then
    install -m 0755 /usr/local/share/aurea/initramfs-aurea-early /etc/initramfs-tools/scripts/init-top/00-aurea-early
  fi
  systemctl disable camillagui.service udisks2.service dpkg-db-backup.timer man-db.timer apt-daily.timer apt-daily-upgrade.timer getty@tty1.service 2>/dev/null || true
  systemctl enable camillagui-proxy.socket aurea-splash.service 2>/dev/null || true
  update-initramfs -u || true
  grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram
  grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=aurea --no-nvram
  if [ -d /usr/lib/grub/i386-pc ]; then
    grub-install --target=i386-pc --recheck '${LOOP}'
  fi
  update-grub
"

echo "=== [5/7] Auditing image contents before unmount ==="
IMG_ROOT_UUID=$(blkid -s UUID -o value "${LOOP}p3")
echo "Image root UUID: $IMG_ROOT_UUID"
grep -q "$IMG_ROOT_UUID" "${MNT}/boot/grub/grub.cfg" || { echo "ERROR: grub.cfg UUID mismatch!"; exit 1; }
grep -q "usbcore.autosuspend=-1" "${MNT}/boot/grub/grub.cfg" || { echo "ERROR: usbcore.autosuspend=-1 missing!"; exit 1; }
grep -q "console=tty3" "${MNT}/boot/grub/grub.cfg" || { echo "ERROR: console=tty3 silent boot missing!"; exit 1; }
[ -x "${MNT}/etc/initramfs-tools/scripts/init-top/00-aurea-early" ] || { echo "ERROR: 00-aurea-early initramfs splash missing!"; exit 1; }
[ -f "${MNT}/boot/efi/EFI/BOOT/BOOTX64.EFI" ] || { echo "ERROR: BOOTX64.EFI missing!"; exit 1; }
[ -d "${MNT}/boot/grub/i386-pc" ] || { echo "ERROR: Legacy BIOS GRUB modules missing!"; exit 1; }
[ -x "${MNT}/usr/local/sbin/aurea-install-disk.sh" ] || { echo "ERROR: aurea-install-disk.sh missing!"; exit 1; }
[ -x "${MNT}/usr/local/sbin/aurea-hw-profile.sh" ] || { echo "ERROR: aurea-hw-profile.sh missing!"; exit 1; }
[ -x "${MNT}/usr/local/sbin/aurea-splash.py" ] || { echo "ERROR: aurea-splash.py missing!"; exit 1; }
[ -x "${MNT}/usr/local/sbin/aurea-setup.sh" ] || { echo "ERROR: aurea-setup.sh missing!"; exit 1; }
[ -f "${MNT}/opt/hifi-signal/setup.html" ] || { echo "ERROR: setup.html missing!"; exit 1; }
[ -x "${MNT}/usr/local/bin/hifi-cleanup.sh" ] || { echo "ERROR: hifi-cleanup.sh missing!"; exit 1; }
[ -x "${MNT}/usr/local/bin/aurea-hda-unmute.sh" ] || { echo "ERROR: aurea-hda-unmute.sh missing!"; exit 1; }
[ -f "${MNT}/opt/hifi-signal/manifest.json" ] || { echo "ERROR: manifest.json missing!"; exit 1; }
[ -f "${MNT}/opt/hifi-signal/sw.js" ] || { echo "ERROR: sw.js missing!"; exit 1; }
[ -f "${MNT}/opt/hifi-signal/i18n/es.json" ] || { echo "ERROR: i18n/es.json missing!"; exit 1; }
[ -f "${MNT}/opt/hifi-signal/i18n/en.json" ] || { echo "ERROR: i18n/en.json missing!"; exit 1; }
grep -q "Ignoring invalid user.getArl response" "${MNT}/var/lib/squeezeboxserver/cache/InstalledPlugins/Plugins/Deezer/API/Async.pm" || { echo "ERROR: Deezer ARL guard missing!"; exit 1; }
grep -q "quality: LOSSLESS" "${MNT}/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs" || { echo "ERROR: Deezer quality not LOSSLESS!"; exit 1; }
grep -q "DontStopTheMusic: enabled" "${MNT}/var/lib/squeezeboxserver/prefs/plugin/state.prefs" || { echo "ERROR: DontStopTheMusic not enabled!"; exit 1; }
grep -q -- "--nosb1slimp3sync" "${MNT}/etc/default/lyrionmusicserver" || { echo "ERROR: LMS tuning flags missing!"; exit 1; }
! grep -v '^#' "${MNT}/etc/default/lyrionmusicserver" | grep -q -- "--nodebuglog" || { echo "ERROR: --nodebuglog breaks LMS 9.1.1 artistsQuery!"; exit 1; }
[ -f "${MNT}/etc/aurea-version" ] || { echo "ERROR: /etc/aurea-version missing!"; exit 1; }
grep -q "upgrade-aurea" "${MNT}/usr/local/bin/hifi-updates.sh" || { echo "ERROR: OTA updater missing in hifi-updates.sh!"; exit 1; }
grep -q "enable_rate_adjust: true" "${MNT}/etc/camilladsp/configs/stereo_default_44k.yml" || { echo "ERROR: clock sync missing in stereo_default_44k.yml!"; exit 1; }
grep -qx "uninitialized" "${MNT}/etc/machine-id" || { echo "ERROR: machine-id not uninitialized!"; exit 1; }
[ -z "$(ls -A "${MNT}/etc/NetworkManager/system-connections" 2>/dev/null)" ] || { echo "ERROR: Wi-Fi connections leaked!"; exit 1; }
[ -z "$(ls -A "${MNT}/etc/ssh"/ssh_host_* 2>/dev/null)" ] || { echo "ERROR: SSH host keys leaked!"; exit 1; }
! grep -qi "arl" "${MNT}/var/lib/squeezeboxserver/prefs/plugin/deezer.prefs" || { echo "ERROR: Deezer ARL leaked!"; exit 1; }
echo "InstalledPlugins in image:"
ls -1 "${MNT}/var/lib/squeezeboxserver/cache/InstalledPlugins/Plugins"
df -h "$MNT" "${MNT}/boot/efi"

echo "=== [6/7] Zeroing free blocks and checking filesystem ==="
for sub in run sys proc dev/pts dev; do
  umount "${MNT}/${sub}"
done
dd if=/dev/zero of="${MNT}/.zero" bs=4M status=none 2>/dev/null || true
rm -f "${MNT}/.zero"
sync
umount "${MNT}/boot/efi"
umount "$MNT"

e2fsck -fy "${LOOP}p3" || true
losetup -d "$LOOP"
LOOP=""

echo "=== [7/7] Compressing image to ${OUT_XZ} (xz -${XZ_LEVEL}, low priority so audio stays Bit-Perfect) ==="
nice -n 19 ionice -c 3 xz -T0 "-${XZ_LEVEL}" -c "$IMG_PATH" > "${OUT_XZ}.tmp"
mv -f "${OUT_XZ}.tmp" "$OUT_XZ"
xz -t "$OUT_XZ"
(cd "$OUT_DIR" && sha256sum "$(basename "$OUT_XZ")" > SHA256SUMS.txt)

RAW_GB=$(awk "BEGIN {printf \"%.2f\", ${IMG_SIZE_MB}/1024}")
cat > "${OUT_DIR}/LEEME-INSTALACION.txt" <<EOF
======================================================================
  AUREA ${VERSION} · IMAGEN MAESTRA BIT-PERFECT (x86_64 UEFI + BIOS)
======================================================================

TAMANO DE LA IMAGEN:
- Archivo comprimido (.img.xz): ~600 MB (flashear directo sin descomprimir)
- Tamano descomprimido (.img):  ${RAW_GB} GiB (se auto-expande al 100% del disco)

COMPATIBILIDAD UNIVERSAL (INCLUIDOS PCs DE BAJOS RECURSOS):
- Cualquier PC o Mini PC x86_64 (Intel o AMD, microcode Intel + AMD).
- Funciona fluido desde 2 GB RAM / 2 nucleos hasta 64 GB RAM:
  * Perfil adaptativo automatico al arranque (RAM Play 128 MB en >=6 GB,
    64 MB en 4 GB, 32 MB en 2 GB + ZRAM LZ4 automatico en <5 GB RAM).
- Arranque hibrido UEFI + Legacy BIOS/CSM.
- Discos NVMe (incl. Intel VMD), SATA SSD/HDD, eMMC y USB (>= 8 GB).
- Red cableada y Wi-Fi universal (Intel, Realtek, Qualcomm/Atheros, MediaTek).
- Cualquier DAC USB estereo o multicanal (incluido Okto Research dac8 PRO 8ch).

NOVEDADES EN AUREA ${VERSION}:
- Actualizaciones OTA de AUREA OS en 1 clic desde Menu -> Sistema ->
  Actualizaciones (actualiza interfaz, panel y scripts sin perder Wi-Fi,
  Deezer, musica ni filtros DSP, sin volver a flashear la imagen).
- Experiencia movil optimizada (barra inferior de navegacion para una mano,
  subbarra Mi Musica en 2 filas sin recortes, 5 pestanas visibles en Ajustes).
- Descubrimiento Inteligente estilo Roon Radio (Don't Stop The Music + Deezer
  Smart Radio / Flow / Biblioteca Local) configurable en 1 clic desde
  Reproduccion y DSP.
- Lyrion Music Server 9.1.1 afinado (--quiet --nosb1slimp3sync) + dbhighmem
  adaptativo automatico segun la RAM del PC.
- Arranque 100% silencioso desde el segundo 0 en USB Live (sin mensajes de
  kernel, fsck ni mdadm), barra de progreso con porcentaje en vivo y pantalla
  limpia de estado (URL, IP y DAC). Al instalar en disco interno, pasa directo
  al login estandar de Linux sin mostrar la pantalla Live USB.
- Ventana flotante interactiva con porcentaje real, pasos restantes y registro
  tecnico tanto para el Instalador a Disco Interno como para las Actualizaciones.
- Asistente Web de Configuracion Inicial (4 pasos) en el primer arranque:
  idioma, zona horaria, nombre del dispositivo (.local + Samba), Wi-Fi y
  DAC / Deezer Hi-Fi opcional.
- Perfil adaptativo automatico para PCs de bajos recursos (2-4 GB RAM) sin
  sacrificar Bit-Perfect ni estabilidad.
- Blindaje definitivo de Deezer (calidad CD FLAC 16/44.1 LOSSLESS + proteccion
  anti-borrado de ARL al reiniciar sin red + espera rapida de red 10 s).
- Interfaz AUREA v1.2 (escritorio, tablet y movil) con acceso rapido a
  Ultimos Albumes Agregados, Mi Musica, Deezer, Aplicaciones y Ajustes.
- Audio 100% Bit-Perfect 16-bit / 44.1 kHz demostrado bit a bit (SHA-256),
  con RAM Play adaptativo, sincronia de reloj Loopback<->DAC sin remuestreo,
  jerarquia RT (IRQ USB 75 > CamillaDSP 60 > Squeezelite 50) y blindaje 0.0 dB.
- Herramienta integrada de Limpieza del Sistema + SSD TRIM en Menu -> Sistema.
- Instalador Live USB -> Disco Interno mejorado (UEFI + BIOS, UUIDs unicos,
  bloqueo anti-colision udev y swap automatico para PCs con < 5 GB RAM).

COMO INSTALAR EN CUALQUIER COMPUTADOR (2 MINUTOS):
1. Copia AUREA-${VERSION}-x86_64.img.xz a tu Windows o Mac.
2. Abre BalenaEtcher (recomendado) o Rufus.
3. Selecciona AUREA-${VERSION}-x86_64.img.xz DIRECTAMENTE (sin descomprimir)
   y grabalo en una memoria USB (>= 8 GB) o directamente en un SSD.
4. Arranca el PC destino desde esa USB (Modo USB Live):
   - No borra ningun disco interno al iniciar.
   - Para instalar AUREA en el SSD / NVMe / eMMC interno que tu elijas:
     entra en http://streamer.local -> menu izquierdo "AUREA" ->
     "Sistema" -> "Instalar AUREA en Disco Interno", elige el disco,
     confirma, espera ~1 minuto, pulsa "Apagar Mini PC" y retira la USB.

PRIMER ARRANQUE Y RED:
- Con Ethernet: accede a http://streamer.local
- Sin Ethernet: tras 25 s activa la red Wi-Fi de respaldo:
    Red:   Streamer-Setup
    Clave: 12345678
    Web:   http://10.42.0.1/signal#network
- Acceso SSH / Samba:
    SSH:   usuario audiohifi / clave audio
    Samba: \\\\streamer\\musica

VINCULAR DEEZER HI-FI (FLAC 16/44.1):
- Entra en http://streamer.local -> menu "AUREA" -> "Fuentes y Discos" ->
  pega tu codigo ARL de Deezer y pulsa "Vincular ARL".
======================================================================
EOF

chown -R audio:audio "$OUT_DIR"
ls -lh "$OUT_DIR"
cat "${OUT_DIR}/SHA256SUMS.txt"
echo "BUILD_IMAGE_SUCCESS"
