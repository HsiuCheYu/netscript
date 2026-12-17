#!/bin/bash
# netplan-switch.sh <fix|dhcp>
# Copy fix.txt or dhcp.txt over the active netplan yaml, then apply.
 
set -e
 
DIR="${NETPLAN_DIR:-/etc/netplan}"
 
[ "$1" = "fix" ] || [ "$1" = "dhcp" ] || { echo "Usage: $0 fix|dhcp"; exit 1; }
[ "$EUID" -eq 0 ] || exec sudo "$0" "$@"
 
TARGET="$(ls "$DIR"/*.yaml | head -n1)"
 
cp "$DIR/$1.txt" "$TARGET"
netplan apply
