# Changelog

This file records all important changes to the project.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Releases use
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- TS-877 case study: step 10 of the plan. Stick A is the only boot stick; a spare image of it (MBR and ESP,
  with the same disk ID) replaces stick B. Step 4 part 4 of the plan is cancelled.
- Web site: a square site icon on every page (`favicon.svg`, `favicon.ico`, PNG sizes and an Apple touch icon).
- `scripts/bootbridge-check/`: a check for Linux. Two minutes after each start, it reads the firmware boot
  entries. It tells you if the NAS started from the backup stick, if the sticks are no longer first in the boot
  order, or if an entry that must stay disabled (the QTS entry of the boot module) is active. It writes to the
  system log, shows warnings at login, and sends a mail if mail works. It never changes the boot entries.
- Install guide: "Keep the NAS starting". How to make a second USB stick with its own disk ID, how the firmware
  changes the boot order after a USB change, a safe boot order with the EFI Shell as the last entry, and the boot
  check.
- TS-877 case study: test 7 (a start from power-off is about 60 seconds slower from the boot module), step 8 of
  the plan (back to two USB sticks, QTS on the boot module again), and notes on the boot module header
  (`docs/qnap-ts-877/boot-module-header.md`).

- The build also makes the EDK2 NVMe driver (`NvmExpressDxe`, with `StallTimerLib`) and puts it in the image.
  Tested on a TS-x53D with a QM2 card: the driver finds the NVMe SSDs behind the PCIe switch. No system was
  started from an NVMe SSD yet (`docs/ts-x53d-nvme-test.md`).
- Tested models: the TS-x53D, and a new list of models that do not need Boot Bridge. On such a model, each SATA
  disk can show two times.
- Install guide: a `menuentry` needs `manual` in `scanfor`.
- Install guide: "Put a USB stick on the boot module header". The boot module comes out (with QTS on it), and a
  Boot Bridge stick goes on its header with a cable. On the TS-877 this was the fastest start from power-off.
- TS-877 case study: test 8 and step 9 of the plan. A stick on the boot module header starts from power-off in
  42 s of firmware time, against about 110 s with the old boot module. So the old module caused the slow start,
  not the firmware, and not USB 2.0. The header notes now show the cable, the trap of a cable wired for port 2,
  how to move its wires, and the pins from Apacer's datasheet, with photos (`docs/assets/dom1/`).
- `test-image-qemu.sh`: `NVME=1` puts the standby disk on an NVMe controller behind a PCIe switch.

### Changed

- Install guide: a note that the TS-877 starts faster from USB sticks than from the boot module, and the result
  of putting QTS back on the boot module of the TS-877.

## [0.1.0] - 2026-12-11

### Added

- Start from internal SATA disks: rEFInd and two EDK2 UEFI drivers (`AtaAtapiPassThruDxe` and `AtaBusDxe`) on a
  USB stick or on the QNAP boot module. rEFInd loads the drivers, and then starts GRUB from the SATA disk. Tested
  on a TS-877 only.
- A ready-made image, `bootbridge.img` (128 MiB, FAT32). Write it to a USB stick, and start the NAS from it.
  `refind.conf` is the same for all NAS models. Your own settings go in `local.conf` on the stick.
- `scripts/build/make-image.sh` builds the drivers and the image. It needs only Docker (Linux, or macOS with Intel
  or Apple silicon). The drivers that it builds are identical, byte for byte, to the drivers tested on the
  TS-877.
- `scripts/build/edk2-build.sh` builds the two drivers from the `edk2` source package of Debian, in a
  `debian:trixie` container.
- `scripts/build/StallTimerLib/`: a TimerLib that uses `gBS->Stall()` of the firmware.
- `scripts/module-image/module-image.sh`: a menu script that shows, saves or writes an image of the full boot
  module (QTS or Boot Bridge). It reads the boot module again after a write and compares the checksum.
- The Boot Bridge theme for rEFInd.
- Badges on the boot screen (normal, standby, backup), with a legend under the logo. The OpenMediaVault standby
  plugin sets the standby badge. `scripts/bootbridge-tag` sets a badge by hand.
- `scripts/build/test-image-qemu.sh` starts the image in a virtual machine (QEMU with OVMF), and saves
  screenshots of the menu. `docs/vm-test.md` tells how to use it, and gives the test results.
- Documents: tested models (`docs/models.md`), how to make a release (`docs/releasing.md`), a start page for the
  TS-877 case study, and a README for `scripts/tests/` and `scripts/migrate/`.
- The migration scripts of the TS-877 case study (`scripts/migrate/`), and the test scripts (`scripts/tests/`).

### Fixed

- The tools row showed the default tools of rEFInd after our tools (about, shut down, restart and firmware
  again). The rEFInd binary of Debian does not clear its default list for `showtools`. The configuration now
  fills all 12 places.
- The EDK2 ATA drivers, built with `MdeModulePkg.dsc` as it is, used the empty TimerLib. They showed many
  `ASSERT` messages on the screen. Their waits did not wait at all, so the drivers gave the SATA controller no
  time. The build now uses `StallTimerLib`, which waits with `gBS->Stall()` of the firmware. It also turns off the
  `ASSERT` and `DEBUG` output.

[Unreleased]: https://github.com/nader-eloshaiker/boot-bridge/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/nader-eloshaiker/boot-bridge/releases/tag/v0.1.0
