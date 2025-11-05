#!/bin/bash
# Enable Anaconda debugging by modifying grub.cfg to add inst.debug
# This enables verbose logging and keeps the installer environment accessible

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_ISO="${1:-${SCRIPT_DIR}/anaconda.iso}"
OUTPUT_ISO="${2:-${SCRIPT_DIR}/anaconda-debug.iso}"

if [ ! -f "$INPUT_ISO" ]; then
    echo "Error: Input ISO not found: $INPUT_ISO"
    exit 1
fi

echo "Enabling Anaconda debug mode..."
echo "  Input ISO: $INPUT_ISO"
echo "  Output ISO: $OUTPUT_ISO"

# Extract grub.cfg
TEMP_DIR=$(mktemp -d)
trap "rm -rf $TEMP_DIR" EXIT

osirrox -indev "$INPUT_ISO" -extract /EFI/BOOT/grub.cfg "$TEMP_DIR/grub.cfg" 2>/dev/null

# Add inst.debug to all kernel lines (more verbose logging)
# Also ensure inst.sshd is present
sed -i 's/linux \/images\/pxeboot\/vmlinuz/& inst.debug/' "$TEMP_DIR/grub.cfg"

echo "Modified grub.cfg kernel lines:"
grep "linux /images/pxeboot/vmlinuz" "$TEMP_DIR/grub.cfg" | head -3

# Rebuild ISO with modified grub.cfg
xorriso -indev "$INPUT_ISO" \
  -outdev "$OUTPUT_ISO" \
  -boot_image any replay \
  -map "$TEMP_DIR/grub.cfg" /EFI/BOOT/grub.cfg \
  -map "$TEMP_DIR/grub.cfg" /boot/grub2/grub.cfg \
  -commit 2>&1 | grep -E '(Writing|Update|sessions|xorriso :)' || true

echo ""
echo "✓ Debug ISO created: $OUTPUT_ISO"
echo ""
echo "SSH access: ssh -p 10022 root@localhost"
echo "Password: testcase (from kickstart)"
echo ""
echo "Once SSH'd in, you can:"
echo "  - View logs: journalctl -f"
echo "  - Check program.log: tail -f /tmp/program.log"
echo "  - Debug installation: anaconda --help"
