#!/bin/bash
# AUREA Hi-Fi Cool & Low-Power Adaptive Scaling, USB Always-On, IRQ Isolation & RT Hierarchy
for cpu in /sys/devices/system/cpu/cpu*/cpufreq; do
  [ -d "$cpu" ] || continue
  avail=$(cat "$cpu/scaling_available_governors" 2>/dev/null || true)
  if [ -w "$cpu/scaling_governor" ]; then
    if echo " $avail " | grep -q " schedutil "; then
      echo schedutil > "$cpu/scaling_governor" || true
    elif echo " $avail " | grep -q " powersave "; then
      echo powersave > "$cpu/scaling_governor" || true
    fi
  fi
  if [ -w "$cpu/energy_performance_preference" ]; then
    epp_avail=$(cat "$cpu/energy_performance_available_preferences" 2>/dev/null || true)
    if echo " $epp_avail " | grep -q " balance_power "; then
      echo balance_power > "$cpu/energy_performance_preference" || true
    elif echo " $epp_avail " | grep -q " balance_performance "; then
      echo balance_performance > "$cpu/energy_performance_preference" || true
    fi
  fi
done
for ctrl in /sys/bus/usb/devices/*/power/control; do
  [ -w "$ctrl" ] && echo on > "$ctrl" || true
done
for auto in /sys/bus/usb/devices/*/power/autosuspend; do
  [ -w "$auto" ] && echo -1 > "$auto" || true
done
for pci in /sys/bus/pci/devices/*; do
  if [ -f "$pci/class" ] && grep -q '^0x0c03' "$pci/class" && [ -w "$pci/power/control" ]; then
    echo on > "$pci/power/control" || true
  fi
done
if [ -w /sys/module/snd_hda_intel/parameters/power_save ]; then
  echo 0 > /sys/module/snd_hda_intel/parameters/power_save || true
fi
# Auto-unmute onboard HDA Intel/Realtek outputs (never touches USB DACs)
if [ -x /usr/local/bin/aurea-hda-unmute.sh ]; then
  /usr/local/bin/aurea-hda-unmute.sh || true
fi

# Prioritize USB controller IRQ threads (FF 75) above CamillaDSP (FF 60) and Squeezelite (FF 50)
if [ -x /usr/bin/chrt ]; then
  ps -eo pid=,comm= | awk '$2 ~ /^irq\/.*(xhci|ehci)/ {print $1}' | while read -r pid; do
    /usr/bin/chrt -f -p 75 "$pid" 2>/dev/null || true
  done
  ps -eo pid=,comm= | awk '$2 ~ /^irq\/.*snd/ {print $1}' | while read -r pid; do
    /usr/bin/chrt -f -p 70 "$pid" 2>/dev/null || true
  done
fi

# Adaptive CPU & IRQ Affinity Isolation: separate USB DAC & RT audio from LAN/Wi-Fi/Disk IRQs
NPROC=$(nproc 2>/dev/null || echo 1)
if [ "$NPROC" -ge 4 ]; then
  USB_CPU="2"
  AUDIO_CPUS="2-$((NPROC - 1))"
  SYS_CPUS="0-1"
elif [ "$NPROC" -eq 2 ]; then
  USB_CPU="1"
  AUDIO_CPUS="0-1"
  SYS_CPUS="0"
else
  USB_CPU=""
fi

if [ -n "$USB_CPU" ]; then
  # Pin USB host controller IRQs to dedicated audio core, and network/disk IRQs to system core(s)
  awk -F: '
    /xhci|ehci/ {gsub(/ /, "", $1); print $1, "usb"}
    /enp|eth|r8169|igc|e1000|iwlwifi|rtw|ath|mt7|ahci/ {gsub(/ /, "", $1); print $1, "sys"}
  ' /proc/interrupts 2>/dev/null | while read -r irq kind; do
    aff="/proc/irq/${irq}/smp_affinity_list"
    [ -w "$aff" ] || continue
    if [ "$kind" = "usb" ]; then
      echo "$USB_CPU" > "$aff" 2>/dev/null || true
    else
      echo "$SYS_CPUS" > "$aff" 2>/dev/null || true
    fi
  done

  if [ -x /usr/bin/taskset ]; then
    # Audio processes on clean audio cores
    SQ_CPUS=$([ "$NPROC" -ge 4 ] && echo "$AUDIO_CPUS" || echo "$USB_CPU")
    for p in $(pgrep -x squeezelite 2>/dev/null || true); do
      /usr/bin/taskset -apc "$SQ_CPUS" "$p" >/dev/null 2>&1 || true
    done
    for p in $(pgrep -x camilladsp 2>/dev/null || true); do
      /usr/bin/taskset -apc "$AUDIO_CPUS" "$p" >/dev/null 2>&1 || true
    done
    # Non-audio services on system cores
    for cname in squeezeboxserve nginx smbd NetworkManager wpa_supplicant avahi-daemon; do
      for p in $(pgrep -x "$cname" 2>/dev/null || true); do
        /usr/bin/taskset -apc "$SYS_CPUS" "$p" >/dev/null 2>&1 || true
      done
    done
    for pat in "/usr/sbin/squeezeboxserver" "/opt/hifi-signal/app.py" "/opt/camillagui/main.py"; do
      for p in $(pgrep -f "$pat" 2>/dev/null || true); do
        /usr/bin/taskset -apc "$SYS_CPUS" "$p" >/dev/null 2>&1 || true
      done
    done
  fi
fi
