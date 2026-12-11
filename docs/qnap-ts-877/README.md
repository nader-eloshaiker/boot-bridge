# Case study: QNAP TS-877

These documents record how one NAS, a QNAP TS-877 named "gears", got Boot Bridge. They show the tests, the
decisions and the mistakes. Use them to learn the method. For the procedure on your own NAS, use the
[install guide](../install.md).

> **Warning:** These documents describe one machine with one disk layout. The serial numbers, UUIDs and
> addresses in them are placeholders (for example `<ROOT_UUID>`). Do not copy the commands as they are. Find
> your own disks by serial number before you write to them. There is no warranty. A mistake can make your NAS
> unable to start, and you can lose data.

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP does
not support it.

## The machine

- QNAP TS-877, AMD Ryzen, AMI Aptio firmware (BIOS `QZ14AR57`). The firmware has no SATA driver.
- OpenMediaVault 8 (Debian 13) on an M.2 SATA SSD, with a standby copy on the second M.2 (OpenMediaVault
  standby plugin).
- ZFS data pools on the 2.5" and 3.5" disks.

## Read the documents in this order

| Order | Document | Contents |
|---|---|---|
| 1 | [current-boot-usb-stick.md](current-boot-usb-stick.md) | How gears started OMV before Boot Bridge: GRUB on the boot module, then on a USB stick. |
| 2 | [test-log-2026-12.md](test-log-2026-12.md) | Six tests (2026-12-09 and 2026-12-10). They show that the firmware has no SATA driver, and that rEFInd with two EDK2 drivers solves the problem. Test 6 explains `StallTimerLib`. |
| 3 | [boot-module-plan.md](boot-module-plan.md) | The plan that put rEFInd and the drivers on the boot module, step by step, with the result of each step |

## Scripts

The scripts that ran on gears are in [`scripts/tests/`](../../scripts/tests/README.md) (the tests) and
[`scripts/migrate/`](../../scripts/migrate/README.md) (the plan steps). Each README tells which test or step
each script belongs to.

## Status

- Since 2026-12-11, gears starts from rEFInd on its boot module.
- Since the evening of 2026-12-11, the boot module holds the files of the generic `bootbridge.img`, plus a
  `local.conf` for gears (step 7 of the plan).
- Open items: step 4 part 4 (start with the main M.2 removed) and step 6 (clean up). See the plan.
