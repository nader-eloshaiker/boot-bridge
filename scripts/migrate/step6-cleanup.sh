#!/bin/bash
# Step 6 of docs/qnap-ts-877/boot-module-plan.md: wipe stick B and the SanDisk test stick (after a backup), and
# delete /domtest. Writes only: stick B, the SanDisk, /domtest, files under /root/cleanup-2026-12-11/.
# Never the module, never stick A, never an M.2, never NVRAM. Owner's OK: 2026-12-11.
set -euo pipefail
W=/root/cleanup-2026-12-11
mkdir -p "$W"
exec > >(tee -a "$W/step6.log") 2>&1
echo "== start $(date)"

dev_by_serial() { lsblk -dnpo PATH,SERIAL | awk -v s="$1" '$2==s{print $1}'; }
SB=$(dev_by_serial "<STICK_B_SERIAL>")
SD=$(dev_by_serial "<TEST_STICK_SERIAL>")
A=$(dev_by_serial "<STICK_A_SERIAL>")
[ -n "$SB" ] && [ -n "$SD" ] || { echo "stick B or SanDisk not found"; exit 1; }
[ "$SB" != "$A" ] && [ "$SD" != "$A" ] || { echo "a target is stick A: stop"; exit 1; }
for d in "$SB" "$SD"; do
  [ "$(lsblk -dno TRAN "$d")" = usb ] || { echo "$d is not USB"; exit 1; }
  if findmnt -rno SOURCE | grep -q "^$d"; then echo "$d is mounted"; exit 1; fi
done
[ "$(lsblk -dno MODEL "$SB" | xargs)" = "DataTraveler 3.0" ] || { echo "stick B model mismatch"; exit 1; }
[ "$(blkid -s LABEL -o value "${SB}1")" = STANDBY_EFI ] || { echo "stick B p1 is not STANDBY_EFI"; exit 1; }
[ "$(blkid -s LABEL -o value "${SB}2")" = omv-standby-boot ] || { echo "stick B p2 is not omv-standby-boot"; exit 1; }
[ "$(lsblk -dno MODEL "$SD" | xargs)" = "Ultra Fit" ] || { echo "SanDisk model mismatch"; exit 1; }
[ "$(blkid -s LABEL -o value "${SD}1")" = DOMTEST ] || { echo "SanDisk p1 is not DOMTEST"; exit 1; }
echo "stick B: $SB   SanDisk: $SD   (stick A: $A, not touched)"

# backups: partition tables + the files of each partition
M=$(mktemp -d)
trap 'mountpoint -q "$M" && umount "$M"; rmdir "$M"' EXIT
backup() {  # partition name
  mount -o ro "$1" "$M"
  tar -C "$M" -czf "$W/$2.tgz" .
  umount "$M"
  echo "backup: $W/$2.tgz ($(tar -tzf "$W/$2.tgz" | wc -l) entries)"
}
sfdisk -d "$SB" > "$W/stickB.sfdisk"
sfdisk -d "$SD" > "$W/sandisk.sfdisk"
backup "${SB}1" stickB-p1-STANDBY_EFI
backup "${SB}2" stickB-p2-omv-standby-boot
backup "${SD}1" sandisk-p1-DOMTEST
tar -C / -czf "$W/domtest.tgz" domtest && echo "backup: $W/domtest.tgz"

# wipe: signatures of the partitions, then the partition table and the first MiB
for d in "$SB" "$SD"; do
  wipefs -a "$d"[0-9]* >/dev/null
  wipefs -a "$d" >/dev/null
  dd if=/dev/zero of="$d" bs=1M count=1 conv=fsync status=none
  blockdev --rereadpt "$d" || true
done
udevadm settle
lsblk -o NAME,SIZE,TRAN,MODEL,FSTYPE,LABEL "$SB" "$SD"
blkid -t LABEL=STANDBY_EFI -o device | xargs -r -n1 sh -c 'echo "STANDBY_EFI now on: $0 ($(lsblk -dno TRAN /dev/$(lsblk -no PKNAME $0)))"'

rm -rf /domtest && echo "/domtest deleted"
echo "== done $(date)"
