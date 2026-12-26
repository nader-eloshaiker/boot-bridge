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
| 2 | [test-log-2026-12.md](test-log-2026-12.md) | Eight tests (2026-12-09 to 2026-12-17). They show that the firmware has no SATA driver, and that rEFInd with two EDK2 drivers solves the problem. Test 6 explains `StallTimerLib`. Test 7 shows a slow start from power-off with the boot module. Test 8 shows that the old module caused it. |
| 3 | [boot-module-plan.md](boot-module-plan.md) | The plan that put rEFInd and the drivers on the boot module, step by step, with the result of each step. Step 8: back to two USB sticks, and QTS on the boot module again. |
| 4 | [boot-module-header.md](boot-module-header.md) | The boot module and its header on the motherboard: pins, a meter test, a USB stick on the header with a cable (and the cable's wiring trap), and other replacements. |

## Scripts

The scripts that ran on gears are in [`scripts/tests/`](../../scripts/tests/README.md) (the tests) and
[`scripts/migrate/`](../../scripts/migrate/README.md) (the plan steps). Each README tells which test or step
each script belongs to.

## Status

- From 2026-12-11 to 2026-12-12, gears started from Boot Bridge on its boot module.
- **Since 2026-12-12, gears starts from two USB sticks with Boot Bridge** (stick A first, stick B as the backup,
  then the EFI Shell). The boot module holds QTS again, and its legacy entry is disabled. A start from power-off
  is about 60 seconds faster than from the boot module (step 8 of the plan, test 7 of the test log).
- `bootbridge-check` reports a start from the backup stick or a changed boot order.
- **Since 2026-12-17, stick A is on the boot module header** (`DOM1`), with a cable. The boot module is removed,
  so QTS cannot start. A start from power-off takes 42 s of firmware time, against about 110 s with the old boot
  module (test 8).
- **Since 2026-12-26, stick A is the only boot stick.** Stick B is removed. A spare image of stick A can be
  written to a new stick if stick A fails (step 10).
- All steps of the plan are done. Step 4 part 4 (start with the main M.2 removed) is cancelled.
