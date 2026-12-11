#!/bin/bash
# Step 3 of docs/qnap-ts-877/boot-module-plan.md: stick A becomes the backup rEFInd stick + module image store.
#   p1 FAT32 512 MiB, type ef, label REFIND_A:  \EFI\BOOT\ = rEFInd (BOOTX64.EFI, icons) + v2 SATA drivers + refind.conf
#   p2 exFAT, rest of the stick, label MODULE_IMG: qts-dom-2026-12-03.img (+ .sha256), module-image.sh, README.txt
# Then: the menu script is tested with DRY_RUN=1 while the module is set read-only at block level, and stick A
# gets a firmware entry (first in BootOrder). Old entries stay until step 5.4.
# Writes: stick A (all of it), NVRAM (one new boot entry). Reads: the module (never written; setro during the test).
set -euo pipefail
W=/root/dom-boot-2026-12-10
S=$W/step3                       # uploaded: refind.conf, module-image.sh, README.txt
exec > >(tee -a "$W/step3.log") 2>&1
echo "== start $(date)"

A=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<STICK_A_SERIAL>"{print $1}')
T=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<TEST_STICK_SERIAL>"{print $1}')
DOM=$(lsblk -dnpo PATH,MODEL,SERIAL | awk '/USB DISK MODULE/ && $NF=="<DOM_SERIAL>"{print $1}')
QTS=/root/qts-dom-backup/qts-dom-2026-12-03.img
QTS_SHA=<QTS_IMG_SHA256>
DRV=$W/edk2-v2/out
[ -n "$A" ] && [ -n "$T" ] && [ -n "$DOM" ] || { echo "stick A, SanDisk or module not found"; exit 1; }
echo "stick A: $A   SanDisk: $T   module: $DOM"
for p in $(lsblk -nrpo PATH "$A"); do
  if findmnt -rn -S "$p" >/dev/null; then echo "$p is mounted: stop"; exit 1; fi
done
[ "$(findmnt -no SOURCE /boot/efi)" != "${A}1" ] || { echo "/boot/efi is still stick A"; exit 1; }
[ "$(blockdev --getsize64 "$A")" -gt $((100 * 1000 ** 3)) ] || { echo "stick A is smaller than expected"; exit 1; }
for f in refind.conf module-image.sh README.txt; do [ -s "$S/$f" ] || { echo "missing $S/$f"; exit 1; }; done
(cd "$DRV" && sha256sum -c SHA256SUMS)
[ "$(sha256sum "$QTS" | cut -d' ' -f1)" = "$QTS_SHA" ] || { echo "QTS image checksum wrong"; exit 1; }

# 0. backup of stick A as it is (table + both partitions: the first 2600 MiB), and its old MBR signature
sfdisk -d "$A" | tee "$W/stickA.sfdisk.before"
SIG=$(sfdisk -d "$A" | awk '/^label-id:/{print $2}')
echo "old MBR signature: $SIG (kept, so old firmware entries for this stick don't point at a different disk)"
dd if="$A" of="$W/stickA-first2600M.img" bs=4M count=650 status=none
sha256sum "$W/stickA-first2600M.img" | tee "$W/stickA-first2600M.img.sha256"

# 1. rEFInd files from the tested SanDisk (read-only), drivers from the v2 build
TM=/mnt/sandisk-ro; mkdir -p "$TM"; mount -o ro "${T}1" "$TM"
STAGE=$W/step3/refind-a; rm -rf "$STAGE"; mkdir -p "$STAGE/EFI/BOOT/drivers_x64"
cp "$TM/EFI/BOOT/BOOTX64.EFI" "$STAGE/EFI/BOOT/"
cp -r "$TM/EFI/BOOT/icons" "$STAGE/EFI/BOOT/"
umount "$TM"; rmdir "$TM"
cp "$DRV/AtaAtapiPassThruDxe.efi" "$DRV/AtaBusDxe.efi" "$STAGE/EFI/BOOT/drivers_x64/"
cp "$S/refind.conf" "$STAGE/EFI/BOOT/refind.conf"
echo "rEFInd binary: $(sha256sum "$STAGE/EFI/BOOT/BOOTX64.EFI" | cut -d' ' -f1)"
PKG=$(find /root/dom-boot-test-2026-12-09/refind-pkg -name refind_x64.efi | head -1)
[ -n "$PKG" ] && echo "package's refind_x64.efi: $(sha256sum "$PKG" | cut -d' ' -f1)"

# 2. new table (keeps the MBR signature), file systems
wipefs -a "${A}"[0-9]* 2>/dev/null || true
wipefs -a "$A"
dd if=/dev/zero of="$A" bs=1M count=1 conv=fsync status=none
printf 'label: dos\nlabel-id: %s\nstart=2048, size=1048576, type=ef\nstart=1050624, type=7\n' "$SIG" | sfdisk "$A"
udevadm settle
sfdisk -d "$A"
mkfs.vfat -F 32 -n REFIND_A "${A}1"
mkfs.exfat -L MODULE_IMG "${A}2"
udevadm settle

# 3. fill both partitions
M1=/mnt/refind-a; M2=/mnt/module-img; mkdir -p "$M1" "$M2"
mount "${A}1" "$M1"; mount "${A}2" "$M2"
cp -r "$STAGE/EFI" "$M1/"
cp "$QTS" "$M2/"
echo "$QTS_SHA  qts-dom-2026-12-03.img" > "$M2/qts-dom-2026-12-03.img.sha256"
cp "$S/module-image.sh" "$S/README.txt" "$M2/"
sync; umount "$M1" "$M2"; echo 3 > /proc/sys/vm/drop_caches

# 4. read back from the stick
mount -o ro "${A}1" "$M1"; mount -o ro "${A}2" "$M2"
(cd "$STAGE" && find EFI -type f -exec sha256sum {} +) | sort -k2 > "$W/step3/p1.want"
(cd "$M1" && find EFI -type f -exec sha256sum {} +) | sort -k2 > "$W/step3/p1.got"
diff "$W/step3/p1.want" "$W/step3/p1.got" && echo "REFIND_A: all files match"
(cd "$M2" && sha256sum -c qts-dom-2026-12-03.img.sha256)
ls -l "$M2"
grep -vE '^\s*#|^\s*$' "$M1/EFI/BOOT/refind.conf"

# 5. menu script test: DRY_RUN=1, and the module read-only at block level as a second guard
blockdev --setro "$DOM"
echo "module read-only: $(blockdev --getro "$DOM")"
set +e
printf '1\n4\n2\n1\nWRITE\nq\n' | (cd "$M2" && DRY_RUN=1 bash module-image.sh)
echo "menu script exit: $?"
set -e
blockdev --setrw "$DOM"
echo "module read-only: $(blockdev --getro "$DOM") (back to normal)"
umount "$M1" "$M2"; rmdir "$M1" "$M2"

# 6. firmware entry for stick A, first in BootOrder (efibootmgr -c puts it first)
efibootmgr -c -d "$A" -p 1 -L "rEFInd stick A" -l '\EFI\BOOT\BOOTX64.EFI' > "$W/step3/efibootmgr-c.txt"
head -3 "$W/step3/efibootmgr-c.txt"
efibootmgr > "$W/step3/efibootmgr-after.txt"; cat "$W/step3/efibootmgr-after.txt"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$A"
echo "== done $(date)"
