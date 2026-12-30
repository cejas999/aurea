#!/bin/bash
export LC_ALL=C LANG=C
set -euo pipefail

MARKER="/etc/aurea-firstboot-pending"
[ -f "$MARKER" ] || exit 0

echo "=== AUREA First-Boot Setup ==="

# 1. Expand GPT table and root partition to 100% of target disk
ROOT_DEV=$(findmnt -no SOURCE / || true)
if [ -n "$ROOT_DEV" ] && [ -b "$ROOT_DEV" ]; then
  BASE=$(basename "$ROOT_DEV")
  PKNAME=$(lsblk -no PKNAME "$ROOT_DEV" 2>/dev/null | head -n 1 || true)
  PART_NUM=$(cat "/sys/class/block/$BASE/partition" 2>/dev/null || echo "2")
  if [ -n "$PKNAME" ] && [ -b "/dev/$PKNAME" ]; then
    echo "Expanding GPT & partition $PART_NUM on /dev/$PKNAME ($ROOT_DEV)..."
    sgdisk -e "/dev/$PKNAME" || true
    partprobe "/dev/$PKNAME" || true
    growpart "/dev/$PKNAME" "$PART_NUM" || true
    resize2fs "$ROOT_DEV" || true
  fi
fi

# 1b. Clean FAT dirty bit on EFI boot partition if present (inspired by Volumio x86 initramfs)
EFI_DEV=$(findmnt -no SOURCE /boot/efi 2>/dev/null || true)
if [ -n "$EFI_DEV" ] && [ -b "$EFI_DEV" ] && command -v fsck.fat >/dev/null 2>&1; then
  echo "Checking EFI boot partition $EFI_DEV..."
  fsck.fat -a -w "$EFI_DEV" >/dev/null 2>&1 || true
fi

# 2. Regenerate unique SSH host keys if missing
if ! ls /etc/ssh/ssh_host_*_key >/dev/null 2>&1; then
  echo "Generating unique SSH host keys..."
  ssh-keygen -A
fi

# 3. Create 1 GB swapfile only on low-RAM PCs (< 5 GB RAM) without swap
MEM_KB=$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 8000000)
if [ "$MEM_KB" -lt 5242880 ] && [ ! -f /swapfile ] && ! swapon --show | grep -q .; then
  echo "Low RAM detected (<5 GB); creating 1 GB /swapfile..."
  fallocate -l 1G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=1024
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q "^/swapfile " /etc/fstab || echo "/swapfile none swap sw 0 0" >> /etc/fstab
fi

# 4. Ensure base music mount directories have clean permissions (NEVER recursive over mounted disks!)
mkdir -p /mnt/musica /mnt/musica/usb /mnt/musica/discos
chown audio:audio /mnt/musica /mnt/musica/usb /mnt/musica/discos || true
chmod 777 /mnt/musica /mnt/musica/usb /mnt/musica/discos || true

rm -f "$MARKER"
echo "=== AUREA First-Boot Completed ==="
