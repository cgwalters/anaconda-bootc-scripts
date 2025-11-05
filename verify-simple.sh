#!/bin/bash
set -euo pipefail

echo "Checking grub.cfg for blscfg..."
GRUB_CFG=$(guestfish -a mydisk.img run : mount-ro btrfsvol:/dev/sda3/root / : mount-ro /dev/sda2 /boot : cat /boot/grub2/grub.cfg 2>&1)

if echo "$GRUB_CFG" | grep -q blscfg; then
    echo "✓ blscfg found in grub.cfg"
    exit 0
else
    echo "✗ ERROR: blscfg missing in grub.cfg (RHEL-123583 bug confirmed)"
    echo ""
    echo "Grub.cfg ends with:"
    echo "$GRUB_CFG" | tail -10
    exit 1
fi
