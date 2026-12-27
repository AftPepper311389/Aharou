#!/usr/bin/env bash
set -euo pipefail

KERNEL_VERSION="7.4"
KERNEL_ARCHIVE="linux-${KERNEL_VERSION}.tar.xz"
KERNEL_URL="https://cdn.kernel.org/pub/linux/kernel/v7.x/${KERNEL_ARCHIVE}"
WORK_ROOT="${RUNNER_TEMP:-/tmp}/gpt-linux-kernel"
OUT_DIR="${1:-${PWD}/dist/linux-7.4-arm64}"

mkdir -p "$WORK_ROOT" "$OUT_DIR"
cd "$WORK_ROOT"

curl --fail --location --retry 3 --retry-delay 2 "$KERNEL_URL" -o "$KERNEL_ARCHIVE"
tar -xf "$KERNEL_ARCHIVE"
cd "linux-${KERNEL_VERSION}"

export ARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-

make defconfig

# Full ARM64 kernel for QEMU's generic "virt" machine. Drivers required by the VM
# are built in so boot does not depend on an initramfs containing host modules.
scripts/config --enable MODULES
scripts/config --enable MODULE_UNLOAD
scripts/config --enable BLK_DEV_INITRD
scripts/config --enable IKCONFIG
scripts/config --enable IKCONFIG_PROC
export LOCALVERSION="-gpt-vm"
scripts/config --disable LOCALVERSION_AUTO

# QEMU virt platform, serial console, block/network/console devices.
scripts/config --enable ARM_AMBA
scripts/config --enable ARM_PSCI_FW
scripts/config --enable SERIAL_AMBA_PL011
scripts/config --enable SERIAL_AMBA_PL011_CONSOLE
scripts/config --enable SERIAL_EARLYCON
scripts/config --enable VIRTIO
scripts/config --enable VIRTIO_MMIO
scripts/config --enable VIRTIO_BLK
scripts/config --enable VIRTIO_NET
scripts/config --enable VIRTIO_CONSOLE
scripts/config --enable FW_CFG_SYSFS
scripts/config --enable HW_RANDOM_VIRTIO

# Arch Linux ARM root filesystem and common storage/networking features.
scripts/config --enable DEVTMPFS
scripts/config --enable DEVTMPFS_MOUNT
scripts/config --enable PROC_FS
scripts/config --enable SYSFS
scripts/config --enable TMPFS
scripts/config --enable EXT4_FS
scripts/config --enable FUSE_FS
scripts/config --enable OVERLAY_FS
scripts/config --enable VFAT_FS
scripts/config --enable INET
scripts/config --enable IPV6
scripts/config --enable PACKET
scripts/config --enable UNIX
scripts/config --enable TUN
scripts/config --enable VETH
scripts/config --enable BRIDGE
scripts/config --enable NETFILTER
scripts/config --enable NF_TABLES
scripts/config --enable IP_NF_IPTABLES
scripts/config --enable IP_NF_NAT

# Namespaces, cgroups, seccomp, and eBPF: enable real kernel facilities rather
# than faking container capabilities in userspace.
scripts/config --enable NAMESPACES
scripts/config --enable UTS_NS
scripts/config --enable IPC_NS
scripts/config --enable PID_NS
scripts/config --enable NET_NS
scripts/config --enable USER_NS
scripts/config --enable TIME_NS
scripts/config --enable CGROUPS
scripts/config --enable CGROUP_PIDS
scripts/config --enable CGROUP_FREEZER
scripts/config --enable CGROUP_CPUACCT
scripts/config --enable CGROUP_SCHED
scripts/config --enable CFS_BANDWIDTH
scripts/config --enable MEMCG
scripts/config --enable BLK_CGROUP
scripts/config --enable CGROUP_DEVICE
scripts/config --enable SECCOMP
scripts/config --enable SECCOMP_FILTER
scripts/config --enable BPF
scripts/config --enable BPF_SYSCALL
scripts/config --enable BPF_JIT
scripts/config --enable CHECKPOINT_RESTORE
scripts/config --enable FHANDLE
scripts/config --enable INOTIFY_USER
scripts/config --enable FANOTIFY
scripts/config --enable EVENTFD
scripts/config --enable SIGNALFD
scripts/config --enable TIMERFD

make olddefconfig

required_config=(
  CONFIG_MODULES CONFIG_BLK_DEV_INITRD CONFIG_IKCONFIG_PROC
  CONFIG_VIRTIO CONFIG_VIRTIO_MMIO CONFIG_VIRTIO_BLK CONFIG_VIRTIO_NET
  CONFIG_VIRTIO_CONSOLE CONFIG_SERIAL_AMBA_PL011_CONSOLE CONFIG_FW_CFG_SYSFS
  CONFIG_DEVTMPFS CONFIG_DEVTMPFS_MOUNT CONFIG_PROC_FS CONFIG_SYSFS
  CONFIG_TMPFS CONFIG_EXT4_FS CONFIG_FUSE_FS CONFIG_OVERLAY_FS
  CONFIG_INET CONFIG_IPV6 CONFIG_TUN CONFIG_VETH CONFIG_BRIDGE
  CONFIG_NAMESPACES CONFIG_UTS_NS CONFIG_IPC_NS CONFIG_PID_NS
  CONFIG_NET_NS CONFIG_USER_NS CONFIG_CGROUPS CONFIG_CGROUP_PIDS
  CONFIG_CGROUP_FREEZER CONFIG_MEMCG CONFIG_SECCOMP CONFIG_SECCOMP_FILTER
  CONFIG_BPF CONFIG_BPF_SYSCALL CONFIG_BPF_JIT
)
for symbol in "${required_config[@]}"; do
  if ! grep -qx "${symbol}=y" .config; then
    echo "Required kernel feature was not enabled: ${symbol}" >&2
    exit 1
  fi
done

kernel_release="$(make -s kernelrelease)"
if [[ "$kernel_release" != "7.4.0-gpt-vm" ]]; then
  echo "Unexpected kernel release string: $kernel_release" >&2
  exit 1
fi

make -j"$(nproc)" Image modules
make INSTALL_MOD_PATH="$OUT_DIR/modules-root" modules_install
cp arch/arm64/boot/Image "$OUT_DIR/Image"
cp .config "$OUT_DIR/kernel.config"
printf '%s\n' "$kernel_release" > "$OUT_DIR/kernel-release.txt"
tar -C "$OUT_DIR/modules-root" -czf "$OUT_DIR/modules.tar.gz" lib/modules
sha256sum "$OUT_DIR/Image" "$OUT_DIR/kernel.config" "$OUT_DIR/modules.tar.gz" > "$OUT_DIR/SHA256SUMS"
echo "Built real Linux kernel: $kernel_release"
