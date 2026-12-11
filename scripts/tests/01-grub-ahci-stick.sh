#!/bin/bash
# Build the TS-877 boot-module test stick on the SanDisk Ultra Fit (serial <TEST_STICK_SERIAL>).
# Writes only to that stick, plus a copy of the running kernel/initrd into /domtest on the M.2 root.
# Log: /root/dom-boot-test-2026-12-09/mkstick.log
set -euo pipefail
W=/root/dom-boot-test-2026-12-09
exec > >(tee -a "$W/mkstick.log") 2>&1
echo "== start $(date)"

SERIAL=<TEST_STICK_SERIAL>
DEV=$(lsblk -dnpo PATH,SERIAL | awk -v s="$SERIAL" '$2==s{print $1}')
[ -n "$DEV" ] || { echo "test stick not found"; exit 1; }
[ "$(lsblk -dno TRAN "$DEV")" = usb ] || { echo "$DEV is not USB"; exit 1; }
[ "$(lsblk -dno MODEL "$DEV" | xargs)" = "Ultra Fit" ] || { echo "$DEV model mismatch"; exit 1; }
if findmnt -rno SOURCE | grep -q "^$DEV"; then echo "$DEV is mounted"; exit 1; fi
echo "test stick: $DEV"

ROOT_UUID=$(findmnt -no UUID /)
ESPA_UUID=$(findmnt -no UUID /boot/efi)
KVER=$(uname -r)
echo "root $ROOT_UUID  stickA-ESP $ESPA_UUID  kernel $KVER"
[ "$ROOT_UUID" = <ROOT_UUID> ] || { echo "unexpected root UUID"; exit 1; }

# 1. Packages: full UEFI shell (has connect/map/drivers); GRUB EFI modules are already installed
apt-get install -y efi-shell-x64 >/dev/null
SHELL_EFI=$(dpkg -L efi-shell-x64 | grep -iE 'shellx64\.efi$|shell\.efi$' | head -1)
[ -f "$SHELL_EFI" ] || { echo "UEFI shell file not found"; dpkg -L efi-shell-x64; exit 1; }
[ -d /usr/lib/grub/x86_64-efi ] || { echo "GRUB x86_64-efi modules missing"; exit 1; }
echo "shell: $SHELL_EFI"

# 2. Kernel + initrd copy on the M.2 root, for the GRUB-AHCI boot test
mkdir -p /domtest
cp /boot/vmlinuz-"$KVER" /domtest/vmlinuz
cp /boot/initrd.img-"$KVER" /domtest/initrd.img
echo "$KVER" > /domtest/VERSION
sync

# 3. Partition and format the test stick: MBR, one 512 MiB FAT32 ESP
wipefs -a "$DEV"
printf 'label: dos\nsize=1048576, type=ef\n' | sfdisk --wipe always "$DEV"
udevadm settle
P1=${DEV}1
mkfs.vfat -F 32 -n DOMTEST "$P1"

# 4. GRUB config, built into the .efi (nothing on the stick is written at boot)
CFG=$W/grub-domtest.cfg
cat > "$CFG" <<EOF
terminal_output console
insmod part_msdos
insmod fat
insmod ext2
insmod search_fs_uuid
set timeout=30
set default=0

menuentry "0  Normal boot: OMV main from stick A (default after 30 s)" {
  search --no-floppy --fs-uuid --set=root $ESPA_UUID
  chainloader /EFI/debian/grubx64.efi
}
menuentry "1  Firmware check: UEFI shell (run: drivers, connect -r, map -r)" {
  search --no-floppy --label --set=root DOMTEST
  chainloader /EFI/tools/shellx64.efi
}
menuentry "2  GRUB AHCI: list disks" {
  insmod ahci
  ls
  echo
  search --no-floppy --fs-uuid --set=m2 $ROOT_UUID
  echo "M.2 root found at: \$m2"
  echo "Press Esc to go back."
  sleep --interruptible 600
}
menuentry "3  Boot OMV from the M.2 through GRUB AHCI (marker domtest)" {
  insmod ahci
  insmod gzio
  search --no-floppy --fs-uuid --set=root $ROOT_UUID
  echo "root=\$root"
  linux /domtest/vmlinuz root=UUID=$ROOT_UUID ro quiet bootmarker=domtest-ahci
  initrd /domtest/initrd.img
}
menuentry "Firmware setup" { fwsetup }
menuentry "Reboot" { reboot }
EOF

# 5. Standalone GRUB (config and modules inside the .efi) at the fallback path, plus the shell
M=/mnt/domtest
mkdir -p "$M"
mount "$P1" "$M"
mkdir -p "$M/EFI/BOOT" "$M/EFI/tools"
grub-mkstandalone -O x86_64-efi -o "$M/EFI/BOOT/BOOTX64.EFI" \
  --modules="part_msdos part_gpt fat ext2 search search_fs_uuid search_label chain linux gzio ahci ls echo sleep reboot efifwsetup normal configfile" \
  "boot/grub/grub.cfg=$CFG"
cp "$SHELL_EFI" "$M/EFI/tools/shellx64.efi"
cp "$CFG" "$M/grub-domtest.cfg.txt"   # readable copy only; GRUB uses the built-in one
sync
find "$M" -type f -exec ls -l {} \;
umount "$M"; rmdir "$M"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$DEV"
echo "== done $(date)"
