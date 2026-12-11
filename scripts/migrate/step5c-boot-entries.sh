#!/bin/bash
# Step 5.4 of docs/qnap-ts-877/boot-module-plan.md (NVRAM part): a UEFI entry for the boot module first,
# stick A second; delete the old entries. Owner's OK: 2026-12-11.
#   0005 OMV main (stale: grubx64 on stick A), 0003 OMV standby (stick B), 0009/0008 SanDisk, 0006/0007 Kingston legacy.
#   0001 (module legacy) and 0002 (EFI shell) are inactive and stay.
set -euo pipefail
W=/root/dom-boot-2026-12-11
exec > >(tee -a "$W/step5c.log") 2>&1
echo "== start $(date)"
DOM=$(lsblk -dnpo PATH,MODEL,SERIAL | awk '/USB DISK MODULE/ && $NF=="<DOM_SERIAL>"{print $1}')
[ -n "$DOM" ] || { echo "module not found"; exit 1; }
[ "$(lsblk -no LABEL "${DOM}1")" = REFIND_DOM ] || { echo "${DOM}1 is not REFIND_DOM: stop"; exit 1; }
efibootmgr -v > "$W/efibootmgr-v.before"
cat "$W/efibootmgr-v.before"
for n in 0005 0003 0009 0008 0006 0007; do
  grep -q "^Boot$n" "$W/efibootmgr-v.before" || { echo "Boot$n not found: stop (nothing changed)"; exit 1; }
done
grep -q "^Boot0000\* rEFInd stick A" "$W/efibootmgr-v.before" || { echo "Boot0000 is not stick A: stop"; exit 1; }

efibootmgr -c -d "$DOM" -p 1 -L "rEFInd module" -l '\EFI\BOOT\BOOTX64.EFI' > "$W/efibootmgr-c.txt"
# efibootmgr -c puts the new entry first in BootOrder
NEW=$(efibootmgr | awk -F'[ ,]' '/^BootOrder:/{print $2}')
efibootmgr | grep -q "^Boot$NEW\* rEFInd module" || { echo "could not find the new entry: stop"; efibootmgr; exit 1; }
echo "new entry: Boot$NEW"
for n in 0005 0003 0009 0008 0006 0007; do efibootmgr -q -B -b "$n"; done
efibootmgr -q -o "$NEW,0000,0001,0002"
efibootmgr -v | tee "$W/efibootmgr-v.after"
echo "== done $(date)"
