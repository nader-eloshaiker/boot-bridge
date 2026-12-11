#!/bin/bash
# Test 3: add EDK2's AHCI drivers to rEFInd on the DOMTEST stick. rEFInd loads every driver in
# drivers_x64, then connects them; the M.2's ext4 root should then show /domtest's kernel.
set -euo pipefail
W=/root/dom-boot-test-2026-12-09
exec > >(tee -a "$W/ahci.log") 2>&1
echo "== start $(date)"
O=$W/edk2-out
for f in AtaAtapiPassThruDxe.efi AtaBusDxe.efi; do [ -s "$O/$f" ] || { echo "missing $O/$f"; exit 1; }; done
(cd "$O" && sha256sum -c SHA256SUMS)

DEV=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<TEST_STICK_SERIAL>"{print $1}')
[ -n "$DEV" ] || { echo "test stick not found"; exit 1; }
P1=${DEV}1
[ "$(blkid -s LABEL -o value "$P1")" = DOMTEST ] || { echo "$P1 is not DOMTEST"; exit 1; }
if findmnt -rno SOURCE | grep -q "^$DEV"; then echo "$DEV is mounted"; exit 1; fi
echo "standby root label: $(blkid -s LABEL -o value /dev/disk/by-uuid/<STANDBY_ROOT_UUID> || echo none)"

M=/mnt/domtest; mkdir -p "$M"; mount "$P1" "$M"
[ -f "$M/EFI/BOOT/refind.log" ] && mv "$M/EFI/BOOT/refind.log" "$M/EFI/BOOT/refind.log.prev"
cp "$O/AtaAtapiPassThruDxe.efi" "$O/AtaBusDxe.efi" "$M/EFI/BOOT/drivers_x64/"
C=$M/EFI/BOOT/refind.conf
sed -i 's/^timeout .*/timeout 0/' "$C"
SB=$(blkid -s LABEL -o value /dev/disk/by-uuid/<STANDBY_ROOT_UUID> || true)
sed -i "s/^dont_scan_volumes .*/dont_scan_volumes \"OMV_EFI\",\"STANDBY_EFI\",\"omv-boot\",\"omv-standby-boot\"${SB:+,\"$SB\"}/" "$C"
cat "$C"
ls -l "$M/EFI/BOOT/drivers_x64/"
sync; umount "$M"; rmdir "$M"
echo "== done $(date)"
