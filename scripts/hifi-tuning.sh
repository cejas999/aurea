#!/bin/bash
# AUREA Hi-Fi Performance, USB Always-On & Deterministic RT IRQ Hierarchy
for gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
  [ -w "$gov" ] && echo performance > "$gov" || true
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
