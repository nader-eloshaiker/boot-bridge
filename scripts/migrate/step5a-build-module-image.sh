#!/bin/bash
# Step 5.1-5.2 of docs/qnap-ts-877/boot-module-plan.md.
#   5.1 Read the whole boot module and compare it with the image from step 0 (qts-dom-2026-12-10.img).
#   5.2 Build the rEFInd module image as a file, the full size of the module: zeros, a new MBR, one FAT32
#       partition of 256 MiB (type ef, label REFIND_DOM) with the same files as stick A's REFIND_A.
#       Copy it, with a .sha256, to stick A's MODULE_IMG partition and check it there.
# Writes: a file in /root, stick A's MODULE_IMG partition (adds two files). Never writes to the module: it is
# set read-only at block level for the whole run.
set -euo pipefail
W=/root/dom-boot-2026-12-11
mkdir -p "$W"
exec > >(tee -a "$W/step5a.log") 2>&1
echo "== start $(date)"

A=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<STICK_A_SERIAL>"{print $1}')
DOM=$(lsblk -dnpo PATH,MODEL,SERIAL | awk '/USB DISK MODULE/ && $NF=="<DOM_SERIAL>"{print $1}')
QTS10=/root/qts-dom-backup/qts-dom-2026-12-10.img
QTS10_SHA=<QTS_IMG_20261210_SHA256>
NAME=refind-dom-2026-12-11.img
IMG=$W/$NAME
[ -n "$A" ] && [ -n "$DOM" ] || { echo "stick A or module not found"; exit 1; }
echo "stick A: $A   module: $DOM"
for p in $(lsblk -nrpo PATH "$A" "$DOM"); do
  if findmnt -rn -S "$p" >/dev/null; then echo "$p is mounted: stop"; exit 1; fi
done
[ ! -e "$IMG" ] || { echo "$IMG exists already: stop"; exit 1; }

RO_BEFORE=$(blockdev --getro "$DOM")
LOOP=""
cleanup() {
  set +e
  mountpoint -q /mnt/refind-dom && umount /mnt/refind-dom
  mountpoint -q /mnt/refind-a && umount /mnt/refind-a
  mountpoint -q /mnt/module-img && umount /mnt/module-img
  [ -n "$LOOP" ] && losetup -d "$LOOP"
  [ "$RO_BEFORE" = 0 ] && blockdev --setrw "$DOM"
  echo "module read-only: $(blockdev --getro "$DOM") (as before: $RO_BEFORE)"
}
trap cleanup EXIT
blockdev --setro "$DOM"
echo "module read-only: $(blockdev --getro "$DOM")"

SIZE=$(blockdev --getsize64 "$DOM")
echo "module size: $SIZE bytes"
[ "$SIZE" = "$(stat -c %s "$QTS10")" ] || { echo "module size differs from $QTS10"; exit 1; }
FREE=$(df --output=avail -B1 "$W" | tail -1)
[ "$FREE" -gt $((SIZE + 1024 ** 3)) ] || { echo "not enough space in $W"; exit 1; }

# 5.1 the module as it is
echo "-- 5.1 reading the module"
GOT=$(dd if="$DOM" bs=4M iflag=direct status=none | sha256sum | cut -d' ' -f1)
echo "module sha256: $GOT"
if [ "$GOT" = "$QTS10_SHA" ]; then
  echo "5.1: the module is identical to qts-dom-2026-12-10.img"
else
  echo "5.1: the module DIFFERS from qts-dom-2026-12-10.img: stop (nothing built)"
  exit 1
fi

# 5.2 the rEFInd module image
echo "-- 5.2 building $IMG"
dd if=/dev/zero of="$IMG" bs=4M count=$((SIZE / 4194304)) status=none
REST=$((SIZE % 4194304))
[ "$REST" = 0 ] || dd if=/dev/zero bs=1 count="$REST" status=none >> "$IMG"
[ "$(stat -c %s "$IMG")" = "$SIZE" ] || { echo "image size wrong"; exit 1; }
LOOP=$(losetup -fP --show "$IMG")
printf 'label: dos\nstart=2048, size=524288, type=ef\n' | sfdisk "$LOOP"
udevadm settle
sfdisk -d "$LOOP"
mkfs.vfat -F 32 -n REFIND_DOM "${LOOP}p1"

mkdir -p /mnt/refind-a /mnt/refind-dom
mount -o ro "${A}1" /mnt/refind-a
mount "${LOOP}p1" /mnt/refind-dom
cp -r /mnt/refind-a/EFI /mnt/refind-dom/
sync; umount /mnt/refind-dom
mount -o ro "${LOOP}p1" /mnt/refind-dom
(cd /mnt/refind-a && find . -type f -exec sha256sum {} +) | sort -k2 > "$W/refind-a.files"
(cd /mnt/refind-dom && find . -type f -exec sha256sum {} +) | sort -k2 > "$W/refind-dom.files"
diff "$W/refind-a.files" "$W/refind-dom.files" && echo "REFIND_DOM: same files as REFIND_A ($(wc -l < "$W/refind-dom.files") files)"
grep -vE '^\s*#|^\s*$' /mnt/refind-dom/EFI/BOOT/refind.conf
df -h /mnt/refind-dom
umount /mnt/refind-dom /mnt/refind-a
losetup -d "$LOOP"; LOOP=""

ISHA=$(sha256sum "$IMG" | cut -d' ' -f1)
echo "$ISHA  $NAME" > "$IMG.sha256"
echo "image sha256: $ISHA"

# copy to stick A's MODULE_IMG
echo "-- copy to stick A MODULE_IMG"
mkdir -p /mnt/module-img
mount "${A}2" /mnt/module-img
SFREE=$(df --output=avail -B1 /mnt/module-img | tail -1)
[ "$SFREE" -gt $((SIZE + 1024 ** 3)) ] || { echo "not enough space on MODULE_IMG"; exit 1; }
cp "$IMG" "$IMG.sha256" /mnt/module-img/
sync; umount /mnt/module-img; echo 3 > /proc/sys/vm/drop_caches
mount -o ro "${A}2" /mnt/module-img
(cd /mnt/module-img && sha256sum -c "$NAME.sha256" && sha256sum -c qts-dom-2026-12-03.img.sha256)
ls -l /mnt/module-img
umount /mnt/module-img; rmdir /mnt/module-img /mnt/refind-a /mnt/refind-dom
echo "== done $(date)"
