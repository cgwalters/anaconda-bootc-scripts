#FROM quay.io/centos-bootc/centos-bootc:stream9
#FROM quay.io/centos-bootc/centos-bootc:stream10
#FROM quay.io/fedora/fedora-bootc:rawhide
FROM quay.io/fedora/fedora-bootc:42
#FROM quay.io/fedora-testing/fedora-bootc:rawhide-standard
RUN <<EORUN
set -xeuo pipefail
# Upgrade bootc
. /usr/lib/os-release
case $ID in
    centos) url=https://copr.fedorainfracloud.org/coprs/rhcontainerbot/bootc/repo/centos-stream-10/rhcontainerbot-bootc-centos-stream-10.repo ;;
    fedora) url=https://copr.fedorainfracloud.org/coprs/rhcontainerbot/bootc/repo/fedora-42/rhcontainerbot-bootc-fedora-42.repo ;;
    *) echo unknown os ID=$ID ;;
esac
curl -fSsl -o /etc/yum.repos.d/copr.repo $url
dnf upgrade -y bootc
dnf clean all
rm -vrf /var/{log,lib,cache}
#rpm -Uvh https://download.copr.fedorainfracloud.org/results/rhcontainerbot/bootc/centos-stream-10-x86_64/09737798-bootc/bootc-202510271856.g37fa085be9-1.el10.x86_64.rpm
# anaconda regressed here i think
rm -rf /var/roothome
EORUN
