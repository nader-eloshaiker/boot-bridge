#!/bin/bash
# Test 2: rEFInd on the SanDisk Ultra Fit (serial <TEST_STICK_SERIAL>).
# rEFInd connects all firmware drivers at start; if the firmware has an AHCI driver, the M.2 shows up.
# No apt install: the package is only downloaded and unpacked here. Writes only to the test stick
# and to /domtest on the M.2 root. Log: /root/dom-boot-test-2026-12-09/refind.log
set -euo pipefail
W=/root/dom-boot-test-2026-12-09
exec > >(tee -a "$W/refind.log") 2>&1
echo "== start $(date)"

SERIAL=<TEST_STICK_SERIAL>
DEV=$(lsblk -dnpo PATH,SERIAL | awk -v s="$SERIAL" '$2==s{print $1}')
[ -n "$DEV" ] || { echo "test stick not found"; exit 1; }
[ "$(lsblk -dno TRAN "$DEV")" = usb ] || { echo "$DEV is not USB"; exit 1; }
[ "$(lsblk -dno MODEL "$DEV" | xargs)" = "Ultra Fit" ] || { echo "$DEV model mismatch"; exit 1; }
if findmnt -rno SOURCE | grep -q "^$DEV"; then echo "$DEV is mounted"; exit 1; fi
P1=${DEV}1
[ "$(blkid -s LABEL -o value "$P1")" = DOMTEST ] || { echo "$P1 is not DOMTEST"; exit 1; }
ROOT_UUID=$(findmnt -no UUID /)
[ "$ROOT_UUID" = <ROOT_UUID> ] || { echo "unexpected root UUID"; exit 1; }
echo "test stick: $DEV"

# 1. rEFInd files from the Debian package, unpacked only (dpkg -i would run refind-install)
X=$W/refind-pkg
rm -rf "$X"; mkdir -p "$X"; cd "$X"
apt-get download refind
dpkg-deb -x refind_*.deb "$X/root"
R=$X/root/usr/share/refind/refind
ls "$R"
[ -f "$R/refind_x64.efi" ] && [ -f "$R/drivers_x64/ext4_x64.efi" ] || { echo "rEFInd files missing"; exit 1; }

# 2. Kernel names rEFInd understands, plus its options file, on the M.2 root
KVER=$(cat /domtest/VERSION)
mv -f /domtest/vmlinuz "/domtest/vmlinuz-$KVER" 2>/dev/null || true
mv -f /domtest/initrd.img "/domtest/initrd.img-$KVER" 2>/dev/null || true
cat > /domtest/refind_linux.conf <<EOF
"domtest rEFInd"  "root=UUID=$ROOT_UUID ro bootmarker=domtest-refind"
EOF
ls -l /domtest
sync

# 3. Stick: replace GRUB with rEFInd at the fallback path; keep the UEFI shell where rEFInd looks
M=/mnt/domtest
mkdir -p "$M"; mount "$P1" "$M"
rm -rf "$M/EFI/BOOT" "$M/grub-domtest.cfg.txt"
mkdir -p "$M/EFI/BOOT/drivers_x64"
cp "$R/refind_x64.efi" "$M/EFI/BOOT/BOOTX64.EFI"
cp "$R/drivers_x64/ext4_x64.efi" "$M/EFI/BOOT/drivers_x64/"
cp -r "$R/icons" "$M/EFI/BOOT/"
cat > "$M/EFI/BOOT/refind.conf" <<'EOF'
# DOMTEST: does the firmware's own SATA driver see the M.2 once rEFInd connects everything?
timeout 0
log_level 1
textonly
scanfor internal,external,optical,manual
also_scan_dirs /domtest
scan_all_linux_kernels true
fold_linux_kernels false
showtools shell,memtest,gptsync,firmware,reboot,shutdown,about
EOF
sync
find "$M" -maxdepth 3 -not -path "*/icons/*" | sort
umount "$M"; rmdir "$M"
echo "== done $(date)"
