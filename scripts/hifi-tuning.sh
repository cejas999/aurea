#!/bin/bash
# AUREA Hi-Fi Cool & Low-Power Adaptive Scaling, USB Always-On & Deterministic RT IRQ Hierarchy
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
