#!/bin/bash
# test-image-qemu.sh: start bootbridge.img in a virtual machine, and save screenshots of the boot menu.
# The script needs only Docker. It writes only to scripts/build/out/qemu/. It does not touch a real disk.
# SPDX-License-Identifier: GPL-3.0-or-later
#
#   scripts/build/test-image-qemu.sh [IMAGE]
#
# IMAGE is scripts/build/out/bootbridge.img if you do not give one. The script does these steps:
# 1. It copies the image. The copy gets "timeout 0" at the end of local.conf, so the menu waits for a key.
# 2. It makes two small SATA disks, each with one ESP: OMV_EFI (no badge) and STANDBY_EFI (standby badge).
#    Each ESP holds a stand-in boot loader at \EFI\debian\grubx64.efi (a copy of rEFInd from the image).
# 3. It starts QEMU with UEFI firmware (OVMF). The disks are on an AHCI controller, and the image is a USB stick.
#    OVMF has its own AHCI driver, so the test shows the menu and the theme, not the EDK2 drivers.
# 4. It saves a screenshot at each time in SHOTS (seconds after the start), as out/qemu/menu-<seconds>.png.
#
# Settings (environment variables):
#   SHOTS="12 21 30"   the times of the screenshots, in seconds after the start
#   LOCAL=FILE         add the lines of FILE to local.conf (after "timeout 0")
#   CONF=FILE          use FILE in place of refind.conf
#   NVME=1             put the standby disk on an NVMe controller behind a PCIe switch (as on a QNAP QM2 card),
#                      not on the AHCI controller. OVMF has its own NVMe driver, so this shows that the image
#                      works with an NVMe disk, not that the image's NVMe driver works.
set -euo pipefail
BUILD=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$BUILD/../.." && pwd)
IMG=$(cd "$(dirname "${1:-$BUILD/out/bootbridge.img}")" && pwd)/$(basename "${1:-bootbridge.img}")
OUT=$BUILD/out/qemu
[ -f "$IMG" ] || { echo "No image at $IMG. Run scripts/build/make-image.sh first."; exit 1; }
command -v docker >/dev/null || { echo "Install Docker first: https://docs.docker.com/get-docker/"; exit 1; }
mkdir -p "$OUT"
rm -f "$OUT"/*.png
EXTRA=()
[ -n "${LOCAL:-}" ] && EXTRA+=(-v "$(cd "$(dirname "$LOCAL")" && pwd)/$(basename "$LOCAL")":/in/local.extra:ro)
[ -n "${CONF:-}" ] && EXTRA+=(-v "$(cd "$(dirname "$CONF")" && pwd)/$(basename "$CONF")":/in/refind.conf:ro)

echo "== starting the virtual machine (about 1 minute, plus the package download)"
docker run --rm -e SHOTS="${SHOTS:-12 21 30}" -e NVME="${NVME:-}" \
    -v "$IMG":/in/bootbridge.img:ro -v "$REPO/config/theme/bootbridge/badges":/in/badges:ro -v "$OUT":/out \
    ${EXTRA[@]+"${EXTRA[@]}"} debian:trixie bash -euo pipefail -c '
apt-get update -qq
apt-get install -y -qq --no-install-recommends qemu-system-x86 ovmf mtools dosfstools fdisk socat netpbm >/dev/null
export MTOOLS_SKIP_CHECK=1
W=$(mktemp -d) && cd "$W"

# the USB stick: a copy of the image, with the menu set to wait
cp /in/bootbridge.img stick.img
mtype -i stick.img@@1M ::/EFI/BOOT/local.conf > local.conf
printf "\ntimeout 0\n" >> local.conf
[ -f /in/local.extra ] && cat /in/local.extra >> local.conf
mcopy -o -i stick.img@@1M local.conf ::/EFI/BOOT/local.conf
[ -f /in/refind.conf ] && mcopy -o -i stick.img@@1M /in/refind.conf ::/EFI/BOOT/refind.conf
mcopy -i stick.img@@1M ::/EFI/BOOT/BOOTX64.EFI loader.efi

# two SATA disks: GPT, one FAT32 ESP each, a stand-in loader, and a badge on the standby
mkdisk() {  # file label [badge]
    truncate -s 128M "$1"
    printf "label: gpt\nstart=2048, type=U\n" | sfdisk -q "$1"
    mkfs.vfat -F 32 -n "$2" --offset=2048 "$1" $(( 127 * 1024 )) >/dev/null
    mmd -i "$1@@1M" ::/EFI ::/EFI/debian
    mcopy -i "$1@@1M" loader.efi ::/EFI/debian/grubx64.efi
    if [ -n "${3:-}" ]; then mcopy -i "$1@@1M" "$3" ::/.VolumeBadge.png; fi
}
mkdisk main.img OMV_EFI
mkdisk standby.img STANDBY_EFI /in/badges/standby.png

cp /usr/share/OVMF/OVMF_VARS_4M.fd vars.fd
STANDBY=(-drive id=s,file=standby.img,format=raw,if=none -device ide-hd,drive=s,bus=ahci.1)
[ "$NVME" = 1 ] && STANDBY=(-device pcie-root-port,id=rp1,chassis=1 -device x3130-upstream,id=up1,bus=rp1
    -device xio3130-downstream,id=dn1,bus=up1,chassis=2 -drive id=s,file=standby.img,format=raw,if=none
    -device nvme,drive=s,serial=bbnvme1,bus=dn1)
qemu-system-x86_64 -machine q35 -m 1024 -display none -vga std \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file=vars.fd \
    -device ich9-ahci,id=ahci \
    -drive id=m,file=main.img,format=raw,if=none -device ide-hd,drive=m,bus=ahci.0 \
    "${STANDBY[@]}" \
    -device qemu-xhci -drive id=u,file=stick.img,format=raw,if=none -device usb-storage,drive=u,bootindex=0 \
    -monitor unix:mon,server,nowait &
QEMU=$!
START=$SECONDS
for t in $SHOTS; do
    while [ $(( SECONDS - START )) -lt "$t" ]; do sleep 1; done
    echo "screendump shot.ppm" | socat - unix-connect:mon >/dev/null
    sleep 1
    pnmtopng shot.ppm > "/out/menu-$t.png"
    echo "   menu-$t.png"
done
kill "$QEMU"
chown "$(stat -c %u:%g /out)" /out/*.png
'
echo "== done. Screenshots in $OUT"
