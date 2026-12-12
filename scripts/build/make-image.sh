#!/bin/bash
# make-image.sh: build the Boot Bridge image (bootbridge.img). Write the image to a USB stick or to the QNAP boot
# module. The script needs only Docker. It runs on Linux and on macOS (Intel or Apple silicon). It writes only
# to scripts/build/out/.
# SPDX-License-Identifier: GPL-3.0-or-later
#
#   scripts/build/make-image.sh
#
# The script does these steps:
# 1. It builds the disk drivers with edk2-build.sh: two SATA drivers and one NVMe driver. If out/ already has
#    AtaAtapiPassThruDxe.efi, AtaBusDxe.efi and NvmExpressDxe.efi, it uses them again. To build them again,
#    delete them.
# 2. It gets rEFInd from the refind package of Debian. It unpacks the package, but does not install it.
# 3. It makes a 128 MiB image with one FAT32 partition (label BOOTBRIDGE). The partition holds rEFInd at the
#    removable-media path \EFI\BOOT\BOOTX64.EFI, the drivers, the theme, refind.conf and local.conf.
# Output in scripts/build/out/: bootbridge.img, bootbridge.img.sha256 and IMAGE-INFO.txt.
set -euo pipefail
BUILD=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$BUILD/../.." && pwd)
OUT=$BUILD/out
IMAGE=${IMAGE:-debian:trixie}
mkdir -p "$OUT"
command -v docker >/dev/null || { echo "Install Docker first: https://docs.docker.com/get-docker/"; exit 1; }

# The drivers and rEFInd are x86-64 UEFI programs. Use an x86-64 container (Apple silicon emulates it).
RUN=(docker run --rm --platform linux/amd64)

if [ ! -f "$OUT/AtaAtapiPassThruDxe.efi" ] || [ ! -f "$OUT/AtaBusDxe.efi" ] || [ ! -f "$OUT/NvmExpressDxe.efi" ]; then
    echo "== building the disk drivers (1 to 40 minutes)"
    "${RUN[@]}" -v "$BUILD":/work "$IMAGE" bash /work/edk2-build.sh > "$OUT/edk2-build.log" 2>&1 ||
        { tail -30 "$OUT/edk2-build.log"; echo "The driver build failed. See $OUT/edk2-build.log."; exit 1; }
    echo "   done: $OUT/edk2-build.log"
fi

echo "== making the image"
"${RUN[@]}" -v "$REPO":/repo:ro -v "$OUT":/out "$IMAGE" bash -euo pipefail -c '
apt-get update -qq
apt-get install -y -qq --no-install-recommends mtools dosfstools fdisk ca-certificates >/dev/null
W=$(mktemp -d) && cd "$W"
apt-get download -qq -o APT::Sandbox::User=root refind
dpkg-deb -x refind_*.deb pkg
R=pkg/usr/share/refind/refind
T=/repo/config/theme/bootbridge

# the tree that goes on the FAT partition
mkdir -p f/EFI/BOOT/drivers_x64 f/EFI/BOOT/themes/bootbridge f/EFI/BOOT/licences
cp "$R/refind_x64.efi" f/EFI/BOOT/BOOTX64.EFI
cp -r "$R/icons" f/EFI/BOOT/
cp /out/AtaAtapiPassThruDxe.efi /out/AtaBusDxe.efi /out/NvmExpressDxe.efi f/EFI/BOOT/drivers_x64/
cp /repo/config/refind.conf /repo/config/local.conf f/EFI/BOOT/
cp -r "$T/theme.conf" "$T/banner.png" "$T/selection_big.png" "$T/selection_small.png" "$T/icons" "$T/badges" \
    f/EFI/BOOT/themes/bootbridge/
cp /repo/LICENSE f/EFI/BOOT/licences/boot-bridge-GPL-3.0.txt
cp pkg/usr/share/doc/refind/copyright f/EFI/BOOT/licences/refind-copyright.txt
cp /repo/scripts/build/StallTimerLib/LICENSE f/EFI/BOOT/licences/edk2-BSD-2-Clause-Patent.txt
RV=$(dpkg-deb -f refind_*.deb Version)
EV=$(grep -m1 "^== source:" /out/edk2-build.log 2>/dev/null | cut -d" " -f3 || true)
{
  echo "Boot Bridge boot image"
  echo "rEFInd: Debian refind $RV (GPL-3.0; source: https://sourceforge.net/projects/refind/)"
  echo "Disk drivers: EDK2 AtaAtapiPassThruDxe and AtaBusDxe (SATA, with StallTimerLib), NvmExpressDxe (NVMe)"
  echo "  ${EV:+from Debian $EV }"
  echo "  (BSD-2-Clause-Patent; source: https://github.com/tianocore/edk2 and Boot Bridge scripts/build/)"
  echo "Theme and config: Boot Bridge (GPL-3.0-or-later)"
  echo
  (cd f && find . -type f | sort | xargs sha256sum)
} > /out/IMAGE-INFO.txt
cp /out/IMAGE-INFO.txt f/EFI/BOOT/IMAGE-INFO.txt
printf "%s\r\n" "Boot Bridge boot stick." "" \
  "WARNING: Boot Bridge is tested on a QNAP TS-877 only. There is no warranty. A mistake can make your NAS" \
  "unable to start, and you can lose data. Read the install guide (docs/install.md) before you start." "" \
  "Your own settings: EFI\\BOOT\\local.conf (open it with any text editor)." \
  "Versions, sources and checksums: EFI\\BOOT\\IMAGE-INFO.txt. Licences: EFI\\BOOT\\licences\\." "" \
  "QNAP and QTS are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP." > f/README.txt

# 128 MiB image, MBR with one FAT32 partition (type ef) from 1 MiB to the end (FAT32, as tested on the TS-877)
IMG=/out/bootbridge.img
rm -f "$IMG"; truncate -s 128M "$IMG"
printf "label: dos\nstart=2048, type=ef\n" | sfdisk -q "$IMG"
mkfs.vfat -F 32 -n BOOTBRIDGE --offset=2048 "$IMG" $(( (128 - 1) * 1024 )) >/dev/null
export MTOOLS_SKIP_CHECK=1
mcopy -s -Q -i "$IMG@@1M" f/* ::/
mdir -/ -b -i "$IMG@@1M" ::/ | sed "s|^::/||" | sort > /out/image-files.txt
(cd /out && sha256sum bootbridge.img > bootbridge.img.sha256)
echo "   rEFInd $RV, $(wc -l < /out/image-files.txt) entries"
'
echo "== done"
cat "$OUT/bootbridge.img.sha256"
echo "Write the image to a USB stick with balenaEtcher, Raspberry Pi Imager or dd (see docs/install.md)."
