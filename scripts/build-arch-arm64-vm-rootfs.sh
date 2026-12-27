#!/usr/bin/env bash
set -euo pipefail

ARCH_ARM_KEY="68B3537F39A313B3E574D06777193F152BDBE6A6"
ROOTFS_URL="http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz"
WORK_ROOT="${RUNNER_TEMP:-/tmp}/gpt-arch-rootfs"
OUT_DIR="${1:-${PWD}/dist/archlinuxarm-aarch64-vm}"

mkdir -p "$WORK_ROOT" "$OUT_DIR"
cd "$WORK_ROOT"
TARBALL="ArchLinuxARM-aarch64-latest.tar.gz"

curl --fail --location --retry 3 --retry-delay 2 "$ROOTFS_URL" -o "$TARBALL"
curl --fail --location --retry 3 --retry-delay 2 "${ROOTFS_URL}.sig" -o "${TARBALL}.sig"

export GNUPGHOME="$WORK_ROOT/gnupg"
mkdir -m 700 -p "$GNUPGHOME"
gpg --batch --keyserver hkps://keyserver.ubuntu.com --recv-keys "$ARCH_ARM_KEY"
gpg --batch --verify "${TARBALL}.sig" "$TARBALL"

RAW="$WORK_ROOT/archlinuxarm-aarch64.raw"
QCOW="$OUT_DIR/archlinuxarm-aarch64-gpt-vm.qcow2"
ROOTFS="$WORK_ROOT/mount"
truncate -s 8G "$RAW"
mkfs.ext4 -F -L GPTROOT "$RAW"
mkdir -p "$ROOTFS"
mount -o loop "$RAW" "$ROOTFS"
cleanup() {
  if mountpoint -q "$ROOTFS"; then
    umount "$ROOTFS"
  fi
}
trap cleanup EXIT

# Extract directly into ext4 as root and preserve ownership, ACLs and xattrs.
bsdtar --xattrs --acls -xpf "$TARBALL" -C "$ROOTFS"
test -x "$ROOTFS/usr/bin/pacman"
test -f "$ROOTFS/etc/pacman.conf"
test -f "$ROOTFS/usr/lib/systemd/system/sshd.service"

printf 'gpt-arch-vm\n' > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/fstab" <<'EOF'
LABEL=GPTROOT / ext4 defaults 0 1
EOF

install -d -m 0755 "$ROOTFS/usr/local/lib/gpt-vm"
cat > "$ROOTFS/usr/local/lib/gpt-vm/firstboot.sh" <<'EOF'
#!/bin/bash
set -euo pipefail
MARKER=/var/lib/gpt-vm/firstboot.done
[[ -e "$MARKER" ]] && exit 0
FWCFG=/sys/firmware/qemu_fw_cfg/by_name/opt/gpt/ssh_pubkey/raw
if [[ -r "$FWCFG" ]]; then
  install -d -m 0700 /root/.ssh
  install -m 0600 "$FWCFG" /root/.ssh/authorized_keys
else
  echo "GPT VM: host SSH public key was not supplied through fw_cfg" >&2
fi
ssh-keygen -A
install -d -m 0755 /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/90-gpt-vm.conf <<'SSH'
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
SSH
pacman-key --init
pacman-key --populate archlinuxarm
install -d -m 0755 /var/lib/gpt-vm
touch "$MARKER"
systemctl enable sshd.service
EOF
chmod 0755 "$ROOTFS/usr/local/lib/gpt-vm/firstboot.sh"

cat > "$ROOTFS/etc/systemd/system/gpt-vm-firstboot.service" <<'EOF'
[Unit]
Description=GPT Arch Linux ARM first-boot initialization
After=local-fs.target systemd-random-seed.service
Before=sshd.service
[Service]
Type=oneshot
ExecStart=/usr/local/lib/gpt-vm/firstboot.sh
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
EOF
install -d -m 0755 "$ROOTFS/etc/systemd/system/multi-user.target.wants"
ln -sfn /etc/systemd/system/gpt-vm-firstboot.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/gpt-vm-firstboot.service"

sync
umount "$ROOTFS"
trap - EXIT
e2fsck -fn "$RAW"
qemu-img convert -f raw -O qcow2 -c "$RAW" "$QCOW"

printf '%s\n' "Arch Linux ARM AArch64 rootfs (official signed bootstrap)" > "$OUT_DIR/rootfs-origin.txt"
sha256sum "$QCOW" > "$OUT_DIR/SHA256SUMS"
du -h "$QCOW"
echo "Created signed-source Arch Linux ARM VM disk image: $QCOW"
