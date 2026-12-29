#!/bin/bash
# AUREA Adaptive Hardware & Low-Resource Auto-Tuner
# Runs early at boot before squeezelite & LMS so the exact same image runs
# rock-solid on 2 GB dual-core PCs AND full-reference on 8-64 GB Mini PCs.
export LC_ALL=C LANG=C
set -euo pipefail

MEM_KB=$(awk '/^MemTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 8000000)
MEM_MB=$(( MEM_KB / 1024 ))
CPUS=$(nproc 2>/dev/null || echo 2)

# Select adaptive RAM Play buffer (keeps full 16/44.1 FLAC tracks in locked RAM on every tier)
if [ "$MEM_MB" -ge 5600 ]; then
  PROFILE="reference"
  SL_BUF="65536:65536"   # 128 MB RAM Play (for >= 6 GB RAM)
  LMS_HIGHMEM=1
elif [ "$MEM_MB" -ge 2800 ]; then
  PROFILE="balanced"
  SL_BUF="32768:32768"   # 64 MB RAM Play (for 3-5 GB RAM)
  LMS_HIGHMEM=1
else
  PROFILE="low_ram"
  SL_BUF="16384:16384"   # 32 MB RAM Play (for 1-2 GB RAM)
  LMS_HIGHMEM=0
fi

# Adaptive LMS SQLite RAM cache (dbhighmem=1 on >=3 GB RAM, 0 on 1-2 GB PCs to prevent OOM)
LMS_PREFS="/var/lib/squeezeboxserver/prefs/server.prefs"
if [ -f "$LMS_PREFS" ]; then
  if grep -q '^dbhighmem:' "$LMS_PREFS"; then
    sed -i "s/^dbhighmem:.*/dbhighmem: ${LMS_HIGHMEM}/" "$LMS_PREFS" || true
  else
    echo "dbhighmem: ${LMS_HIGHMEM}" >> "$LMS_PREFS" || true
  fi
  chown squeezeboxserver:nogroup "$LMS_PREFS" 2>/dev/null || true
fi

cat > /run/aurea-squeezelite.env <<EOF
SL_BUF=${SL_BUF}
AUREA_HW_PROFILE=${PROFILE}
EOF
chmod 0644 /run/aurea-squeezelite.env

# On PCs with < 5 GB RAM, activate compressed LZ4 ZRAM swap (zero disk wear, prevents OOM)
if [ "$MEM_MB" -lt 5120 ]; then
  if [ ! -b /dev/zram0 ] || ! swapon --noheadings --show=NAME 2>/dev/null | grep -q '/dev/zram0'; then
    if modprobe zram num_devices=1 2>/dev/null && [ -e /sys/block/zram0/disksize ]; then
      # 512 MB compressed RAM swap (uses ~150 MB physical RAM only if needed)
      ZRAM_MB=512
      [ "$MEM_MB" -lt 1500 ] && ZRAM_MB=384
      echo 1 > /sys/block/zram0/reset 2>/dev/null || true
      echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
      echo $(( ZRAM_MB * 1024 * 1024 )) > /sys/block/zram0/disksize 2>/dev/null || true
      mkswap /dev/zram0 >/dev/null 2>&1 && swapon -p 100 /dev/zram0 >/dev/null 2>&1 || true
    fi
  fi
  if [ "$PROFILE" = "low_ram" ]; then
    sysctl -qw vm.swappiness=25 vm.vfs_cache_pressure=75 2>/dev/null || true
  else
    sysctl -qw vm.swappiness=10 2>/dev/null || true
  fi
fi

echo "AUREA HW-Profile: ${PROFILE} (${MEM_MB} MB RAM, ${CPUS} CPUs) -> SL_BUF=${SL_BUF}"
