# Comment for debugging
reboot

# Change this to your desired bootc image
#bootc --source-imgref=containers-storage:quay.io/fedora/fedora-bootc:42 --stateroot=default
bootc --source-imgref=containers-storage:localhost/bootc-anaconda --stateroot=default

# Configure things here as needed
sshkey --username=root "ssh-rsa YOUR_SSH_KEY_HERE user@host"
rootpw testcase

bootloader --timeout=1
zerombr
clearpart --all --initlabel
autopart --nohome --noswap

lang en_US.UTF-8
keyboard us

timezone America/New_York --utc

# Setup tmpfs for /var/lib/containers and mount host container storage
# Provides fast temporary storage for container layer extraction
%pre --erroronfail
set -euo pipefail

echo "Setting up temporary filesystems..."

# Mount /var/lib/containers as tmpfs (10GB)
# This provides fast temporary storage for container operations
mkdir -p /var/lib/containers
mount -t tmpfs -o size=10485760k tmpfs /var/lib/containers

# Mount virtiofs host container storage for access
# Available at /run/virtiofs-mnt-hoststorage/ during installation
mkdir -p /run/virtiofs-mnt-hoststorage
mount -t virtiofs hoststorage /run/virtiofs-mnt-hoststorage

# Configure containers/storage to use host storage as additional image store
# This allows bootc to access images from the host without re-downloading
echo "Configuring containers storage.conf..."
mkdir -p /etc/containers
cat > /etc/containers/storage.conf << 'EOF'
[storage]
driver = "overlay"

[storage.options]
additionalimagestores = [
  "/run/virtiofs-mnt-hoststorage"
]
EOF

echo "Storage configuration:"
cat /etc/containers/storage.conf
%end
