#!/bin/bash
# AUREA onboard HDA Intel / Realtek safe auto-unmute (inspired by Volumio platform-x86)
# NEVER modifies USB DAC mixers.
export LC_ALL=C LANG=C

[ -x /usr/bin/amixer ] || exit 0

for card in /sys/class/sound/card*; do
  [ -r "$card/number" ] || continue
  cardno=$(cat "$card/number")
  id=$(cat "$card/id" 2>/dev/null || true)
  # Skip Loopback and USB audio cards
  [ "$id" = "Loopback" ] && continue
  [ -e "$card/device/idVendor" ] && continue
  readlink -f "$card/device" 2>/dev/null | grep -q "/usb" && continue

  cardname=$(grep "^ *${cardno} \[${id}" /proc/asound/cards 2>/dev/null | awk -F" - " '{print $2}' | xargs || true)
  chip=$(/usr/bin/amixer -c "$cardno" info 2>/dev/null | grep "Mixer name" | awk -F": " '{print substr($2, 2, length($2)-2)}' || true)

  case "$cardname" in
    "HDA Intel PCH"|"HDA Intel"|"HDA ATI SB"|"HD-Audio Generic"|"HDA C-Media")
      case "$chip" in
        "Realtek ALC283")
          /usr/bin/amixer -c "$cardno" set IEC958,16 unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Master "100%" unmute 2>/dev/null || true
          ;;
        "Realtek ALC887-VD"|"Realtek ALC888-VD"|"Realtek ALC889A")
          /usr/bin/amixer -c "$cardno" set IEC958 unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Master "100%" unmute 2>/dev/null || true
          ;;
        "Realtek ALC270"|"Realtek ALC892"|"Realtek ALC898"|"Realtek ALC1220"|"C-Media Generic")
          /usr/bin/amixer -c "$cardno" set IEC958,16 unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Front "100%" unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Headphone "100%" unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Master "100%" unmute 2>/dev/null || true
          ;;
        "Realtek ALC668"|"IDT 92HD81B1X5")
          /usr/bin/amixer -c "$cardno" set Headphone "100%" unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Speaker "100%" unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set Master "100%" unmute 2>/dev/null || true
          ;;
        *)
          /usr/bin/amixer -c "$cardno" set Master unmute 2>/dev/null || true
          /usr/bin/amixer -c "$cardno" set IEC958 unmute 2>/dev/null || true
          ;;
      esac
      ;;
  esac
done
exit 0
