#!/bin/bash
# Read rEFInd's log from the test stick, then set "timeout 0" (wait for a key) in refind.conf.
set -euo pipefail
W=/root/dom-boot-test-2026-12-09
DEV=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<TEST_STICK_SERIAL>"{print $1}')
P1=${DEV}1
[ "$(blkid -s LABEL -o value "$P1")" = DOMTEST ] || { echo "DOMTEST not found"; exit 1; }
M=/mnt/domtest; mkdir -p "$M"; mount "$P1" "$M"
cp "$M/EFI/BOOT/refind.log" "$W/refind-boot1.log" 2>/dev/null || echo "no refind.log on the stick"
sed -i 's/^timeout -1$/timeout 0/' "$M/EFI/BOOT/refind.conf"
# hide stick A and stick B (ESP and /boot) so rEFInd can't offer or start them
grep -q '^dont_scan_volumes' "$M/EFI/BOOT/refind.conf" || echo 'dont_scan_volumes "OMV_EFI","STANDBY_EFI","omv-boot","omv-standby-boot"' >> "$M/EFI/BOOT/refind.conf"
cat "$M/EFI/BOOT/refind.conf"
ls -l "$M/EFI/BOOT/"
grep -n '^timeout' "$M/EFI/BOOT/refind.conf"
sync; umount "$M"; rmdir "$M"
[ -f "$W/refind-boot1.log" ] && { wc -l "$W/refind-boot1.log"; grep -aiE "volume|scan|driver|connect|vmlinuz|domtest|ext4|shell" "$W/refind-boot1.log" | head -80; }
