# Changelog

All notable changes to this project are written in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project will use
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) for its releases.

## [Unreleased]

### Added

- Boot from internal SATA disks: rEFInd plus two EDK2 UEFI drivers (`AtaAtapiPassThruDxe` and `AtaBusDxe`) on
  the QNAP boot module. rEFInd loads the drivers, and then starts GRUB from the SATA disk. Tested on a TS-877
  only.
- `scripts/build/edk2-build.sh`: builds the two drivers from Debian's `edk2` source package in a
  `debian:trixie` container.
- `scripts/build/StallTimerLib/`: a TimerLib on top of the firmware's `gBS->Stall()`.
- `scripts/module-image/module-image.sh`: a menu script that shows, saves or writes back a whole-module image
  (QTS or rEFInd), with a read-back check.
- Boot Bridge rEFInd theme.
- Migration scripts for the TS-877 case study (`scripts/migrate/`), and the test scripts (`scripts/tests/`).

### Fixed

- The EDK2 ATA drivers built with `MdeModulePkg.dsc` as it is linked the null TimerLib. They showed many
  `ASSERT` messages on the screen, and their delays did not wait at all, so the driver had no real waits for
  the SATA controller. The build now links `StallTimerLib`, which waits with the firmware's `gBS->Stall()`, and
  turns off `ASSERT` and `DEBUG` output.
