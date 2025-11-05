#!/bin/bash

set -e

DISK_NAME=mydisk.img
VIRTIOFS_SOCKET="$(pwd)/virtiofs-hoststorage.sock"
VIRTIOFSD_PID=""
ANACONDA_LOG="$(pwd)/anaconda-install.log"
PROGRAM_LOG="$(pwd)/anaconda-program.log"
AUTO_ISO="$(pwd)/anaconda-auto.iso"

# Always regenerate automated ISO to pick up kickstart changes
echo "Creating automated ISO..."
./prepare-automated-iso.sh anaconda.iso "$AUTO_ISO"
echo ""

# Detect container storage path
detect_container_storage() {
    if command -v podman &>/dev/null; then
        # Try jq first (most reliable)
        if command -v jq &>/dev/null; then
            podman system info --format json 2>/dev/null | jq -r '.store.graphRoot'
        else
            # Fallback to grep (handle spaces in JSON)
            podman system info --format json 2>/dev/null | grep -o '"graphRoot"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"\([^"]*\)".*/\1/'
        fi
    else
        # Fallback to common paths
        if [ -d "$HOME/.local/share/containers/storage" ]; then
            echo "$HOME/.local/share/containers/storage"
        elif [ -d "/var/lib/containers/storage" ]; then
            echo "/var/lib/containers/storage"
        fi
    fi
}

# Find virtiofsd binary
find_virtiofsd() {
    for path in /usr/libexec/virtiofsd /usr/bin/virtiofsd /usr/local/bin/virtiofsd; do
        if [ -x "$path" ]; then
            echo "$path"
            return 0
        fi
    done
    return 1
}

# Cleanup function
cleanup() {
    echo "Cleaning up..."
    if [ -n "$VIRTIOFSD_PID" ] && kill -0 "$VIRTIOFSD_PID" 2>/dev/null; then
        echo "Stopping virtiofsd (PID $VIRTIOFSD_PID)..."
        kill "$VIRTIOFSD_PID" 2>/dev/null || true
        wait "$VIRTIOFSD_PID" 2>/dev/null || true
    fi
    rm -f "$VIRTIOFS_SOCKET"
}

trap cleanup EXIT INT TERM

# Setup virtiofs for container storage
CONTAINER_STORAGE=$(detect_container_storage)
VIRTIOFSD_BIN=$(find_virtiofsd)

if [ -n "$CONTAINER_STORAGE" ] && [ -d "$CONTAINER_STORAGE" ] && [ -n "$VIRTIOFSD_BIN" ]; then
    echo "Setting up virtiofs for container storage..."
    echo "  Storage path: $CONTAINER_STORAGE"
    echo "  Socket: $VIRTIOFS_SOCKET"

    # Launch virtiofsd in background using podman unshare
    # podman unshare runs in the same user namespace as podman containers
    # where we appear as root and can access container storage
    # We map the namespace root (UID 0) to guest root (UID 0)
    podman unshare "$VIRTIOFSD_BIN" \
        --socket-path "$VIRTIOFS_SOCKET" \
        --shared-dir "$CONTAINER_STORAGE" \
        --cache never \
        --sandbox none \
        --announce-submounts \
        --translate-uid "host:0:0:1" \
        --translate-gid "host:0:0:1" \
        --modcaps=+dac_read_search \
        &

    VIRTIOFSD_PID=$!
    echo "  virtiofsd started (PID $VIRTIOFSD_PID)"

    # Wait for socket to be ready
    for i in {1..50}; do
        if [ -S "$VIRTIOFS_SOCKET" ]; then
            echo "  Socket ready"
            break
        fi
        sleep 0.1
    done

    if [ ! -S "$VIRTIOFS_SOCKET" ]; then
        echo "Error: virtiofs socket not created"
        exit 1
    fi

    VIRTIOFS_ARGS="-object memory-backend-memfd,id=mem,size=10G,share=on \
                   -numa node,memdev=mem \
                   -chardev socket,id=char-hoststorage,path=$VIRTIOFS_SOCKET \
                   -device vhost-user-fs-pci,queue-size=1024,chardev=char-hoststorage,tag=hoststorage"
