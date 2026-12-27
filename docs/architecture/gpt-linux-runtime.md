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
needed by a useful CLI development guest, including:

- VirtIO block, network, console and MMIO transports.
- ext4, FUSE, OverlayFS, tmpfs, procfs, sysfs and devtmpfs.
- IPv4/IPv6, TUN, veth, bridge and netfilter.
- UTS, IPC, PID, network, user and time namespaces.
- cgroups, seccomp/filter and eBPF/JIT.
- Kernel modules and module unloading.

The build artifact includes the bootable ARM64 Image, exact kernel configuration,
module tree, release string and SHA-256 checksums. A CI pass proves compilation and
configuration only; it does not prove that the Android app can boot the VM or that
all hardware-specific guest devices are supported.

## Runtime integration requirements

The VM integration must:

1. Boot the guest kernel and an Arch Linux ARM AArch64 root filesystem as a real VM.
2. Keep the guest disk in app-private persistent storage so pacman-installed packages
   survive terminal exit, process death and device reboot.
3. Expose only explicit user-approved shared folders. Never bind Android system,
   vendor, data-private or APEX directories into the guest.
4. Route terminal, command, background terminal and agent execution through the same
   guest runtime. A failed guest startup must not fall back to Android
   `/system/bin/sh`.
5. Distinguish guest kernel capabilities from host hardware passthrough. A feature
   present in the kernel configuration is not necessarily usable if the virtual
   machine does not expose the corresponding device.
6. Report the actual guest `uname -r`, kernel config and available modules. Do not
   synthesize version strings or capability claims.

## Release status

This document records the architecture contract. The kernel build workflow creates
a kernel artifact; VM boot, Android integration, guest image creation and device
validation remain separate implementation and verification steps.
