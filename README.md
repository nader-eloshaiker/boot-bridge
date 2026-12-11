<p align="center"><img src="docs/assets/banner.png" alt="Boot Bridge" width="600"></p>

# Boot Bridge

**Boot Linux from the internal SATA disks of a QNAP NAS whose firmware can't see them.**

Many x86 QNAP models boot QTS from an internal USB boot module, and their UEFI firmware has no SATA (AHCI) driver.
So after you replace QTS, nothing on the internal SATA disks or M.2 slots is visible before the OS starts, and an
OS installed there can't boot. Boot Bridge works around that with standard, open-source parts:

1. A small boot device that the firmware *can* read: QNAP's internal USB boot module, or a USB stick.
2. On it: the [rEFInd](https://www.rodsbooks.com/refind/) boot manager, plus two standard
   [EDK2](https://github.com/tianocore/edk2) UEFI drivers, `AtaAtapiPassThruDxe` and `AtaBusDxe`. rEFInd loads the
   drivers, and the SATA disks appear within about a second.
3. rEFInd then starts the normal boot loader (GRUB) from the SATA disk's own EFI partition. The OS is a standard
   one-disk install. Kernel and boot loader updates write only to the SATA disk, never to the boot module.

rEFInd's automatic scan stays on, so the menu offers any system it finds on the SATA disks, not only Linux.

> **Disclaimer: tested on one model only**, a QNAP TS-877 (AMD Ryzen, AMI Aptio firmware) running
> OpenMediaVault 8 (Debian 13). Other x86 QNAP models with the same limit (for example the rest of the TS-x77
> series) should work the same way, but that's not tested. No warranty: you can make your NAS unbootable, and
> you can lose data. Reports from other models are welcome (see [CONTRIBUTING.md](CONTRIBUTING.md)).

## Screenshots

| Before: rEFInd in text mode | Boot Bridge theme (mock-up) |
|---|---|
| ![rEFInd text menu on the TS-877](docs/assets/screenshots/refind-text-menu-before.png) | ![Boot Bridge theme, mock-up](docs/assets/screenshots/refind-bootbridge-mockup.png) |

The left photo is from a test boot on the TS-877. The right image is a mock-up made from the theme files; a
photo from the hardware replaces it after the theme's first test boot.

## Get started

Follow the [install guide](docs/install.md). It goes from "does my QNAP have the problem?" to a NAS that boots
from its boot module, with a way back to QTS at every step.

## What you need

- An x86-64 QNAP with UEFI firmware that boots from USB (its boot module counts as USB).
- SATA controllers in **AHCI mode** (PCI class `0106`). Check with `lspci -nn | grep -i sata`.
- **Secure Boot off**, or sign rEFInd and the drivers yourself.
- An image of the QNAP boot module before you change it, so QTS can be put back. 256 MiB of it is enough for
  rEFInd and the drivers.
- Debian or similar to build the drivers (in a container: `scripts/build/edk2-build.sh`).

**NVMe** M.2 SSDs need EDK2's `NvmExpressDxe` instead of the two SATA drivers. It's the same method, and the
build script needs one more module. Not tested here.

## How to tell whether your firmware has the problem

Your QNAP probably has it if its BIOS boot menu lists only USB devices and the boot module, and none of the
internal disks. To be sure, do step 1 of the [install guide](docs/install.md): boot rEFInd from a USB stick with
`log_level 1`, first without the two EDK2 drivers and then with them. If the SATA volumes appear in rEFInd's log
only with the drivers, the firmware has no SATA driver, and Boot Bridge is for you.

## Contents

| Path | What |
|---|---|
| `docs/install.md` | The install guide, for any x86 QNAP with this problem |
| `docs/index.html` | The project web page (GitHub Pages serves the `docs/` folder) |
| `config/refind.conf` | The rEFInd config for the boot device |
| `config/theme/bootbridge/` | The Boot Bridge rEFInd theme: banner, selection images, tool icons, SVG sources |
| `scripts/build/edk2-build.sh` | Builds `AtaAtapiPassThruDxe.efi` and `AtaBusDxe.efi` from Debian's edk2 source, in a `debian:trixie` container |
| `scripts/build/StallTimerLib/` | A small EDK2 library the build needs (BSD-2-Clause-Patent); see the TS-877 test log, test 6 |
| `scripts/module-image/` | `module-image.sh`, a menu script that shows, saves or writes back a whole-module image (QTS or rEFInd), with read-back check |
| `docs/qnap-ts-877/` | The TS-877 case study: tests, the plan as carried out, and how it booted before |
| `scripts/tests/`, `scripts/migrate/` | The TS-877 test and migration scripts, in the order they ran |

## Before you use any of it

- **Placeholders.** The scripts were written for one machine. Values like `<ROOT_UUID>` or `<TEST_STICK_SERIAL>`
  stand for that machine's disk serials and UUIDs. Fill in your own. Every script that writes to a disk first
  checks it by serial number and label.
- **Disk names change between boots** (`sdc` today may be `sdd` tomorrow). Identify disks by serial, label or UUID.
- **Image the boot module before you write to it.** QTS can then be put back (`scripts/module-image/module-image.sh`,
  choice 3, saves the whole module). Without an image, QNAP's "NAS Recovery Guide for x86-based NAS" (a
  Clonezilla image, then Qfinder Pro) restores it.
- **Don't install Debian's `refind` package** on the machine: its setup writes to the EFI partition and the firmware
  boot entries. Unpack it instead (`apt-get download refind`, `dpkg-deb -x`).
- **In rEFInd, `timeout -1` starts the default entry at once.** Use `timeout 0` while testing, and limit what
  rEFInd scans, or it may start a different system.
- **QTS sees ZFS (or any non-QNAP) data disks as blank.** Never let QTS start with data disks you want
  to keep. Keep the boot module's legacy entry disabled.

## Status

Work in progress, not yet published. On the TS-877 the method runs in production since 2026-12-11: the NAS boots
from rEFInd on its boot module. The graphical theme is not yet tested on hardware. See
[the TS-877 plan](docs/qnap-ts-877/boot-module-plan.md).

## Licence

Boot Bridge is free software under the [GNU General Public License v3.0 or later](LICENSE).
`scripts/build/StallTimerLib/` uses EDK2's licence, BSD-2-Clause-Patent, so that it can go upstream.
See [THIRD_PARTY.md](THIRD_PARTY.md) for rEFInd, EDK2 and the other software that Boot Bridge uses.

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. Boot Bridge is not affiliated with or endorsed by QNAP.

## Contributing

Test reports from other QNAP models help most. See [CONTRIBUTING.md](CONTRIBUTING.md),
[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) and [SECURITY.md](SECURITY.md).
