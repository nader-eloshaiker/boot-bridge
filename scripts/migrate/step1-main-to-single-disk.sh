#!/bin/bash
# Step 1 of docs/qnap-ts-877/boot-module-plan.md: main M.2 (sdc) to the one-disk layout.
#   sdc1 swap 23.6 GB  ->  sdc1 ESP 512 MiB (FAT32, OMV_EFI) + sdc3 swap (rest). sdc2 (root) doesn't move.
#   /boot moves from stick A onto the root; fstab + RESUME updated; GRUB installed on the new ESP, no NVRAM.
# Stick A is NOT changed: its GRUB + old /boot stay as the way back (firmware entry 0005).
set -euo pipefail
W=/root/dom-boot-2026-12-10
mkdir -p "$W"
exec > >(tee -a "$W/step1.log") 2>&1
echo "== start $(date)"

ROOT_UUID=<ROOT_UUID>
OLD_SWAP=<MAIN_SWAP_UUID>
OLD_BOOT=<STICKA_BOOT_UUID>
OLD_ESP=<STICKA_ESP_UUID>
D=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<MAIN_M2_SERIAL>"{print $1}')
[ -n "$D" ] || { echo "main M.2 not found"; exit 1; }
[ "$(findmnt -no SOURCE /)" = "${D}2" ] || { echo "/ is not ${D}2"; exit 1; }
[ "$(blkid -s UUID -o value "${D}1")" = "$OLD_SWAP" ] || { echo "${D}1 is not the expected swap"; exit 1; }
[ "$(findmnt -no UUID /boot)" = "$OLD_BOOT" ] || { echo "/boot is not stick A"; exit 1; }
[ "$(findmnt -no UUID /boot/efi)" = "$OLD_ESP" ] || { echo "/boot/efi is not stick A"; exit 1; }
[ "$(sfdisk -d "$D" | grep -c '^/dev/')" = 2 ] || { echo "unexpected partition count"; exit 1; }
echo "main M.2: $D"

# backups
cp /etc/fstab "$W/fstab.before"
cp /etc/initramfs-tools/conf.d/resume "$W/resume.before"
cp /etc/default/grub "$W/default-grub.before"
sfdisk -d "$D" > "$W/sdc.sfdisk.before"
tar -C / --one-file-system -czf "$W/boot-stickA.tgz" boot
tar -C /boot/efi -czf "$W/esp-stickA.tgz" .
ls -l "$W"

# 1. swap -> ESP + swap
swapoff "${D}1"
sfdisk --no-reread --delete "$D" 1
echo "2048,1048576,U" | sfdisk --no-reread --no-tell-kernel -N 1 "$D"
echo "1050624,48418816,S" | sfdisk --no-reread --no-tell-kernel -N 3 "$D"
# Remove the old partition 1 from the kernel. On gears a quiet `partx -d ... || true` failed here (udev was still
# busy with the old swap), and the `partx -a` below then stopped the script. Settle first and fail loudly.
udevadm settle
partx -d --nr 1 "$D"
partx -a --nr 1 "$D"; partx -a --nr 3 "$D"
udevadm settle
sfdisk -d "$D"
wipefs -a "${D}1" "${D}3"
mkfs.vfat -F 32 -n OMV_EFI "${D}1"
mkswap -L omv-swap "${D}3"
NEW_ESP=$(blkid -s UUID -o value "${D}1")
NEW_SWAP=$(blkid -s UUID -o value "${D}3")
echo "new ESP $NEW_ESP  new swap $NEW_SWAP"
[ -n "$NEW_ESP" ] && [ -n "$NEW_SWAP" ]

# 2. /boot onto the root (the directory under the mount point)
R=/mnt/rootfs; mkdir -p "$R"; mount --bind / "$R"
[ -z "$(ls -A "$R/boot" 2>/dev/null)" ] || { echo "root's /boot directory is not empty: stop"; ls -A "$R/boot"; umount "$R"; exit 1; }
tar -C /boot --one-file-system --exclude=./lost+found -cf - . | tar -C "$R/boot" -xpf -
mkdir -p "$R/boot/efi"
umount "$R"; rmdir "$R"

sed -i \
  -e "\#^UUID=$OLD_BOOT[[:space:]]#d" \
  -e "s#^UUID=$OLD_ESP[[:space:]]#UUID=$NEW_ESP #" \
  -e "s#^UUID=$OLD_SWAP[[:space:]]#UUID=$NEW_SWAP #" /etc/fstab
grep -vE '^#|^$' /etc/fstab | grep -E "[[:space:]](/|/boot|/boot/efi|none)[[:space:]]"
echo "RESUME=UUID=$NEW_SWAP" > /etc/initramfs-tools/conf.d/resume
systemctl daemon-reload

umount /boot/efi
umount /boot
mount /boot/efi
swapon -a
findmnt /boot/efi; swapon --show
[ "$(findmnt -no SOURCE --target /boot)" = "${D}2" ] || { echo "/boot is not on the root"; exit 1; }

# 3. initramfs (new RESUME) and GRUB on the new ESP
update-initramfs -u -k all
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=debian \
  --force-extra-removable --no-nvram
update-grub
find /boot/efi -type f | sort
grep -c "$ROOT_UUID" /boot/grub/grub.cfg
grep -E "^\s*search" /boot/grub/grub.cfg | sort -u | head -5
efibootmgr | head -3 || true   # head closes the pipe early (exit 141 with pipefail)
echo "== done $(date)"
