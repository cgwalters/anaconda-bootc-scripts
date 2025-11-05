# debugging https://issues.redhat.com/browse/RHEL-123583
test:
		cd t && podman build -t localhost/bootc-anaconda .
		./run-anaconda.sh
		./test-boot.sh

# Verify the disk boots successfully by checking for multi-user.target
verify-boot:
		./test-boot.sh

# Offline validation of disk using guestfish
verify-disk:
		#!/usr/bin/env bash
		set -euo pipefail
		echo "Analyzing disk structure..."

		# Try automatic mounting first
		if guestfish -a mydisk.img -i cat /boot/grub2/grub.cfg &>/dev/null; then
		    echo "Using automatic mounting..."
		    GRUB_CFG=$(guestfish -a mydisk.img -i cat /boot/grub2/grub.cfg)
		    BOOTC_VER=$(guestfish -a mydisk.img -i command 'rpm -q bootc' 2>/dev/null || echo "unknown")
		    OS_INFO=$(guestfish -a mydisk.img -i cat /etc/os-release 2>/dev/null | grep -E '^(NAME|VERSION_ID)=' || echo "unknown")
		else
		    # Manual mounting - for btrfs with subvolumes
		    echo "Auto-mount failed, using manual mount for btrfs..."
		    GRUB_CFG=$(guestfish -a mydisk.img run : mount-ro btrfsvol:/dev/sda3/root / : mount-ro /dev/sda2 /boot : cat /boot/grub2/grub.cfg 2>&1)
		    BOOTC_VER=$(guestfish -a mydisk.img run : mount-ro btrfsvol:/dev/sda3/root / : command 'rpm -q bootc' 2>&1) || BOOTC_VER="unknown"
		    OS_INFO_RAW=$(guestfish -a mydisk.img run : mount-ro btrfsvol:/dev/sda3/root / : cat /etc/os-release 2>&1)
		    OS_INFO=$(echo "$OS_INFO_RAW" | grep -E '^(NAME|VERSION_ID)=') || OS_INFO="unknown"
		fi

		echo "Checking for blscfg in grub.cfg..."
		if echo "$GRUB_CFG" | grep -q blscfg; then
		    echo "✓ blscfg found in grub.cfg"
		else
		    echo "✗ ERROR: blscfg missing in grub.cfg (RHEL-123583 bug)"
		    echo ""
		    echo "Full grub.cfg contents:"
		    echo "$GRUB_CFG"
		    exit 1
		fi

		echo "Checking bootc version..."
		echo "$BOOTC_VER"

		echo "Checking OS version..."
		echo "$OS_INFO"
