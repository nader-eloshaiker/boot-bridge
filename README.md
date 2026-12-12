<p align="center"><img src="docs/assets/banner.png" alt="Boot Bridge" width="600"></p>

# Boot Bridge

**Start Linux from the internal SATA disks of a QNAP NAS, when the firmware cannot read these disks.**

Many x86 QNAP models start QTS from an internal USB boot module. Their UEFI firmware has no SATA (AHCI) driver.
Thus, when you replace QTS, the firmware cannot see the internal SATA disks or the M.2 slots. A system that you
install there cannot start. Boot Bridge solves this problem with standard open-source parts:

1. A small boot device that the firmware can read: a USB stick, or the internal USB boot module of the NAS.
2. On the boot device, the [rEFInd](https://www.rodsbooks.com/refind/) boot menu and two standard
   [EDK2](https://github.com/tianocore/edk2) UEFI drivers, `AtaAtapiPassThruDxe` and `AtaBusDxe`. rEFInd loads
   the drivers. The SATA disks become visible in about one second.
3. rEFInd starts the usual boot loader (GRUB) from the EFI partition of the SATA disk. The system is a standard
   installation on one disk. Kernel and boot loader updates write only to the SATA disk, never to the boot
   device.

rEFInd finds all systems on the SATA disks, not only Linux, and shows them in its menu.

> **Warning:** Boot Bridge is tested on one model only: a QNAP TS-877 (AMD Ryzen, AMI Aptio firmware) with
> OpenMediaVault 8 (Debian 13). Other x86 QNAP models with the same limit (for example the other TS-x77 models)
> will probably work the same way, but nobody has tested them (see [Tested models](docs/models.md)). There is no
> warranty. A mistake can make your NAS unable to start, and you can lose data. Reports from other models are
> welcome (see [CONTRIBUTING.md](CONTRIBUTING.md)).

## Screenshots

| Before: rEFInd in text mode | Boot Bridge |
|---|---|
| ![rEFInd text menu on the TS-877](docs/assets/screenshots/refind-text-menu-before.png) | ![The Boot Bridge screen on the TS-877](docs/assets/screenshots/refind-bootbridge-ts877.jpg) |

Both photos are from the TS-877. The right photo shows OpenMediaVault (normal badge) and its standby copy
(standby badge) on the two M.2 SSDs.

## Get started

1. Download `bootbridge.img` from the [Releases](https://github.com/nader-eloshaiker/boot-bridge/releases) page.
2. Write it to a USB stick with balenaEtcher, Raspberry Pi Imager or `dd`.
3. Start the NAS from the USB stick.

These are the steps of the quick install in the [install guide](docs/install.md). Most people need nothing
more. The optional parts of the guide tell you how to:

- Change the settings.
- Keep the NAS starting: a second USB stick, a safe boot order, and a warning after a wrong start
  (`scripts/bootbridge-check/`).
- Put Boot Bridge on the internal boot module, and put QTS back on it later.
- Build the image yourself with `scripts/build/make-image.sh` (you need only Docker).

## What you need

- An x86-64 QNAP with UEFI firmware that can start from USB. The boot module is a USB device.
- SATA controllers in **AHCI mode** (PCI class `0106`). To check, run `lspci -nn | grep -i sata`.
- **Secure Boot off**. As an alternative, sign rEFInd and the drivers with your own keys.
- A USB stick. To use the internal boot module, save an image of it first, so that you can put QTS back.

**NVMe** M.2 SSDs need the `NvmExpressDxe` driver of EDK2. Release 0.1.0 does not have it. An image that you
build from the current source has it. A test on a TS-x53D showed that the driver works with NVMe SSDs on a QM2
card. Nobody has started a system from an NVMe SSD with it yet. See [the TS-x53D NVMe test](docs/ts-x53d-nvme-test.md).

Some QNAP models, for example the TS-x53D, can already start from their SATA and NVMe disks. They do not need
Boot Bridge. See [Tested models](docs/models.md).

## Does your NAS have the problem?

Your NAS probably has the problem if its BIOS boot menu shows only USB devices and the boot module, and no
internal disk. To make sure, start the NAS from the Boot Bridge USB stick:

- If the menu shows the systems on your SATA disks, Boot Bridge works for your NAS.
- If the menu shows no system, see "If no system shows" in the [install guide](docs/install.md).

## Contents

| Path | Contents |
|---|---|
| `docs/install.md` | The install guide for all x86 QNAP models with this problem |
| `docs/models.md` | The tested models, and how to add your model |
| `docs/vm-test.md` | How to test the image in a virtual machine, and the test results |
| `docs/releasing.md` | How to build, check and publish a release (for maintainers) |
| `docs/index.html` | The project web page (GitHub Pages uses the `docs/` folder) |
| `config/refind.conf` | The rEFInd configuration. It is the same for all NAS models. |
| `config/local.conf` | The template for your own settings |
| `config/theme/bootbridge/` | The Boot Bridge theme: banner with badge legend, selection images, tool icons, badges, SVG sources |
| `scripts/build/make-image.sh` | Builds the drivers and `bootbridge.img`, with Docker |
| `scripts/build/test-image-qemu.sh` | Starts `bootbridge.img` in a virtual machine, and saves screenshots of the menu |
| `scripts/build/edk2-build.sh` | Builds `AtaAtapiPassThruDxe.efi` and `AtaBusDxe.efi` from the edk2 source of Debian, in a `debian:trixie` container |
| `scripts/build/StallTimerLib/` | A small EDK2 library that the build needs (BSD-2-Clause-Patent). See the TS-877 test log, test 6. |
| `scripts/bootbridge-tag` | Marks a system as normal, standby or backup on the boot screen |
| `scripts/bootbridge-check/` | A check for Linux: after each start, it tells you if the NAS started from the backup stick or if the firmware changed the boot order |
| `scripts/module-image/` | `module-image.sh`: a menu script that shows, saves or writes an image of the full boot module, and then reads it back to check it |
| `docs/qnap-ts-877/` | The TS-877 case study: the tests, the plan, and how the NAS started before. Start with its `README.md`. |
| `scripts/tests/`, `scripts/migrate/` | The TS-877 test and migration scripts. The `README.md` in each folder tells which test or plan step each script belongs to. |

## Before you use the scripts

- **Placeholders.** The scripts in `scripts/tests/` and `scripts/migrate/` are for one machine. Values like
  `<ROOT_UUID>` or `<TEST_STICK_SERIAL>` are placeholders for the serial numbers and UUIDs of that machine. Put
  your own values in their place. Each script that writes to a disk first checks the disk by serial number and
  label.
- **Disk names change at each start.** For example, `sdc` today can be `sdd` tomorrow. Find disks by serial
  number, label or UUID.
- **Save the boot module before you write to it.** You can then put QTS back. `module-image.sh` (choice 3) saves
  the full boot module. Without a saved image, use the "NAS Recovery Guide for x86-based NAS" of QNAP (a
  Clonezilla image, then Qfinder Pro).
- **Do not install the `refind` package of Debian** on the NAS. Its setup writes to the EFI partition and to the
  firmware boot entries. Unpack it (`apt-get download refind`, `dpkg-deb -x`).
- **In rEFInd, `timeout -1` starts the default entry immediately.** Use `timeout 0` when you test. Also limit
  what rEFInd scans. If you do not, rEFInd can start a different system.
- **QTS sees ZFS data disks (and all other non-QNAP data disks) as empty.** Do not let QTS start with data disks
  that you want to keep. Keep the legacy entry of the boot module disabled.

## Status

On the TS-877, the method is in use since 2026-12-11. On 2026-12-11, the ready-made image `bootbridge.img`
started the TS-877 from a USB stick, written with `dd` as the install guide says. Since 2026-12-12, the TS-877
starts from two Boot Bridge USB sticks, and its boot module holds QTS again: a start from power-off was about 60
seconds slower from the boot module. See [the TS-877 case study](docs/qnap-ts-877/README.md).

## Related projects

- [openmediavault-qnap](https://nader-eloshaiker.github.io/openmediavault-qnap/): an OpenMediaVault plugin for QNAP hardware. Boot Bridge only starts the system.
  The plugin keeps the hardware working after you replace QTS: fan control, status and disk LEDs, buttons, the
  front LCD, temperature graphs and alerts.

## Licence

Boot Bridge is free software under the [GNU General Public License v3.0 or later](LICENSE).
`scripts/build/StallTimerLib/` uses the EDK2 licence, BSD-2-Clause-Patent, so that it can go into EDK2. See
[THIRD_PARTY.md](THIRD_PARTY.md) for rEFInd, EDK2 and the other software that Boot Bridge uses.

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP does not
support it.

## Contributing

Test reports from other QNAP models help most. See [CONTRIBUTING.md](CONTRIBUTING.md),
[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) and [SECURITY.md](SECURITY.md).
