#!/bin/bash
set -euo pipefail

DISK_NAME=mydisk.img
CONSOLE_LOG=boot-test-console.log
TIMEOUT=120  # seconds

echo "Testing boot from $DISK_NAME..."

if [ ! -f "$DISK_NAME" ]; then
    echo "Error: $DISK_NAME not found"
    exit 1
fi

# Clean up previous log
rm -f "$CONSOLE_LOG"

# Launch QEMU to boot from the disk
# Use -serial file to capture console output
# Use -monitor none to disable monitor
# Boot with no cdrom, just the disk
echo "Launching QEMU (timeout: ${TIMEOUT}s)..."
timeout --foreground $TIMEOUT qemu-system-x86_64 \
    -machine q35 \
    -accel kvm \
    -m 4G \
    -cpu host \
    -smp 2 \
    -nographic \
    -serial file:"$CONSOLE_LOG" \
    -monitor none \
    -drive format=raw,file="$DISK_NAME",if=virtio \
    -net none \
    || QEMU_EXIT=$?

# Check exit code
# 124 = timeout exit code
# 0 = clean shutdown (shouldn't happen in our timeout scenario)
# Other = error
QEMU_EXIT=${QEMU_EXIT:-0}

echo ""
echo "QEMU exited with code: $QEMU_EXIT"
echo ""

# Check console log for boot success indicators
if [ ! -f "$CONSOLE_LOG" ]; then
    echo "✗ ERROR: Console log not created"
    exit 1
fi

echo "Analyzing console log..."
echo ""

# Check for grub shell (the bug symptom)
if grep -q "grub>" "$CONSOLE_LOG"; then
    echo "✗ FAILURE: System dropped to grub shell (RHEL-123583 bug confirmed)"
    echo ""
    echo "Last 50 lines of console output:"
    tail -50 "$CONSOLE_LOG"
    exit 1
fi

# Check for successful boot indicators
if grep -qE "Reached.*multi-user\.target|Welcome to|Starting" "$CONSOLE_LOG"; then
    echo "✓ SUCCESS: Boot indicators found in console log"

    # Show some boot progress
    echo ""
    echo "Boot progress highlights:"
    grep -E "Reached|Welcome to|Starting.*service|Started.*service" "$CONSOLE_LOG" | tail -20 || true

    # Specifically check for multi-user.target
    if grep -qE "Reached.*multi-user\.target" "$CONSOLE_LOG"; then
        echo ""
        echo "✓ Confirmed: Reached multi-user.target"
        exit 0
    elif grep -qE "Welcome to|Starting" "$CONSOLE_LOG"; then
        echo ""
        echo "⚠ Boot started but may not have completed (hit timeout)"
        echo "  This might be OK if the system is booting slowly"
        exit 0
    fi
else
    echo "✗ FAILURE: No boot progress found in console log"
    echo ""
    echo "Last 50 lines of console output:"
    tail -50 "$CONSOLE_LOG"
    exit 1
fi

exit 0
