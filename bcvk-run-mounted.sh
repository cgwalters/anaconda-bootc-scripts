#!/bin/bash
disk=$1
shift
bcvk ephemeral run-ssh quay.io/centos-bootc/centos-bootc:stream10 --mount-disk-file "$disk" "$@"
