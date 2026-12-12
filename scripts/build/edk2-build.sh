#!/bin/bash
# Runs INSIDE a throwaway debian:trixie container, with this folder (edk2-build.sh + StallTimerLib/) mounted at
# /work. Builds EDK2's disk UEFI drivers from Debian's edk2 source: AtaAtapiPassThruDxe (talks to the AHCI (SATA)
# controller), AtaBusDxe (SATA disk BlockIo) and NvmExpressDxe (NVMe controller and disks).
# Output: /work/out/*.efi, SHA256SUMS, build-info.txt.
#
#   docker run --rm --platform linux/amd64 -v "$PWD":/work debian:trixie bash /work/edk2-build.sh
#   (or let make-image.sh run it; --platform matters on Apple silicon: the drivers are x86-64)
#
# Version 2 (2026-12-10). Version 1 built with MdeModulePkg.dsc as it is. That links the null TimerLib
# (BaseTimerLibNullTemplate): its MicroSecondDelay() does not wait and prints
# "ASSERT [AtaAtapiPassThruDxe] TimerLibNull.c(29)", so the driver had no real waits for the SATA controller.
# Version 2 gives both drivers:
#   - TimerLib = StallTimerLib (MicroSecondDelay -> the firmware's Stall()), from /work/StallTimerLib
#   - PcdDebugPropertyMask = 0: no ASSERT or DEBUG output on the screen
# Version 3 (2026-12-11): also NvmExpressDxe, with the same two overrides.
set -eo pipefail
echo "== container start $(date)"
sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources
apt-get update -qq
apt-get install -y -qq --no-install-recommends build-essential uuid-dev nasm acpica-tools python3 python-is-python3 \
  dpkg-dev ca-certificates binutils >/dev/null
mkdir -p /build && cd /build
apt-get source -qq edk2
cd /build/edk2-*/
SRC=$(basename "$PWD")
echo "== source: $SRC"
make -s -C BaseTools -j"$(nproc)" >/build/basetools.log 2>&1 || { tail -40 /build/basetools.log; exit 1; }
export WORKSPACE=$PWD PACKAGES_PATH=$PWD
. ./edksetup.sh >/dev/null
TC=GCC5
grep -q '^\*_GCC_X64_CC_PATH' Conf/tools_def.txt && TC=GCC
echo "== toolchain tag: $TC"

# our TimerLib, and per-driver overrides in MdeModulePkg.dsc
cp -r /work/StallTimerLib MdeModulePkg/Library/StallTimerLib
DSC=MdeModulePkg/MdeModulePkg.dsc
echo "== DSC defaults:"; grep -nE '^\s*(TimerLib|DebugLib)\|' "$DSC" || true
MODS="MdeModulePkg/Bus/Ata/AtaAtapiPassThru/AtaAtapiPassThru.inf MdeModulePkg/Bus/Ata/AtaBusDxe/AtaBusDxe.inf
  MdeModulePkg/Bus/Pci/NvmExpressDxe/NvmExpressDxe.inf"
for d in MdeModulePkg/Bus/Ata MdeModulePkg/Bus/Pci/NvmExpressDxe; do
  echo "== TimerLib calls in $d:"
  grep -rhoE '\b(MicroSecondDelay|NanoSecondDelay|GetPerformanceCounter(Properties)?|GetTimeInNanoSecond)\b' \
    "$d" | sort | uniq -c || echo "      (none)"
done
python3 - "$DSC" $MODS <<'EOF'
import re, sys
p = sys.argv[1]
s = open(p).read()
for m in sys.argv[2:]:
    pat = re.compile(r'^([ \t]*)' + re.escape(m) + r'[ \t]*$', re.M)
    n = len(pat.findall(s))
    if n != 1:
        sys.exit(f'{m}: expected 1 plain line in the DSC, found {n}')
    s = pat.sub(lambda mo: (
        f'{mo.group(1)}{m} {{\n'
        f'{mo.group(1)}  <LibraryClasses>\n'
        f'{mo.group(1)}    TimerLib|MdeModulePkg/Library/StallTimerLib/StallTimerLib.inf\n'
        f'{mo.group(1)}  <PcdsFixedAtBuild>\n'
        f'{mo.group(1)}    gEfiMdePkgTokenSpaceGuid.PcdDebugPropertyMask|0x00\n'
        f'{mo.group(1)}}}'), s)
open(p, 'w').write(s)
print(f'DSC: overrides added for {len(sys.argv) - 2} drivers')
EOF
grep -nA5 -E '(AtaAtapiPassThru|AtaBusDxe|NvmExpressDxe)\.inf \{' "$DSC"

for m in $MODS; do
  build -q -a X64 -t "$TC" -b RELEASE -p "$DSC" -m "$m" -n "$(nproc)"
done
mkdir -p /work/out
find Build -path '*X64*' \( -name 'AtaAtapiPassThruDxe.efi' -o -name 'AtaBusDxe.efi' -o -name 'NvmExpressDxe.efi' \) \
  -exec cp -v {} /work/out/ \;

# checks: each driver links StallTimerLib and not the null TimerLib (from its generated Makefile)
for d in Ata/AtaAtapiPassThru Ata/AtaBusDxe Pci/NvmExpressDxe; do
  mk=$(find Build -path "*X64/MdeModulePkg/Bus/$d/*" \( -name GNUmakefile -o -name Makefile \) | head -1)
  [ -n "$mk" ] || { echo "no makefile for $d"; exit 1; }
  printf '%s: StallTimerLib=%s BaseTimerLibNullTemplate=%s\n' "$d" \
    "$(grep -c StallTimerLib "$mk" || true)" "$(grep -c BaseTimerLibNullTemplate "$mk" || true)"
  if grep -q BaseTimerLibNullTemplate "$mk"; then echo "$d still links the null TimerLib"; exit 1; fi
done
grep -q StallTimerLib "$(find Build -path '*X64/MdeModulePkg/Bus/Ata/AtaAtapiPassThru/*' \( -name GNUmakefile -o -name Makefile \) | head -1)" \
  || { echo "AtaAtapiPassThru does not link StallTimerLib"; exit 1; }
for f in /work/out/*.efi; do printf '%s: ASSERT strings=%s\n' "$(basename "$f")" "$(strings "$f" | grep -c ASSERT || true)"; done

{ echo "source: $SRC"; echo "toolchain: $TC"; echo "target: RELEASE"; echo "TimerLib: StallTimerLib (gBS->Stall)";
  echo "PcdDebugPropertyMask: 0"; echo "built: $(date -u +%FT%TZ)"; } > /work/out/build-info.txt
cd /work/out && sha256sum *.efi | tee SHA256SUMS
ls -l /work/out
echo "== container done $(date)"
