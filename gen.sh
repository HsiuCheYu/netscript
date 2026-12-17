#!/bin/bash
# netplan-gen.sh
# Generate /etc/netplan/dhcp.txt and /etc/netplan/fix.txt
#
# Usage: ./netplan-gen.sh <IP[/prefix]> [iface]
# Example: ./netplan-gen.sh 192.168.18.28
#          ./netplan-gen.sh 192.168.18.28/23 ens33

set -euo pipefail

# ===== Defaults (edit to fit your environment) =====
PREFIX_DEFAULT="23"
GATEWAY="192.168.19.254"
DNS="8.8.8.8"
SEARCH="ntcu.edu.tw"
NETPLAN_DIR="${NETPLAN_DIR:-/etc/netplan}"
# ===================================================

[ "$EUID" -eq 0 ] || exec sudo "$0" "$@"

if [ $# -lt 1 ]; then
    echo "Usage: $0 <IP[/prefix]> [iface]"
    exit 1
fi

INPUT="$1"
IFACE="${2:-}"

# Detect the interface if not given:
# 1) a physical NIC holding the default route, 2) the first physical NIC
detect_iface() {
    local iface path name
    for iface in $(ip -4 route show default 2>/dev/null \
                   | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' || true); do
        if [ -e "/sys/class/net/$iface/device" ]; then
            echo "$iface"
            return 0
        fi
    done
    for path in /sys/class/net/*; do
        name="$(basename "$path")"
        [ -e "$path/device" ] || continue
        case "$name" in
            lo|docker*|veth*|br-*|virbr*) continue ;;
        esac
        echo "$name"
        return 0
    done
    return 1
}

if [ -z "$IFACE" ]; then
    if ! IFACE="$(detect_iface)"; then
        echo "Error: could not detect a network interface. Specify one: $0 <IP> <iface>" >&2
        exit 1
    fi
    echo "Auto-detected interface: $IFACE"
fi

# Split IP and prefix
if [[ "$INPUT" == */* ]]; then
    IP="${INPUT%/*}"
    PREFIX="${INPUT#*/}"
else
    IP="$INPUT"
    PREFIX="$PREFIX_DEFAULT"
fi

# Validate IP
if ! [[ "$IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    echo "Error: invalid IP address: $IP" >&2
    exit 1
fi
IFS='.' read -r o1 o2 o3 o4 <<< "$IP"
for o in "$o1" "$o2" "$o3" "$o4"; do
    if [ "$o" -gt 255 ]; then
        echo "Error: each IP octet must be <= 255: $IP" >&2
        exit 1
    fi
done

# Validate prefix
if ! [[ "$PREFIX" =~ ^[0-9]+$ ]] || [ "$PREFIX" -lt 1 ] || [ "$PREFIX" -gt 32 ]; then
    echo "Error: invalid prefix length: $PREFIX" >&2
    exit 1
fi

# Get the MAC address of the interface
if [ ! -r "/sys/class/net/$IFACE/address" ]; then
    echo "Error: interface not found: $IFACE" >&2
    exit 1
fi
MAC="$(cat "/sys/class/net/$IFACE/address")"

# ===== dhcp.txt =====
cat > "$NETPLAN_DIR/dhcp.txt" <<EOF
# This is the network config written by 'subiquity'
network:
  version: 2
  ethernets:
    $IFACE:
      dhcp4: true
      dhcp6: true
EOF

# ===== fix.txt =====
cat > "$NETPLAN_DIR/fix.txt" <<EOF
# This is the network config written by 'subiquity'
network:
  ethernets:
    $IFACE:
      addresses:
      - $IP/$PREFIX
      dhcp6: true
      match:
        macaddress: $MAC
      nameservers:
        addresses:
        - $DNS
        search:
        - $SEARCH
      routes:
      - to: default
        via: $GATEWAY
      set-name: $IFACE
  version: 2
EOF

# netplan requires 600 permissions
chmod 600 "$NETPLAN_DIR/dhcp.txt" "$NETPLAN_DIR/fix.txt"

echo "Generated: $NETPLAN_DIR/dhcp.txt and $NETPLAN_DIR/fix.txt"
echo "Static IP: $IP/$PREFIX  Interface: $IFACE  MAC: $MAC  Gateway: $GATEWAY"

