#!/usr/bin/env bash

# Configuration variables
VM_NAME="debian12-vm"
DISK_IMAGE="${VM_NAME}.qcow2"
RAM_MB=2048
VCPUS=2
DISK_SIZE="20G"
IMAGE_URL="https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-nocloud-amd64.qcow2"

# Optional: Your SSH public key for passwordless root or debian user login
# SSH_KEY="$(cat ~/.ssh/id_rsa.pub)"

# Download base image if missing
if [[ ! -f "base-debian12.qcow2" ]]; then
    printf "Downloading Debian 12 nocloud cloud image...\n"
    wget -O base-debian12.qcow2 "${IMAGE_URL}"
fi

# Create copy-on-write overlay if missing
if [[ ! -f "${DISK_IMAGE}" ]]; then
    printf "Creating overlay disk (%s)...\n" "${DISK_SIZE}"
    qemu-img create -f qcow2 -F qcow2 -b base-debian12.qcow2 "${DISK_IMAGE}" "${DISK_SIZE}"
fi

# Optional: Prepare basic cloud-init for convenience (user: debian / password: debian)
# You can log in via serial console or SSH to localhost:2222 afterward.
cat >user-data <<EOF
#cloud-config
hostname: ${VM_NAME}
fqdn: ${VM_NAME}.local
users:
  - name: debian
    sudo: ALL=(ALL) NOPASSWD:ALL
    groups: sudo
    shell: /bin/bash
    ${SSH_KEY:+ssh_authorized_keys: [${SSH_KEY}]}
chpasswd:
  list: |
    debian:debian
  expire: False
package_update: true
package_upgrade: true
EOF

touch meta-data

if [[ ! -f "cidata.iso" ]]; then
    printf "Generating cloud-init ISO...\n"
    cloud-localds cidata.iso user-data meta-data
fi

printf "Starting VM in terminal (serial console). Use Ctrl+a x to exit.\n"
printf " - Highlight text with mouse → copy with Ctrl+Shift+C (or middle-click)\n"
printf " - Paste into VM with Ctrl+Shift+V (or middle-click)\n"
printf " - After first boot, login as user 'debian' / password 'debian'\n"
printf " - SSH access (alternative): ssh debian@localhost -p 2222\n\n"

qemu-system-x86_64 \
    -enable-kvm \
    -cpu host \
    -m ${RAM_MB} \
    -smp ${VCPUS} \
    -nographic \
    -serial mon:stdio \
    -netdev user,id=net0,hostfwd=tcp::2222-:22 \
    -device virtio-net-pci,netdev=net0 \
    -drive file="${DISK_IMAGE}",format=qcow2,if=virtio,cache=none,discard=unmap \
    -drive file=cidata.iso,format=raw,if=virtio,readonly=on \
    -no-reboot