else
    echo "Warning: Container storage virtiofs not available"
    if [ -z "$CONTAINER_STORAGE" ] || [ ! -d "$CONTAINER_STORAGE" ]; then
        echo "  - Container storage not found"
    fi
    if [ -z "$VIRTIOFSD_BIN" ]; then
        echo "  - virtiofsd binary not found"
    fi
    VIRTIOFS_ARGS=""
fi

# Prepare
qemu-img create $DISK_NAME 20G

# Run
echo ""
echo "Starting QEMU with automated Anaconda installation..."
echo "  Disk: $DISK_NAME"
echo "  ISO: $AUTO_ISO"
echo "  Anaconda log: $ANACONDA_LOG"
echo "  Program log: $PROGRAM_LOG"
echo ""
echo "  SSH access: ssh -p 10022 root@localhost"
echo "  Password: testcase"
echo ""
echo "  Monitor progress:"
echo "    - tail -f $ANACONDA_LOG"
echo "    - tail -f $PROGRAM_LOG"
echo ""
echo "  Once SSH'd in:"
echo "    - View installation logs: tail -f /tmp/program.log"
echo "    - Check journal: journalctl -f"
echo "    - Debug bootc: journalctl -u bootc-install"
if [ -n "$VIRTIOFS_ARGS" ]; then
    echo "    - Mount host storage: mount -t virtiofs hoststorage /mnt/hoststorage"
    echo "    - List available images: ls -la /run/virtiofs-mnt-hoststorage"
    echo ""
    echo "  Virtiofs: hoststorage -> $CONTAINER_STORAGE"
fi
echo ""

# Create systemd unit to stream /tmp/program.log to virtio port in anaconda environment only
PROGRAM_LOG_UNIT='[Unit]
Description=Stream Anaconda program.log to host via virtio
DefaultDependencies=no
After=dev-virtio\\x2dports-org.fedoraproject.anaconda.program.0.device
ConditionKernelCommandLine=inst.stage2

[Service]
Type=simple
# Wait for both program.log and virtio port
ExecStartPre=/bin/sh -c "for i in {1..300}; do [ -e /tmp/program.log ] && [ -e /dev/virtio-ports/org.fedoraproject.anaconda.program.0 ] && break; sleep 0.1; done"
ExecStart=/bin/sh -c "exec tail -f -n +0 /tmp/program.log > /dev/virtio-ports/org.fedoraproject.anaconda.program.0 2>/dev/null || true"
Restart=always
RestartSec=2'

PROGRAM_LOG_UNIT_B64=$(echo "$PROGRAM_LOG_UNIT" | base64 -w0)

# Add dropin for initrd.target to start our unit
PROGRAM_LOG_DROPIN='[Unit]
Wants=anaconda-program-log.service
After=anaconda-program-log.service'
PROGRAM_LOG_DROPIN_B64=$(echo "$PROGRAM_LOG_DROPIN" | base64 -w0)

qemu-system-x86_64 -machine q35 \
                   -accel kvm \
                   -m 10G \
                   -cpu host \
                   -smp cores=2,threads=4 \
                   -boot menu=on,splash-time=3000 \
                   -vga virtio \
                   -serial stdio \
                   -net user,hostfwd=tcp::10022-:22 \
                   -net nic \
                   -drive format=raw,file=mydisk.img \
                   -cdrom "$AUTO_ISO" \
                   -device virtio-serial \
                   -chardev file,id=anaconda_log,path="$ANACONDA_LOG" \
                   -device virtserialport,chardev=anaconda_log,name=org.fedoraproject.anaconda.log.0 \
                   -chardev file,id=program_log,path="$PROGRAM_LOG" \
                   -device virtserialport,chardev=program_log,name=org.fedoraproject.anaconda.program.0 \
                   -smbios type=11,value="io.systemd.credential.binary:systemd.extra-unit.anaconda-program-log.service=$PROGRAM_LOG_UNIT_B64" \
                   -smbios type=11,value="io.systemd.credential.binary:systemd.unit-dropin.sysinit.target~anaconda-program-log=$PROGRAM_LOG_DROPIN_B64" \
                   $VIRTIOFS_ARGS
