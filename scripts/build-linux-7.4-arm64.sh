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
scripts/config --enable CONFIG_MODULES
scripts/config --enable CONFIG_MODULE_UNLOAD
scripts/config --enable CONFIG_BLK_DEV_INITRD
scripts/config --enable CONFIG_IKCONFIG
scripts/config --enable CONFIG_IKCONFIG_PROC
scripts/config --set-str CONFIG_LOCALVERSION "-gpt-vm"
scripts/config --disable CONFIG_LOCALVERSION_AUTO

# QEMU virt platform, serial console, block/network/console devices.
scripts/config --enable CONFIG_ARM_AMBA
scripts/config --enable CONFIG_ARM_PSCI_FW
scripts/config --enable CONFIG_SERIAL_AMBA_PL011
scripts/config --enable CONFIG_SERIAL_AMBA_PL011_CONSOLE
scripts/config --enable CONFIG_SERIAL_EARLYCON
scripts/config --enable CONFIG_VIRTIO
scripts/config --enable CONFIG_VIRTIO_MMIO
scripts/config --enable CONFIG_VIRTIO_BLK
scripts/config --enable CONFIG_VIRTIO_NET
scripts/config --enable CONFIG_VIRTIO_CONSOLE
scripts/config --enable CONFIG_HW_RANDOM_VIRTIO

# Arch Linux ARM root filesystem and common storage/networking features.
scripts/config --enable CONFIG_DEVTMPFS
scripts/config --enable CONFIG_DEVTMPFS_MOUNT
scripts/config --enable CONFIG_PROC_FS
scripts/config --enable CONFIG_SYSFS
scripts/config --enable CONFIG_TMPFS
scripts/config --enable CONFIG_EXT4_FS
scripts/config --enable CONFIG_FUSE_FS
scripts/config --enable CONFIG_OVERLAY_FS
scripts/config --enable CONFIG_VFAT_FS
scripts/config --enable CONFIG_INET
scripts/config --enable CONFIG_IPV6
scripts/config --enable CONFIG_PACKET
scripts/config --enable CONFIG_UNIX
scripts/config --enable CONFIG_TUN
scripts/config --enable CONFIG_VETH
scripts/config --enable CONFIG_BRIDGE
scripts/config --enable CONFIG_NETFILTER
scripts/config --enable CONFIG_NF_TABLES
scripts/config --enable CONFIG_IP_NF_IPTABLES
scripts/config --enable CONFIG_IP_NF_NAT

# Namespaces, cgroups, seccomp, and eBPF: enable real kernel facilities rather
# than faking container capabilities in userspace.
scripts/config --enable CONFIG_NAMESPACES
scripts/config --enable CONFIG_UTS_NS
scripts/config --enable CONFIG_IPC_NS
scripts/config --enable CONFIG_PID_NS
scripts/config --enable CONFIG_NET_NS
scripts/config --enable CONFIG_USER_NS
scripts/config --enable CONFIG_TIME_NS
scripts/config --enable CONFIG_CGROUPS
scripts/config --enable CONFIG_CGROUP_PIDS
scripts/config --enable CONFIG_CGROUP_FREEZER
scripts/config --enable CONFIG_CGROUP_CPUACCT
scripts/config --enable CONFIG_CGROUP_SCHED
scripts/config --enable CONFIG_CFS_BANDWIDTH
scripts/config --enable CONFIG_MEMCG
scripts/config --enable CONFIG_BLK_CGROUP
scripts/config --enable CONFIG_CGROUP_DEVICE
scripts/config --enable CONFIG_SECCOMP
scripts/config --enable CONFIG_SECCOMP_FILTER
scripts/config --enable CONFIG_BPF
scripts/config --enable CONFIG_BPF_SYSCALL
scripts/config --enable CONFIG_BPF_JIT
scripts/config --enable CONFIG_CHECKPOINT_RESTORE
scripts/config --enable CONFIG_FHANDLE
scripts/config --enable CONFIG_INOTIFY_USER
scripts/config --enable CONFIG_FANOTIFY
scripts/config --enable CONFIG_EVENTFD
scripts/config --enable CONFIG_SIGNALFD
scripts/config --enable CONFIG_TIMERFD

make olddefconfig

required_config=(
  CONFIG_MODULES CONFIG_BLK_DEV_INITRD CONFIG_IKCONFIG_PROC
  CONFIG_VIRTIO CONFIG_VIRTIO_MMIO CONFIG_VIRTIO_BLK CONFIG_VIRTIO_NET
  CONFIG_VIRTIO_CONSOLE CONFIG_SERIAL_AMBA_PL011_CONSOLE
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
