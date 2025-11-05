#!/bin/bash
# Update the kickstart file in anaconda.iso and create a new ISO
# Usage: ./update-iso-kickstart.sh <new-kickstart-file> [output-iso]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_ISO="${SCRIPT_DIR}/anaconda.iso"
NEW_KICKSTART="$1"
OUTPUT_ISO="${2:-${SCRIPT_DIR}/anaconda-modified.iso}"

if [ $# -lt 1 ]; then
    echo "Usage: $0 <new-kickstart-file> [output-iso]"
    echo ""
    echo "Updates the kickstart file in anaconda.iso"
    echo ""
    echo "Arguments:"
    echo "  new-kickstart-file  Path to the new kickstart file"
    echo "  output-iso          Output ISO path (default: anaconda-modified.iso)"
    exit 1
fi

if [ ! -f "$INPUT_ISO" ]; then
    echo "Error: Input ISO not found: $INPUT_ISO"
    exit 1
fi

if [ ! -f "$NEW_KICKSTART" ]; then
    echo "Error: Kickstart file not found: $NEW_KICKSTART"
    exit 1
fi

echo "Updating ISO with new kickstart..."
echo "  Input ISO: $INPUT_ISO"
echo "  New kickstart: $NEW_KICKSTART"
echo "  Output ISO: $OUTPUT_ISO"

# Use xorriso to clone the ISO and update the kickstart file
# This preserves all boot structures (BIOS, UEFI, hybrid MBR/GPT)
xorriso -indev "$INPUT_ISO" \
  -outdev "$OUTPUT_ISO" \
  -boot_image any replay \
  -map "$NEW_KICKSTART" /kickstart.ks \
  -commit

echo ""
echo "✓ ISO updated successfully: $OUTPUT_ISO"
echo ""
echo "Verify kickstart content:"
isoinfo -i "$OUTPUT_ISO" -x /KICKSTART.KS\;1
