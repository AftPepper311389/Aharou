# GPT Linux runtime architecture

## Non-negotiable kernel truthfulness

The Arch Linux ARM userspace must not claim that it is running a kernel that it did
not boot. A PRoot process shares the Android host kernel. Installing a kernel package
inside a PRoot rootfs only places files on disk; it does not boot that kernel and
must never change the kernel version shown by `uname -r`.

The requested Linux 7.4 runtime therefore requires a system-virtual-machine backend,
not a PRoot-only backend. The guest kernel must be booted by the VM and the guest
must report its own release from the running kernel. If VM startup is unavailable,
the app must report that honestly rather than silently falling back to PRoot while
claiming that Linux 7.4 is active.

## Kernel baseline

The ARM64 guest kernel is built from the upstream Linux 7.4 source archive for
QEMU's generic `virt` machine. The build enables and audits real kernel facilities
needed by a useful CLI development guest, including VirtIO block, network, console
and MMIO; ext4, FUSE, OverlayFS, tmpfs, procfs, sysfs and devtmpfs; IPv4/IPv6, TUN,
veth, bridge and netfilter; namespaces, cgroups, seccomp/filter, eBPF/JIT, modules
and module unloading.

The kernel artifact includes the bootable ARM64 Image, exact kernel configuration,
module tree, release string and SHA-256 checksums. The target release is
`7.4.0-gpt-vm`: the `-gpt-vm` suffix identifies this build and is supplied through
the kernel build's standard LOCALVERSION mechanism; it does not spoof the upstream
7.4 version.

## Arch Linux ARM guest image

The guest root filesystem is built from the official Arch Linux ARM generic AArch64
bootstrap archive. Its detached signature is verified against the Arch Linux ARM
release signing key before extraction. The resulting ext4 filesystem is converted
to a sparse qcow2 disk image for persistent use by the VM.

The guest's first-boot systemd service initializes the Arch Linux ARM pacman keyring,
generates SSH host keys, and installs the app-provided SSH public key delivered over
QEMU fw_cfg. SSH password authentication is disabled. The app must never embed a
fixed private key or shared default password.

## Runtime integration requirements

The VM integration must boot the guest kernel and Arch Linux ARM root filesystem as
a real VM; persist the guest disk in app-private storage; expose only explicit
user-approved shared folders; and route terminal, command, background terminal and
agent execution through the same guest. A failed VM startup must not fall back to
Android `/system/bin/sh`.

Kernel configuration does not guarantee hardware passthrough. The app must report
the actual guest `uname -r`, kernel config and available modules, and distinguish
kernel features from virtual devices actually exposed by QEMU.

## Release status

The Linux 7.4 kernel build and signed Arch Linux ARM disk-image build are CI
milestones. They do not prove that Android can boot the VM. QEMU Android packaging,
VM process lifecycle, SSH/terminal integration, workspace file access, persistence
and device validation remain separate implementation steps.
