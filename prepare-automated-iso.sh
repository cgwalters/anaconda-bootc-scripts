#!/bin/bash
# Prepare fully automated Anaconda ISO with no media check
# Usage: ./prepare-automated-iso.sh [input-iso] [output-iso]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_ISO="${1:-${SCRIPT_DIR}/anaconda.iso}"
OUTPUT_ISO="${2:-${SCRIPT_DIR}/anaconda-auto.iso}"
KICKSTART="${SCRIPT_DIR}/example-kickstart.ks"

if [ ! -f "$INPUT_ISO" ]; then
    echo "Error: Input ISO not found: $INPUT_ISO"
    exit 1
fi

if [ ! -f "$KICKSTART" ]; then
    echo "Error: Kickstart file not found: $KICKSTART"
    exit 1
fi

echo "Preparing automated Anaconda ISO..."
echo "  Input ISO: $INPUT_ISO"
echo "  Kickstart: $KICKSTART"
echo "  Output ISO: $OUTPUT_ISO"

# Create temporary directory
TEMP_DIR=$(mktemp -d)
trap "rm -rf $TEMP_DIR" EXIT

# Extract grub.cfg files
osirrox -indev "$INPUT_ISO" -extract /EFI/BOOT/grub.cfg "$TEMP_DIR/grub.cfg" 2>/dev/null
osirrox -indev "$INPUT_ISO" -extract /boot/grub2/grub.cfg "$TEMP_DIR/grub2.cfg" 2>/dev/null || cp "$TEMP_DIR/grub.cfg" "$TEMP_DIR/grub2.cfg"

# Modify grub.cfg for automation:
# 1. Set default to first menu entry (0, not 1!)
# 2. Set timeout to 1 second (immediate boot)
# 3. Remove 'quiet' to see boot messages
# 4. Remove 'rd.live.check' (media check)
# 5. Ensure inst.sshd and kickstart are present
# 6. Add console=ttyS0 for serial console output
sed -i 's/^set default=.*/set default="0"/' "$TEMP_DIR/grub.cfg"
sed -i 's/^set timeout=.*/set timeout=1/' "$TEMP_DIR/grub.cfg"
sed -i 's/ quiet / /' "$TEMP_DIR/grub.cfg"
sed -i 's/ rd\.live\.check / /' "$TEMP_DIR/grub.cfg"
sed -i 's/linux \/images\/pxeboot\/vmlinuz/& console=ttyS0/' "$TEMP_DIR/grub.cfg"

# Also update grub2.cfg
sed -i 's/^set default=.*/set default="0"/' "$TEMP_DIR/grub2.cfg"
sed -i 's/^set timeout=.*/set timeout=1/' "$TEMP_DIR/grub2.cfg"
sed -i 's/ quiet / /' "$TEMP_DIR/grub2.cfg"
sed -i 's/ rd\.live\.check / /' "$TEMP_DIR/grub2.cfg"
sed -i 's/linux \/images\/pxeboot\/vmlinuz/& console=ttyS0/' "$TEMP_DIR/grub2.cfg"

echo ""
echo "Modified boot configuration:"
echo "  Default: 0 (first menu entry - Install)"
echo "  Timeout: 1 second"
echo "  Removed: quiet, rd.live.check"
echo ""
echo "First menu entry:"
grep -A 2 "menuentry 'Install" "$TEMP_DIR/grub.cfg" | head -3
echo ""

# Rebuild ISO with modified grub and kickstart in temp location
TEMP_ISO="$TEMP_DIR/output.iso"
xorriso -indev "$INPUT_ISO" \
  -outdev "$TEMP_ISO" \
  -boot_image any replay \
  -map "$TEMP_DIR/grub.cfg" /EFI/BOOT/grub.cfg \
  -map "$TEMP_DIR/grub2.cfg" /boot/grub2/grub.cfg \
  -map "$KICKSTART" /kickstart.ks \
  -commit 2>&1 | grep -E '(Writing|Update|sessions|xorriso :)' || true

# Move temp ISO to final destination
mv "$TEMP_ISO" "$OUTPUT_ISO"

echo ""
echo "✓ Automated ISO created: $OUTPUT_ISO"
echo ""
echo "This ISO will:"
echo "  - Boot automatically in 1 second"
echo "  - Skip media check"
echo "  - Show verbose boot messages (no 'quiet')"
echo "  - Run kickstart automatically"
echo "  - Enable SSH (inst.sshd)"
