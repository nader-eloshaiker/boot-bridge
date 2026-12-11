# Migration scripts (TS-877 case study)

These scripts carried out the [boot module plan](../../docs/qnap-ts-877/boot-module-plan.md) on one NAS, a QNAP
TS-877, from 2026-12-10 to 2026-12-11. They are here as a record. You do not need them to use Boot Bridge. To
install Boot Bridge, use the [install guide](../../docs/install.md).

> **Warning:** Do not run these scripts as they are. They are for one machine with one disk layout. Values like
> `<ROOT_UUID>` and `<DOM_SERIAL>` are placeholders. Some scripts change partitions, erase disks, write to the
> QNAP boot module or change the firmware boot entries. There is no warranty. A mistake can make your NAS unable
> to start, and you can lose data.

## The scripts, in the order that they ran

| Script | Plan step | What it writes |
|---|---|---|
| `step0-check-qts-boot.sh` | 0 | Nothing. It reads the logs and the disk labels, and finds out if QTS started on 2026-12-07 and changed a disk. |
| `step0-checks-and-backups.sh` | 0 (second run) | Files in `/root` and an OS backup on a data pool. It saves an image of the boot module (it only reads the module). |
| `step1-main-to-single-disk.sh` | 1 | The main M.2: the swap partition becomes an ESP (`OMV_EFI`) and a smaller swap. `/boot` moves to the root file system. GRUB goes on the new ESP. |
| (no script) | 2 | Nothing. The owner turned off the boot entry setting in the standby plugin. |
| `step3-stick-a.sh` | 3 | All of stick A: a rEFInd partition (`REFIND_A`) and an image partition (`MODULE_IMG`). One new firmware boot entry. |
| `step4a-standby-wipe-and-copy.sh` | 4, parts 1 and 2 | The standby M.2: it erases the disk, and the standby plugin makes a new copy. |
| (no script) | 4, part 3 | Nothing. A test start of the standby, done at the console. |
| `step5a-build-module-image.sh` | 5.1 and 5.2 | An image file in `/root`, and two files on stick A. It sets the boot module read-only while it runs. |
| `step5b-write-module.sh` | 5.3 | The QNAP boot module. It writes the rEFInd image with `module-image.sh`. The owner gave an explicit OK first. |
| `step5c-boot-entries.sh` | 5.4 | The firmware boot entries: the boot module first, stick A second. It deletes the old entries. |

Step 4 part 4 (start with the main M.2 removed) and step 6 (clean up) are not done yet. They have no script.

## How the scripts are safe

1. Each script finds each disk by its serial number, never by its `sdX` name. Device names change at each start.
2. Each script checks the partition table, the labels or the UUIDs before it writes. It stops if a check fails.
3. Each script backs up what it changes: partition tables, files and the first part of a disk.
4. Step 3 and step 5.1–5.2 only read the boot module. They set it read-only at the block level while they run.
5. Each script writes a log to `/root/dom-boot-2026-12-10/` or `/root/dom-boot-2026-12-11/`.
6. Long writes (a disk copy, the module write) run as a systemd unit, so that a lost SSH connection does not
   stop them.
