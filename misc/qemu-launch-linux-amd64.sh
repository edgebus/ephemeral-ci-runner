#!/bin/sh
#

set -eo pipefail

# Normalize SCRIPT_DIR
SCRIPT_DIR=$(cd $(dirname "$0") && pwd -LP)

REVISION=$(basename "${SCRIPT_DIR}")

KERNEL_PATH="${SCRIPT_DIR}/linux-amd64.bzImage"
if [ -n "${DRIVE_FILE}" ]; then
        DRIVE_FILE="${SCRIPT_DIR}/${DRIVE_FILE}"
else
        DRIVE_FILE="${SCRIPT_DIR}/linux-amd64.qcow2"
fi

SNAPSHOT="yes"
FORWARD_SSH_PORT=""
DISPLAY_VNC=""
NETWORK_BRIDGE_DEV=""
QEMU_MEM="4G" # qemu-system-x86_64 ... -m "${QEMU_MEM}"   ...
QEMU_SMP="2"  # qemu-system-x86_64 ... -smp "${QEMU_SMP}" ...

QEMU_ADDITIONAL_OPTS=""

while (( "$#" )); do
        case "${1}" in
                --headless)
                        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -nographic"
                        ;;
                --ssh-port=*)
                        FORWARD_SSH_PORT="$(echo "$1" | cut -d= -f2)"
                        # TODO: validate FORWARD_SSH_PORT
                        ;;
                --no-snapshot)
                        SNAPSHOT="no"
                        ;;
                --display-vnc=*)
                        DISPLAY_VNC="$(echo "$1" | cut -d= -f2)"
                        # TODO: validate DISPLAY_VNC
                        ;;
                --install-iso=*)
                        INSTALL_ISO="$(echo "$1" | cut -d= -f2)"
                        ;;
                --net-bridge-dev=*)
                        NETWORK_BRIDGE_DEV="$(echo "$1" | cut -d= -f2)"
                        # TODO: validate NETWORK_BRIDGE_DEV
                        ;;
                --mem=*)
                        QEMU_MEM="$(echo "$1" | cut -d= -f2)"
                        # TODO: validate QEMU_MEM
                        ;;
                --cpus=*)
                        QEMU_SMP="$(echo "$1" | cut -d= -f2)"
                        # TODO: validate QEMU_SMP
                        ;;
                --)
                        shift
                        break
                        ;;
                *)
                        echo "Bad argument: ${1}" >&2
                        exit 1
                        ;;
        esac
        shift
done


if [ "${SNAPSHOT}" == "yes" ]; then
        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -snapshot"
fi

if [ -n "${DISPLAY_VNC}" ]; then
        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -display vnc=:${DISPLAY_VNC},password=off"
fi

if [ -n "${INSTALL_ISO}" ]; then
        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -device ide-cd,bus=ide.1,drive=cdrom0 -drive if=none,file=${INSTALL_ISO},media=cdrom,id=cdrom0"
fi

if [ -n "${NETWORK_BRIDGE_DEV}" ]; then
        # Bridge
        if [ -n "${FORWARD_SSH_PORT}" ]; then
                echo "Unable to use SSH forward port in bridge mode." >&2
                exit 22
        fi

        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -netdev bridge,id=vm_eth0,br=${NETWORK_BRIDGE_DEV}"
else
        # NAT
        if [ -n "${FORWARD_SSH_PORT}" ]; then
                QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -netdev user,id=vm_eth0,hostname=linux-amd64-${REVISION},hostfwd=tcp:0.0.0.0:${FORWARD_SSH_PORT}-:22"
        else
                QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -netdev user,id=vm_eth0,hostname=linux-amd64-${REVISION}"
        fi
fi

case "$(uname -s)" in
    Linux*)     HOST_OS=Linux;;
    Darwin*)    HOST_OS=Mac;;
    *)          HOST_OS="UNKNOWN";;
esac
HOST_ARCH=$(uname -m)

if [ "${HOST_OS}" == "Linux" -a "${HOST_ARCH}" == "x86_64" ]; then
        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -accel kvm"
        QEMU_CPU="host"
elif [ "${HOST_OS}" == "Mac" -a "${HOST_ARCH}" == "x86_64" ]; then
        QEMU_ADDITIONAL_OPTS="${QEMU_ADDITIONAL_OPTS} -accel hvf"
        QEMU_CPU="host"
else
        QEMU_CPU="qemu64-v1"
fi

set -x

qemu-system-x86_64 \
  -machine pc \
  -cpu "${QEMU_CPU}" \
  -smp "${QEMU_SMP}" \
  -m "${QEMU_MEM}" \
  -kernel "${KERNEL_PATH}" \
  -append 'root=/dev/vda console=ttyS0' \
  -device virtio-blk,drive=disk0 \
  -device virtio-keyboard-pci \
  -device virtio-net,netdev=vm_eth0 \
  -device virtio-rng-pci \
  -drive if=none,id=disk0,file="${DRIVE_FILE}" \
  ${QEMU_ADDITIONAL_OPTS}

set +x
