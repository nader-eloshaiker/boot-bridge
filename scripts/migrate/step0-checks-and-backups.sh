#!/bin/bash
# Step 0, second run (docs/qnap-ts-877/boot-module-plan.md). The first run stopped because QTS booted once from
# the module on 2026-12-07 (grubenv toggle + config partition mount). Decision: accept the module as it is.
#  a) image the module as it is now (read-only) = the new baseline for step 5.1; check the only change is the
#     known 5 bytes against the original image
#  b) OS image now (openmediavault-backup + the stick A ESP tar)
#  (c, the QTS image copy on the SanDisk, was dropped 2026-12-10: stick A gets it in step 3)
# Writes only: files under /root and the OS image on tank-bulk. Never the module, never a USB stick.
set -euo pipefail
W=/root/dom-boot-2026-12-10
mkdir -p "$W"
exec > >(tee -a "$W/step0b.log") 2>&1
echo "== start $(date)"
B=/root/qts-dom-backup
IMG=$B/qts-dom-2026-12-03.img
SHA=<QTS_IMG_SHA256>
NEW=$B/qts-dom-2026-12-10.img
SIZE=$(stat -c %s "$IMG")

# a) module image now (read-only)
DOM=$(lsblk -dnpo PATH,MODEL,SERIAL | awk '/USB DISK MODULE/ && $NF=="<DOM_SERIAL>"{print $1}')
[ -n "$DOM" ] || { echo "boot module not found"; exit 1; }
echo "module: $DOM"
head -c "$SIZE" "$DOM" > "$NEW"
NSHA=$(sha256sum "$NEW" | cut -d' ' -f1)
echo "$NSHA  qts-dom-2026-12-10.img" > "$NEW.sha256"
echo "new image: $NSHA"
[ "$(sha256sum "$IMG" | cut -d' ' -f1)" = "$SHA" ] || { echo "original image checksum wrong"; exit 1; }
N=$(cmp -l "$IMG" "$NEW" | wc -l || true)
echo "bytes that differ from the original: $N (expected 5)"
cmp -l "$IMG" "$NEW" || true
[ "$N" -le 8 ] || { echo "MORE CHANGES THAN KNOWN: stop"; exit 1; }
# a second read must give the same checksum (nothing is writing to the module)
[ "$(head -c "$SIZE" "$DOM" | sha256sum | cut -d' ' -f1)" = "$NSHA" ] && echo "second read matches" || { echo "second read differs"; exit 1; }

# b) OS image now
/usr/sbin/omv-backup
/usr/local/sbin/gears-esp-backup
ls -lt /tank-bulk/os-backup/omvbackup | head -4
ls -lt /tank-bulk/os-backup/stick-esp | head -3

echo "== done $(date)"
