#!/bin/bash
# Test 4 (design B): rEFInd loads the EDK2 AHCI drivers, then starts a GRUB. GRUB must find the M.2
# through UEFI (the drivers' BlockIo), not through its own slow ahci module. Writes only to the
# DOMTEST stick. Log: /root/dom-boot-test-2026-12-09/grubchain.log
set -euo pipefail
W=/root/dom-boot-test-2026-12-09
exec > >(tee -a "$W/grubchain.log") 2>&1
echo "== start $(date)"
DEV=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<TEST_STICK_SERIAL>"{print $1}')
[ -n "$DEV" ] || { echo "test stick not found"; exit 1; }
P1=${DEV}1
[ "$(blkid -s LABEL -o value "$P1")" = DOMTEST ] || { echo "$P1 is not DOMTEST"; exit 1; }
if findmnt -rno SOURCE | grep -q "^$DEV"; then echo "$DEV is mounted"; exit 1; fi
ROOT_UUID=<ROOT_UUID>
KVER=$(cat /domtest/VERSION)
[ -f "/domtest/vmlinuz-$KVER" ] && [ -f "/domtest/initrd.img-$KVER" ] || { echo "kernel copy missing"; exit 1; }

CFG=$W/grub-chain.cfg
cat > "$CFG" <<EOF
terminal_output console
insmod part_msdos
insmod part_gpt
insmod fat
insmod ext2
set timeout=10
set default=0
menuentry "B1  Boot OMV main from the M.2 through UEFI disks (marker domtest-grubchain)" {
  echo "searching for the M.2 root through UEFI disks (no GRUB ahci)..."
  search --no-floppy --fs-uuid --set=root $ROOT_UUID
  echo "root=\$root"
  linux /domtest/vmlinuz-$KVER root=UUID=$ROOT_UUID ro quiet bootmarker=domtest-grubchain
  initrd /domtest/initrd.img-$KVER
}
menuentry "B2  List disks GRUB sees through UEFI" {
  ls
  echo "Press Esc to go back."
  sleep --interruptible 120
}
menuentry "Reboot" { reboot }
EOF

M=/mnt/domtest; mkdir -p "$M"; mount "$P1" "$M"
[ -f "$M/EFI/BOOT/refind.log" ] && mv -f "$M/EFI/BOOT/refind.log" "$M/EFI/BOOT/refind.log.prev"
mkdir -p "$M/EFI/grubtest"
grub-mkstandalone -O x86_64-efi -o "$M/EFI/grubtest/grubx64.efi" "boot/grub/grub.cfg=$CFG"
cp "$CFG" "$M/EFI/grubtest/grub-chain.cfg.txt"
sync
ls -lR "$M/EFI/grubtest" "$M/EFI/BOOT/drivers_x64"
umount "$M"; rmdir "$M"
echo "== done $(date)"
