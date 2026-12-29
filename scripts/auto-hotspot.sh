#!/bin/bash
export LC_ALL=C LANG=C
set -euo pipefail

HOTSPOT_CONN="Streamer-Setup"
HOTSPOT_SSID="Streamer-Setup"
HOTSPOT_PASS="12345678"
HOTSPOT_IP="10.42.0.1/24"

check_active_net() {
  nmcli -t -f TYPE,STATE,CONNECTION device status | awk -F: '
    ($1 == "ethernet" && $2 == "connected") ||
    ($1 == "wifi" && $2 == "connected" && $3 != "'"$HOTSPOT_CONN"'") {
      print $0
    }'
}

ACTIVE_NET=$(check_active_net || true)
if [ -n "$ACTIVE_NET" ]; then
  echo "Active network detected ($ACTIVE_NET). Hotspot not needed."
  exit 0
fi

# If NetworkManager is still mid-connection, give it a few extra seconds
if nmcli -t -f STATE general | grep -qi "connecting"; then
  sleep 5
  ACTIVE_NET=$(check_active_net || true)
  if [ -n "$ACTIVE_NET" ]; then
    echo "Active network connected ($ACTIVE_NET). Hotspot not needed."
    exit 0
  fi
fi

WIFI_DEV=$(nmcli -t -f DEVICE,TYPE device status | awk -F: '$2 == "wifi" {print $1; exit}')
if [ -z "$WIFI_DEV" ]; then
  echo "No Wi-Fi device found; skipping hotspot."
  exit 0
fi

rfkill unblock wifi || true
nmcli radio wifi on || true

if nmcli -t -f NAME connection show | grep -Fxq "$HOTSPOT_CONN"; then
  EXISTING_IF=$(nmcli -t -f connection.interface-name connection show "$HOTSPOT_CONN" | cut -d: -f2 || true)
  if [ -n "$EXISTING_IF" ] && [ "$EXISTING_IF" != "$WIFI_DEV" ]; then
    nmcli connection delete "$HOTSPOT_CONN" || true
  fi
fi

if ! nmcli -t -f NAME connection show | grep -Fxq "$HOTSPOT_CONN"; then
  nmcli connection add type wifi ifname "$WIFI_DEV" con-name "$HOTSPOT_CONN" \
    autoconnect no ssid "$HOTSPOT_SSID" \
    802-11-wireless.mode ap \
    802-11-wireless.band bg \
    wifi-sec.key-mgmt wpa-psk \
    wifi-sec.psk "$HOTSPOT_PASS" \
    ipv4.method shared \
    ipv4.addresses "$HOTSPOT_IP" \
    ipv6.method ignore
fi

echo "No Ethernet or known Wi-Fi found. Starting $HOTSPOT_CONN on $WIFI_DEV ($HOTSPOT_IP)..."
nmcli connection up "$HOTSPOT_CONN"
