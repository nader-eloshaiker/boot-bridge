#!/bin/bash
# Step 5.3 of docs/qnap-ts-877/boot-module-plan.md: write the rEFInd module image to the boot module with the
# menu script on stick A's MODULE_IMG (read-only mount). Menu input: 1 show, 2 write image 2
# (refind-dom-2026-12-11.img; the list is sorted: qts-dom-... = 1, refind-dom-... = 2), WRITE, 1 show, q.
# Run as a systemd unit, so an SSH drop can't stop the dd. Owner's explicit OK: 2026-12-11.
set -euo pipefail
W=/root/dom-boot-2026-12-11
exec > >(tee -a "$W/step5b.log") 2>&1
echo "== start $(date)"
A=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<STICK_A_SERIAL>"{print $1}')
[ -n "$A" ] || { echo "stick A not found"; exit 1; }
M=/mnt/module-img; mkdir -p "$M"
mount -o ro "${A}2" "$M"
trap 'cd /; umount "$M"; rmdir "$M"' EXIT
ls -1 "$M"/*.img
[ "$(ls -1 "$M"/*.img | sed -n 2p)" = "$M/refind-dom-2026-12-11.img" ] || { echo "image 2 is not the rEFInd image: stop"; exit 1; }
cd "$M"
printf '1\n2\n2\nWRITE\n1\nq\n' | bash module-image.sh
echo "menu script exit: $?"
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTUUID "$(lsblk -dnpo PATH,MODEL,SERIAL | awk '/USB DISK MODULE/ && $NF=="<DOM_SERIAL>"{print $1}')"
echo "== done $(date)"
