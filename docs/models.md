# Tested models

This page lists the QNAP models on which somebody started Boot Bridge. It also lists models that will probably
work, but that nobody has tested.

> **Warning:** A model on this page is not a promise. One test on one NAS cannot show that Boot Bridge works on
> every NAS of that model, with every BIOS version and every disk. There is no warranty. A mistake can make your
> NAS unable to start, and you can lose data. Save the boot module before you write to it.

QNAP, QTS and the model names are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP
does not support it.

## Tested

| Model | CPU | BIOS | SATA controllers | Disks | OS | Boot device | Result | Date |
|---|---|---|---|---|---|---|---|---|
| TS-877 | AMD Ryzen | AMI Aptio `QZ14AR57` (2019-09-12) | AMD 300 Series `1022:43b7` (M.2), AMD FCH `1022:7901`, 3 × ASMedia 106x `1b21:0625` | 2 × M.2 SATA, 2 × 2.5" SSD, 4 × 3.5" HDD | OpenMediaVault 8 (Debian 13) | `bootbridge.img` on two USB sticks (since 2026-12-12); before, the same files on the boot module | Works. The SATA disks show in about 1 second. The graphical theme and the badges work. From the boot module, a start from power-off was about 60 seconds slower. | 2026-12-12 |

| TS-x53D, with a QM2 card | Intel Celeron (Gemini Lake) | AMI `Q04WAR09` (2020-06-17) | Intel `8086:31e3`; NVMe on the QM2 card behind an ASMedia ASM1812 switch `1b21:1812` | 2 × 3.5" HDD, 2 × NVMe M.2 SSD (QM2) | Linux (not changed) | `bootbridge.img` with an EFI Shell test, on a USB stick, for one start | Boot Bridge is not needed: the firmware has its own SATA and NVMe drivers. The Boot Bridge NVMe driver works with the QM2 card when the firmware driver is disconnected. Each SATA disk shows two times. | 2026-12-12 |

Details: [the TS-877 case study](qnap-ts-877/README.md) and [the TS-x53D NVMe test](ts-x53d-nvme-test.md).

What the TS-877 test does not cover:

- NVMe M.2 SSDs. The NVMe driver was tested on a TS-x53D (see above), but no system was started from an NVMe SSD.
- The 128 MiB image written directly to the boot module.
- A start with the main M.2 removed (the standby system starts by itself).
- The cause of the slow start from power-off with the boot module: the QNAP firmware or the old boot module.
  See test 7 of [the TS-877 test log](qnap-ts-877/test-log-2026-12.md).

## Probably works, not tested

These models have a similar design: an x86-64 CPU, UEFI firmware, an internal USB boot module and SATA
controllers in AHCI mode. They possibly have the same problem.

- The other TS-x77 models (for example the TS-677 and the TS-1277).

This list is a guess, not a test result. Do the test in "Does your NAS have the problem?" in the
[README](../README.md) first.

## Does not need Boot Bridge

Some QNAP models can start from their internal disks without help, because their firmware has its own SATA and
NVMe drivers. On such a model, Boot Bridge only adds a menu, and it can show each SATA disk two times.

- TS-x53D (BIOS `Q04WAR09`): SATA and NVMe, also NVMe on a QM2 card.

## Does not work

Boot Bridge cannot work on:

- ARM QNAP models. rEFInd and the drivers are x86-64 UEFI programs.
- Models whose firmware cannot start a UEFI program from USB.
- SATA controllers that are not in AHCI mode (PCI class `0106`), for example in RAID mode.

## Add your model

1. Do the test in "Does your NAS have the problem?" in the [README](../README.md).
2. Open a new issue on the project's GitHub page, and select the **Model report** form.
3. Fill in the fields. Remove serial numbers, UUIDs and addresses first.

A report is also useful when Boot Bridge does not work. After a report, a maintainer adds the model to this page.
